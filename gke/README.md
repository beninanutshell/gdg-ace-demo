# GKE Autopilot Cluster Demo
## Google Kubernetes Engine with Shared VPC

GCP demo for the **Associate Cloud Engineer (ACE)** certification.

---

## Overview

This demo provisions a GKE Autopilot cluster in a Shared VPC environment with:
- **Cluster mode**: Autopilot (fully managed nodes)
- **Network**: Shared VPC with separate IP ranges for nodes, pods, and services
- **Security**: Workload Identity, Binary Authorization, GKE Security Posture
- **Container image**: Nginx static web server (built from this directory)

---

## File Structure

```
gke/
├── Dockerfile               # nginx:alpine + index.html (build from this directory)
├── index.html               # Cymbal Superstore static page
├── main.tf                  # Provider, APIs
├── variables.tf             # All configurable parameters
├── terraform.tfvars.example # Configuration template (copy to terraform.tfvars)
├── gke.tf                   # GKE Autopilot cluster configuration
└── outputs.tf               # Cluster endpoint, credentials
```

> **Note**: The Dockerfile and index.html are located in this directory. Build the container image from here before deploying to the cluster.

---

## Prerequisites

1. **Host project** with Shared VPC enabled
2. **Service project** attached to the Shared VPC
3. **VPC subnet** with secondary IP ranges for pods and services
4. **Artifact Registry** repository created (see main [README](../README.md#setting-up-artifact-registry-one-time-setup))

---

## Deployment

### Step 1 — Configure Terraform Variables

Copy the example configuration and fill in your values:

```bash
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars
```

Required values:
```hcl
project_id                   = "your-service-project-id"
region                       = "your-region"
vpc_project_id               = "your-host-project-id"
network_name                 = "shared-vpc"
subnet_name                  = "shared-vpc-subnet-gke"
pods_range_name              = "gke-pods-range"
svc_range_name               = "gke-services-range"
authenticator_security_group = "gke-security-groups@yourdomain.com"
node_service_account         = "gke-node-sa@your-service-project-id.iam.gserviceaccount.com"
```

### Step 2 — Build and Push Container Image

Set environment variables:

```bash
export PROJECT_ID="your-service-project-id"
export REGION="us-central1"
export REGISTRY="${REGION}-docker.pkg.dev"
export REPO="your-artifact-registry-repo"
export IMAGE="cymbal-web"
```

Authenticate to Artifact Registry:

```bash
gcloud auth configure-docker ${REGISTRY}
```

Build and push the image:

> **Apple Silicon (M1/M2/M3)**: Always cross-compile to linux/amd64

```bash
# Build for linux/amd64 (required on Apple Silicon)
docker buildx build \
  --platform linux/amd64 \
  -t $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:gke \
  --push \
  .
```

On Intel/AMD:

```bash
docker build -t $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:gke .
docker push $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:gke
```

Verify the image:

```bash
gcloud artifacts docker images list $REGISTRY/$PROJECT_ID/$REPO \
  --project=$PROJECT_ID
```

### Step 3 — Deploy GKE Cluster with Terraform

```bash
terraform init
terraform plan
terraform apply
```

> **Note**: Cluster creation takes 5-10 minutes.

### Step 4 — Get Cluster Credentials

```bash
gcloud container clusters get-credentials gke-cls-ace-demo \
  --region=$REGION \
  --project=$PROJECT_ID
```

### Step 5 — Deploy Application

Use the Kubernetes manifests in the [`manifests/`](../manifests/) directory:

```bash
cd ../manifests/
kubectl apply -f ns.yaml
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml
kubectl apply -f gw.yaml
kubectl apply -f httproute.yaml
kubectl apply -f hpa.yaml
```

See the [manifests README](../manifests/README.md) for detailed deployment instructions.

---

## Verify Deployment

```bash
# Check cluster status
gcloud container clusters describe gke-cls-ace-demo \
  --region=$REGION \
  --project=$PROJECT_ID

# Check nodes (Autopilot manages nodes automatically)
kubectl get nodes

# Check system pods
kubectl get pods -n kube-system
```

---

## Key GKE Autopilot Features

| Feature | Configuration | Benefit |
|---------|--------------|---------|
| **Fully managed nodes** | No node pools to configure | Google manages node provisioning, upgrades, scaling |
| **Workload Identity** | Enabled by default | Secure authentication for pods to GCP services |
| **Binary Authorization** | Configurable | Enforce only signed/verified images run on cluster |
| **GKE Security Posture** | Enabled | Continuous security scanning and recommendations |
| **Secondary IP ranges** | Alias IPs for pods/services | Efficient IP usage, native VPC routing |
| **Shared VPC** | Cross-project networking | Centralized network management |

---

## Cleanup

```bash
# Delete the cluster
terraform destroy

# Or via gcloud
gcloud container clusters delete gke-cls-ace-demo \
  --region=$REGION \
  --project=$PROJECT_ID
```

---

## Troubleshooting

**Cluster creation fails:**
```bash
# Check quota limits
gcloud compute project-info describe --project=$PROJECT_ID

# Check service accounts have correct IAM roles
gcloud projects get-iam-policy $HOST_PROJECT_ID \
  --flatten="bindings[].members" \
  --filter="bindings.members:serviceAccount"
```

**Cannot get cluster credentials:**
```bash
# Verify GKE API is enabled
gcloud services list --enabled --project=$PROJECT_ID | grep container

# Check IAM permissions
gcloud projects get-iam-policy $PROJECT_ID \
  --flatten="bindings[].members" \
  --filter="bindings.members:user:$(gcloud config get-value account)"
```

---

## Additional Resources

- [GKE Autopilot Documentation](https://cloud.google.com/kubernetes-engine/docs/concepts/autopilot-overview)
- [GKE with Shared VPC](https://cloud.google.com/kubernetes-engine/docs/how-to/cluster-shared-vpc)
- [Workload Identity](https://cloud.google.com/kubernetes-engine/docs/how-to/workload-identity)
