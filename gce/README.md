# Cymbal Superstore — GCE Web Tier Demo
## Instance Template + Regional MIG + Regional External Application LB

GCP demo for the **Associate Cloud Engineer (ACE)** certification.

```
Internet
   │
   ▼
Forwarding Rule (EXTERNAL_MANAGED, port 80)
   │  External ephemeral IP
   ▼
Regional Target HTTP Proxy
   │
   ▼
Regional URL Map
   │
   ▼
Regional Backend Service  ◄── HTTP Health Check (/index.html :80)
   │
   ▼
Regional MIG (region)
   ├── cymbal-web-xxxx  [zone a]
   ├── cymbal-web-yyyy  [zone b]
   └── cymbal-web-zzzz  [zone c]  ← autoscaler adds/removes instances
         │
         └── Debian 12 + Apache2 + PHP
               Instance Template: startup-script.sh
               Network tags: allow-health-checks, iap-ssh
```

**Shared VPC topology**

| Resource | Project |
|---|---|
| VPC network | Host project |
| Instances subnet | Host project |
| Proxy-only subnet (`REGIONAL_MANAGED_PROXY`) | Host project |
| All compute resources | Service project |

---

## File Structure

```
gce/
├── main.tf               # Provider, APIs, Shared VPC data sources
├── variables.tf          # All configurable parameters
├── terraform.tfvars.example  # Configuration template (copy to terraform.tfvars)
├── instance_template.tf  # GCE instance template (Debian 12 + Apache + PHP)
├── mig.tf                # Regional MIG + autoscaler
├── load_balancer.tf      # Health check, backend service, URL map, proxy, forwarding rule
├── outputs.tf            # LB IP, URLs, resource names
├── startup-script.sh     # Installed at boot: Apache + PHP + Cymbal HTML page + burn.php
└── load_test.js          # k6 load test script with progressive ramping
```

---

## Getting Started

### Step 1 — Set your environment variables

All gcloud commands in this guide use shell variables. Set them once in your terminal:

```bash
export PROJECT_ID="your-service-project-id"
export HOST_PROJECT_ID="your-host-project-id"
export REGION="your-region"
export MIG_NAME="cymbal-web-mig"
export VPC_NAME="your-vpc-name"
export PROXY_SUBNET="your-proxy-only-subnet-name"
```

### Step 2 — Authenticate

```bash
gcloud auth application-default login
gcloud config set project $PROJECT_ID

terraform version  # >= 1.6
```

### Step 3 — Configure Terraform Variables

Copy the example configuration and fill in all values for your environment:

```bash
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars
```

Required values:
```hcl
service_project_id = "your-service-project-id"
host_project_id    = "your-host-project-id"
region             = "your-region"
vpc_name           = "your-vpc-name"
subnet_instances   = "your-instances-subnet-name"
```

### Step 4 — Deploy
cd infra/

terraform init
terraform plan
terraform apply
```

The `apply` takes ~3 minutes. At the end, Terraform prints:

```
cymbal_url             = "http://<LB_IP>"
load_balancer_ip       = "<LB_IP>"
mig_name               = "cymbal-web-mig"
instance_template_name = "cymbal-web-tpl-xxxxxxxx"
```

> **Note:** Wait ~2 minutes for the instances to complete their startup script
> and pass health checks before hitting the URL.

### Step 5 — Verify

```bash
# Check MIG instances
gcloud compute instance-groups managed list-instances $MIG_NAME \
  --region=$REGION \
  --project=$PROJECT_ID

# Check backend health
gcloud compute backend-services get-health cymbal-web-backend \
  --region=$REGION \
  --project=$PROJECT_ID

# Describe the autoscaler
gcloud compute region-autoscalers describe cymbal-web-autoscaler \
  --region=$REGION \
  --project=$PROJECT_ID
```

---

## Firewall rules (Shared VPC)

All firewall rules must be created in the **host project** on your Shared VPC.
Three rules are required:

| Rule name | Source | Target tag | Port | Purpose |
|---|---|---|---|---|
| `allow-iap-ssh` | `35.235.240.0/20` | `iap-ssh` | TCP:22 | IAP tunnel for SSH |
| `allow-health-checks` | `130.211.0.0/22`, `35.191.0.0/16` | `allow-health-checks` | TCP:80 | GCP health check probers |
| `allow-proxy-to-web` | Proxy-only subnet CIDR | `allow-health-checks` | TCP:80 | Envoy → instances (EXTERNAL_MANAGED LB) |

```bash
# ── 1. IAP SSH ────────────────────────────────────────────────────────────
gcloud compute firewall-rules create allow-iap-ssh \
  --network=$VPC_NAME \
  --project=$HOST_PROJECT_ID \
  --direction=INGRESS \
  --action=ALLOW \
  --rules=tcp:22 \
  --source-ranges=35.235.240.0/20 \
  --target-tags=iap-ssh \
  --description="Allow IAP tunnel for SSH access"

# ── 2. GCP Health Check probers ───────────────────────────────────────────
gcloud compute firewall-rules create allow-health-checks \
  --network=$VPC_NAME \
  --project=$HOST_PROJECT_ID \
  --direction=INGRESS \
  --action=ALLOW \
  --rules=tcp:80 \
  --source-ranges=130.211.0.0/22,35.191.0.0/16 \
  --target-tags=allow-health-checks \
  --description="Allow GCP load balancer and health check probers"

# ── 3. Envoy proxy → instances (Regional External Application LB) ─────────
# First, retrieve the proxy-only subnet CIDR
PROXY_CIDR=$(gcloud compute networks subnets describe $PROXY_SUBNET \
  --region=$REGION \
  --project=$HOST_PROJECT_ID \
  --format="value(ipCidrRange)")

