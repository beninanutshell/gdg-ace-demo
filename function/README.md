# Cymbal Superstore — Receipt Processor
## Cloud Run Function (2nd gen) + Pub/Sub + BigQuery

GCP demo for the **Associate Cloud Engineer (ACE)** certification.

```
Pub/Sub Topic          EventArc Trigger       Cloud Run Function        BigQuery
[retail-receipts]  ──►  [messagePublished]  ──►  [receipt-processor]  ──►  [retail_demo.transactions]
```

---

## Architecture

| Component | GCP Resource | Description |
|---|---|---|
| Ingestion | Pub/Sub Topic `retail-receipts` | Receives JSON-encoded store receipts |
| Trigger | EventArc | Fires the function on every incoming message |
| Compute | Cloud Run Function 2nd gen (`python312`) | Transforms payload and inserts into BQ |
| Storage | BigQuery table `retail_demo.transactions` | Day-partitioned, clustered table |
| Identity | Service Account `sa-receipt-processor` | Least privilege: BQ dataEditor + jobUser |

---

## File Structure

```
function/
├── main.tf              # Provider, APIs, source archive
├── variables.tf         # Terraform variables
├── terraform.tfvars.example  # Configuration template (copy to terraform.tfvars)
├── iam.tf               # Service Account + IAM bindings
├── pubsub.tf            # Pub/Sub topic + Dead Letter Topic
├── bigquery.tf          # Dataset + Table (schema, partitioning, clustering)
├── function.tf          # GCS bucket + Cloud Run Function
├── outputs.tf           # Post-apply useful outputs
└── simulate_receipt.py  # Simulation script (publishes test messages)

../src/
├── main.py              # Cloud Run Function source code
└── requirements.txt     # Python dependencies
```

---

## Deployment

### 1. Prerequisites

```bash
# Authenticate
gcloud auth application-default login
gcloud config set project YOUR_PROJECT_ID

# Check Terraform is installed
terraform version  # >= 1.6
```

### 2. Configure Terraform Variables

```bash
# Copy the example configuration
cp terraform.tfvars.example terraform.tfvars

# Edit and fill in your actual project ID and region
vim terraform.tfvars
```

### 3. Deploy with Terraform

```bash
terraform init
terraform plan
terraform apply
```

> **Note:** The first `apply` may take 3–5 minutes (API activation + function build).

### 4. Verify the Deployment

```bash
# List deployed functions
gcloud functions list --v2 --region="$REGION"

# Inspect function details
gcloud functions describe receipt-processor --v2 --region="$REGION"

# Check the EventArc trigger
gcloud eventarc triggers list --location="$REGION"
```

---

## Simulating a Store Receipt

### Install dependencies

```bash
pip install google-cloud-pubsub
```

### Send a single receipt

```bash
python simulate_receipt.py \
  --project YOUR_PROJECT_ID \
  --topic retail-receipts
```

### Send 10 receipts in bulk

```bash
python simulate_receipt.py \
  --project YOUR_PROJECT_ID \
  --topic retail-receipts \
  --count 10
```

### Simulate an invalid message (error handling test)

```bash
python simulate_receipt.py \
  --project YOUR_PROJECT_ID \
  --topic retail-receipts \
  --bad
```

### Publish manually with gcloud (useful for live demos)

```bash
PAYLOAD=$(cat <<'EOF'
{
  "store_id": "CYM-NYC-001",
  "store_name": "Cymbal Superstore NYC 5th Ave",
  "transaction_id": "TXN-20240315-DEMO01",
  "timestamp": "2024-03-15T14:45:21Z",
  "cashier_id": "EMP-042",
  "customer_id": "CUST-98765",
  "items": [
    {"sku": "SKU-CYM-00421", "name": "Cymbal Wireless Headphones Pro", "quantity": 1, "unit_price": 129.99, "discount": 0.0},
    {"sku": "SKU-CYM-00835", "name": "Cymbal Smart Watch Series 3",    "quantity": 1, "unit_price": 199.99, "discount": 20.0}
  ],
  "subtotal": 309.98,
  "tax": 27.90,
  "total": 317.88,
  "payment_method": "CARD"
}
EOF
)

gcloud pubsub topics publish retail-receipts \
  --message="$PAYLOAD" \
  --project=YOUR_PROJECT_ID
```

---

## Querying Results in BigQuery

```sql
-- Last 10 inserted transactions
SELECT
  transaction_id,
  store_id,
  store_name,
  item_count,
  total_amount,
  total_discount,
  payment_method,
  ingestion_timestamp
FROM `YOUR_PROJECT_ID.retail_demo.transactions`
ORDER BY ingestion_timestamp DESC
LIMIT 10;

-- Revenue by store (today)
SELECT
  store_name,
  COUNT(*)                      AS nb_transactions,
  SUM(item_count)               AS total_items_sold,
  ROUND(SUM(total_amount), 2)   AS revenue,
  ROUND(SUM(total_discount), 2) AS discounts_given
FROM `YOUR_PROJECT_ID.retail_demo.transactions`
WHERE DATE(ingestion_timestamp) = CURRENT_DATE()
GROUP BY store_name
ORDER BY revenue DESC;
```

---

## Viewing Function Logs

```bash
gcloud functions logs read receipt-processor \
  --gen2 \
  --region="$REGION" \
  --limit=50
```

---

## Cleanup

```bash
cd infra/
terraform destroy -var="project_id=YOUR_PROJECT_ID"
```