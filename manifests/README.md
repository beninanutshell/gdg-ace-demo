# Kubernetes Manifests for GKE
## Gateway API + HPA + Security Best Practices

GCP demo for the **Associate Cloud Engineer (ACE)** certification.

These manifests deploy a containerized web application on GKE with production-ready configurations.

---

## Architecture

```
Internet
   │
   ▼
Gateway (GKE Gateway Controller)
   │  External IP provisioned automatically
   ▼
HTTPRoute (routing rules)
   │
   ▼
Service (ClusterIP)
   │
   ▼
Deployment (cymbal-web)
   ├── Pod 1 [zone a]
   ├── Pod 2 [zone b]
   └── ... auto-scaled by HPA
         │
         └── nginx:alpine container
              with topology spread, anti-affinity,
              resource limits, security context
```

---

## File Structure

```
manifests/
├── ns.yaml            # Namespace: cymbal
├── deployment.yaml    # Deployment with 2 replicas, security context, topology spread
├── service.yaml       # ClusterIP service on port 80
├── gw.yaml            # Gateway API: Gateway resource
├── httproute.yaml     # Gateway API: HTTPRoute for routing rules
├── hpa.yaml           # Horizontal Pod Autoscaler (CPU/Memory-based)
└── load_test.js       # k6 load test script
```

---

## Prerequisites

1. **GKE cluster** deployed (use the [`gke/`](../gke/) demo or an existing cluster)
2. **Gateway API** enabled on the cluster (enabled by default on GKE Autopilot and Standard 1.23+)
3. **kubectl** configured to access the cluster:
   ```bash
   gcloud container clusters get-credentials CLUSTER_NAME --region=REGION
   ```

---

## Deployment

### Step 1 — Update the Container Image

Edit [`deployment.yaml`](deployment.yaml) and replace the image placeholder with your actual Artifact Registry image:

```yaml
containers:
  - name: nginx
    image: us-central1-docker.pkg.dev/your-service-project-id/your-docker-repo/cymbal-web:gke
```

Build and push the container image from the [`gke/`](../gke/) directory:

```bash
cd ../gke/

export PROJECT_ID="your-service-project-id"
export REGION="us-central1"
export REGISTRY="${REGION}-docker.pkg.dev"
export REPO="your-artifact-registry-repo"
export IMAGE="cymbal-web"

# Build for linux/amd64 (required on Apple Silicon)
docker buildx build \
  --platform linux/amd64 \
  -t $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:gke \
  --push \
  .
```

### Step 2 — Apply the Manifests

```bash
cd ../manifests/

# Create namespace
kubectl apply -f ns.yaml

# Deploy application
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml

# Deploy Gateway API resources (external access)
kubectl apply -f gw.yaml
kubectl apply -f httproute.yaml

# Enable autoscaling
kubectl apply -f hpa.yaml
```

### Step 3 — Verify Deployment

```bash
# Check pods are running
kubectl get pods -n cymbal

# Check service
kubectl get svc -n cymbal

# Check Gateway status (wait for external IP)
kubectl get gateway -n cymbal

# Get the external IP (may take 2-3 minutes to provision)
kubectl get gateway gateway-cymbal -n cymbal \
  -o jsonpath='{.status.addresses[0].value}'
```

### Step 4 — Test the Application

```bash
# Get the Gateway IP
GATEWAY_IP=$(kubectl get gateway gateway-cymbal -n cymbal \
  -o jsonpath='{.status.addresses[0].value}')

echo "Gateway IP: $GATEWAY_IP"

# Test with curl
curl http://$GATEWAY_IP/index.html
```

---

## Horizontal Pod Autoscaler (HPA)

The HPA configuration auto-scales the deployment based on CPU and memory:

```yaml
minReplicas: 2
maxReplicas: 10
metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
```

**Watch HPA in action:**
```bash
kubectl get hpa -n cymbal --watch
```

---

## Load Testing

### Step 1 — Install k6

**macOS:**
```bash
brew install k6
```

**Linux (Debian/Ubuntu):**
```bash
sudo gpg --no-default-keyring \
  --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
  --keyserver hkp://keyserver.ubuntu.com:80 \
  --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69

echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" \
  | sudo tee /etc/apt/sources.list.d/k6.list

sudo apt-get update && sudo apt-get install k6
```

**Docker:**
```bash
docker run --rm -i grafana/k6 run - < load_test.js
```

### Step 2 — Update the Load Test Script

Edit [`load_test.js`](load_test.js) and replace `YOUR_GATEWAY_IP` with the actual Gateway IP:

```javascript
export default function () {
  const res = http.get('http://YOUR_GATEWAY_IP/index.html');
  check(res, { 'status is 200': (r) => r.status === 200 });
  sleep(0.3);
}
```

### Step 3 — Run the Load Test

```bash
k6 run load_test.js
```

**Expected behavior:**
- Traffic ramps up to 1000 virtual users
- Pods scale up automatically (watch with `kubectl get hpa -n cymbal --watch`)
- After load decreases, HPA scales down gradually

---

## Key Kubernetes Concepts Demonstrated

| Concept | Configuration | Purpose |
|---------|--------------|---------|
| **Namespace isolation** | `ns.yaml` | Logical separation of resources |
| **Pod topology spread** | `deployment.yaml` | Distribute pods across zones for HA |
| **Resource limits** | `deployment.yaml` | CPU/memory requests and limits |
| **Security context** | `deployment.yaml` | Run as non-root, drop capabilities |
| **Health checks** | `deployment.yaml` | Startup, liveness, readiness probes |
| **Gateway API** | `gw.yaml`, `httproute.yaml` | Modern Ingress alternative with advanced routing |
| **Horizontal autoscaling** | `hpa.yaml` | Auto-scale based on CPU/memory metrics |

---

## Cleanup

```bash
# Delete all resources in the cymbal namespace
kubectl delete namespace cymbal

# Or delete resources individually
kubectl delete -f hpa.yaml
kubectl delete -f httproute.yaml
kubectl delete -f gw.yaml
kubectl delete -f service.yaml
kubectl delete -f deployment.yaml
kubectl delete -f ns.yaml
```

---

## Troubleshooting

**Gateway not getting an external IP:**
```bash
# Check Gateway Controller is running
kubectl get pods -n kube-system | grep gateway

# Check Gateway events
kubectl describe gateway gateway-cymbal -n cymbal
```

**Pods not starting:**
```bash
# Check pod status
kubectl describe pod <pod-name> -n cymbal

# Check logs
kubectl logs <pod-name> -n cymbal
```

**HPA not scaling:**
```bash
# Verify metrics are available
kubectl top pods -n cymbal

# Check HPA events
kubectl describe hpa cymbal-web-hpa -n cymbal
```

---

## Additional Resources

- [GKE Gateway API Documentation](https://cloud.google.com/kubernetes-engine/docs/concepts/gateway-api)
- [Kubernetes HPA Documentation](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- [k6 Load Testing Guide](https://k6.io/docs/)