echo "Proxy-only subnet CIDR: $PROXY_CIDR"

gcloud compute firewall-rules create allow-proxy-to-web \
  --network=$VPC_NAME \
  --project=$HOST_PROJECT_ID \
  --direction=INGRESS \
  --action=ALLOW \
  --rules=tcp:80 \
  --source-ranges=$PROXY_CIDR \
  --target-tags=allow-health-checks \
  --description="Allow Envoy proxies (EXTERNAL_MANAGED LB) to reach web instances"
```

> **ACE exam note:** Rules 1 and 2 are standard for any GCE setup. Rule 3 is
> specific to the Envoy-based LB (`EXTERNAL_MANAGED`) — with Classic LB,
> application traffic comes directly from Google's public ranges and rule 2
> alone is sufficient. This is one of the most common gotchas when migrating
> from Classic to Application LB.

---

## SSH into an instance (IAP)

No external IPs are assigned to instances. Use IAP:

```bash
# List instances
gcloud compute instances list \
  --filter="name~cymbal-web" \
  --project=$PROJECT_ID

# SSH via IAP tunnel
gcloud compute ssh <INSTANCE_NAME> \
  --zone=<INSTANCE_ZONE> \
  --project=$PROJECT_ID \
  --tunnel-through-iap
```

---

## Autoscaling Demo

The load test uses **[k6](https://k6.io/)** with a `burn.php` endpoint (PHP CPU busy-loop) to generate
real CPU load on the instances and trigger the autoscaler.

> **See also**: Main repository [Load Testing documentation](../README.md#load-testing-with-k6) for installation options.

### Step 1 — Install k6

```bash
# macOS
brew install k6

# Debian / Ubuntu
sudo gpg -k
sudo gpg --no-default-keyring --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
  --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" \
  | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt-get update && sudo apt-get install k6

# Docker
docker run --rm -i grafana/k6 run - < load_test.js

# Windows (Chocolatey)
choco install k6
```

### Step 2 — Update and Run the Load Test

Edit [`load_test.js`](load_test.js) and replace `YOUR_LOAD_BALANCER_IP` with your actual load balancer IP from the Terraform output:

```javascript
export default function () {
  const res = http.get('http://YOUR_LOAD_BALANCER_IP/burn.php?s=0.5');
  check(res, { 'status is 200': (r) => r.status === 200 });
  sleep(0.3);
}
```

Then run:

```bash
k6 run load_test.js
```

The test ramps progressively:

| Stage | Duration | VUs | Effect |
|---|---|---|---|
| Warm-up | 1 min | 10 | Baseline, no scaling expected |
| Ramp-up | 2 min | 50 | CPU rises → scale-up triggered |
| Peak | 1 min | 100 | Max instances reached |
| Ramp-down | 2 min | 0 | CPU drops → scale-down begins |

### Step 3 — Watch the autoscaler in real time

```bash
# Terminal 1 — watch MIG instance count and status
watch -n 5 "gcloud compute instance-groups managed list-instances $MIG_NAME \
  --region=$REGION --project=$PROJECT_ID \
  --format='table(name,zone.basename(),status,currentAction)'"

# Terminal 2 — watch autoscaler state
watch -n 10 "gcloud compute region-autoscalers describe cymbal-web-autoscaler \
  --region=$REGION --project=$PROJECT_ID \
  --format='value(autoscalingPolicy.minNumReplicas,autoscalingPolicy.maxNumReplicas,statusDetails)'"
```

### Step 4 — Show instance distribution in the browser

Reload `http://<LB_IP>` repeatedly during the test. The banner at the top of the page shows:
- **Instance name** — changes as the LB distributes requests
- **Zone** — demonstrates multi-zone distribution
- **Private IP** — confirms different backends are being hit

### Step 5 — Force scale-down between runs (optional)

GCP's scale-down is intentionally conservative. To reset to the minimum immediately:

```bash
# Pause autoscaler
gcloud compute instance-groups managed set-autoscaling $MIG_NAME \
  --mode=OFF \
  --region=$REGION \
  --project=$PROJECT_ID

# Resize manually
gcloud compute instance-groups managed resize $MIG_NAME \
  --size=2 \
  --region=$REGION \
  --project=$PROJECT_ID

# Re-enable autoscaler
gcloud compute instance-groups managed set-autoscaling $MIG_NAME \
  --mode=ON \
  --region=$REGION \
  --project=$PROJECT_ID
```

> The three autoscaler modes worth knowing for the ACE exam:
> `ON` (default), `OFF` (manual control), `ONLY_UP` (scale-up only, manual scale-down).

---

## Key ACE Concepts Demonstrated

| Concept | Resource |
|---|---|
| Instance Template | Immutable, versioned — basis for all MIG instances |
| Regional MIG | Multi-zone HA — instances distributed across zones automatically |
| Autoscaling | CPU-based policy — min/max replicas, cooldown, scale-in control |
| Auto-healing | Failed health check → instance replaced automatically |
| Health Check | Regional HTTP health check — used by both LB and auto-healing |
| Envoy LB (L7) | `EXTERNAL_MANAGED` forwarding rule — requires proxy-only subnet |
| Shared VPC | Compute in service project, VPC/subnets in host project |
| Proxy-only subnet | Required for Regional External Application LB — one per region, implicit |
| Firewall for Envoy | Proxy-only subnet CIDR must be explicitly allowed to reach instances on :80 |
| No external IPs | Instances are private — SSH only via IAP tunnel |
| Update policy | `PROACTIVE` vs `OPPORTUNISTIC` — controls how template changes are rolled out |

---

## Cleanup

```bash
cd infra/
terraform destroy
```