# Cymbal Superstore — Cloud Run Demo
## Containerized Web Service + Autoscaling to Zero

GCP demo for the **Associate Cloud Engineer (ACE)** certification.

```
Internet
   │
   ▼
Cloud Run Service (public, HTTPS managed by Google)
   │  allUsers → roles/run.invoker
   ▼
nginx:alpine container
   └── index.html (Cymbal Superstore static page)
        min_instances = 0  (scale to zero)
        max_instances = 10
        concurrency   = 1  (1 request/instance → fast scale-up)
```

---

## File Structure

```
run/
├── Dockerfile               # nginx:alpine + index.html (build from this directory)
├── index.html               # Cymbal Superstore static page
├── main.tf                  # Provider, APIs
├── variables.tf             # All configurable parameters
├── terraform.tfvars.example # Configuration template (copy to terraform.tfvars)
├── run.tf                   # Cloud Run service + public IAM binding
├── outputs.tf               # Service URL
└── load_test.js             # k6 load test script
```

> **Note**: The Dockerfile and index.html are located in this directory. Build the container image from here before deploying with Terraform.

---

## Getting Started

### Step 1 — Set your environment variables

All gcloud and Docker commands use shell variables. Set them once in your terminal:

```bash
export PROJECT_ID="your-service-project-id"
export REGION="your-region"
export REGISTRY="${REGION}-docker.pkg.dev"
export REPO="your-artifact-registry-repo-name"
export IMAGE="cymbal-web"
```

### Step 2 — Authenticate

```bash
gcloud auth application-default login
gcloud auth configure-docker $REGISTRY
gcloud config set project $PROJECT_ID
```

---

## Build & Push the Docker Image

> **Apple Silicon (M1/M2/M3) — important**
> Cloud Run runs on `linux/amd64`. Always cross-compile when building on ARM:

```bash
# Build for linux/amd64 explicitly (required on Apple Silicon)
docker buildx build \
  --platform linux/amd64 \
  -t $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:1.0.0 \
  -t $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:latest \
  --push \
  .
```

On Intel/AMD (linux/amd64 natively):

```bash
docker build -t $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:1.0.0 .
docker tag  $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:1.0.0 \
            $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:latest

docker push $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:1.0.0
docker push $REGISTRY/$PROJECT_ID/$REPO/$IMAGE:latest
```

Verify the image is in the registry:

```bash
gcloud artifacts docker images list $REGISTRY/$PROJECT_ID/$REPO \
  --project=$PROJECT_ID
```

---

## Deploy with Terraform

### Step 1 — Configure Terraform Variables

Copy the example configuration and fill in your values:

```bash
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars
```

Edit the following:
```hcl
project_id = "your-service-project-id"
region     = "your-region"
image      = "your-region-docker.pkg.dev/your-service-project-id/your-repo/cymbal-web:run"
```

### Step 2 — Deploy

Edit `infra/terraform.tfvars`:

```hcl
project_id = "your-service-project-id"
region     = "your-region"
image      = "your-region-docker.pkg.dev/your-project/your-repo/cymbal-web:1.0.0"
```

### Step 2 — Apply

```bash
cd infra/

terraform init
terraform plan
terraform apply
```

Terraform prints the public URL at the end:

```
cloud_run_url = "https://cymbal-web-xxxxxxxxxx-nn.a.run.app"
```

---

## Autoscaling Demo

The key lever for visible scaling without CPU load:

```
max_instance_request_concurrency = 1
```

With concurrency set to 1, each Cloud Run instance handles exactly one request
at a time. With 50 concurrent users → Cloud Run needs 50 instances → scale-up
is immediate and spectacular without any CPU burn endpoint.

> **See also**: Main repository [Load Testing documentation](../README.md#load-testing-with-k6) for installation options.

### Step 1 — Install k6

```bash
# macOS
brew install k6

# Debian / Ubuntu
sudo gpg --no-default-keyring \
  --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
  --keyserver hkp://keyserver.ubuntu.com:80 \
  --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] \
  https://dl.k6.io/deb stable main" \
  | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt-get update && sudo apt-get install k6

# Docker
docker run --rm -i grafana/k6 run - < load_test.js

# Windows (Chocolatey)
choco install k6
```

### Step 2 — Update and Run the Load Test

Edit [`load_test.js`](load_test.js) and replace `YOUR_CLOUD_RUN_URL` with your actual Cloud Run URL from the Terraform output:

```javascript
export default function () {
  const res = http.get('https://YOUR_CLOUD_RUN_URL/index.html');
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
| Cold start | 30s | 10 | First request triggers 0→1 scale, cold start visible |
| Ramp-up | 1 min | 50 | Fast scale-up (concurrency=1) |
| Ramp-down | 30s | 10 | Scale-down begins |
| Drain | 30s | 0 | Instances drain, eventually back to 0 |

### Step 3 — Observe scaling in real time

```bash
# Watch instance count via gcloud
watch -n 5 "gcloud run services describe cymbal-web \
  --region=$REGION \
  --project=$PROJECT_ID \
  --format='value(status.observedGeneration)'"
```

Or open the Cloud Run console → **cymbal-web → Metrics tab** — the
`Instance count` graph shows scale-up and scale-down in real time.

---

## Key ACE Concepts Demonstrated

| Concept | Detail |
|---|---|
| Scale to zero | `min_instances = 0` — no cost when idle |
| Cold start | First request after idle period incurs startup latency |
| `startup_cpu_boost` | Temporary CPU boost during container startup — reduces cold start latency |
| `cpu_idle = true` | CPU only allocated during request processing, not between requests |
| Concurrency | `max_instance_request_concurrency = 1` — drives instance count up proportionally to traffic |
| Public access | `allUsers` binding on `roles/run.invoker` — no authentication required |
| Managed HTTPS | Cloud Run provides TLS termination and a `*.run.app` certificate automatically |
| Artifact Registry | Container image stored in `REGION-docker.pkg.dev` — regional, private |
| ARM cross-compile | `--platform linux/amd64` required when building on Apple Silicon |

---

## Cleanup

```bash
cd infra/
terraform destroy
```