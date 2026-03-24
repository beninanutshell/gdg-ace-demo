# =============================================================================
# bigquery.tf — Dataset and transactions table
# =============================================================================

resource "google_bigquery_dataset" "retail" {
  project    = var.project_id
  dataset_id = var.bq_dataset_id
  location   = var.bq_location

  friendly_name = "Cymbal Superstore — Receipt Transactions"
  description   = "Landing zone for processed Cymbal Superstore receipt events from Cloud Run Function."

  # Prevent accidental deletion of the dataset (and all its tables)
  delete_contents_on_destroy = true

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
    app        = "retail-receipt-processor"
  }

  depends_on = [google_project_service.apis]
}

# ---------------------------------------------------------------------------
# Transactions table
# ---------------------------------------------------------------------------
resource "google_bigquery_table" "transactions" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.retail.dataset_id
  table_id   = var.bq_table_id

  friendly_name = "Retail Transactions"
  description   = "One row per processed receipt. Items stored as JSON string."

  deletion_protection = false # set to true in production

  # Partition by ingestion date (keeps costs low, speeds up date-range queries)
  time_partitioning {
    type          = "DAY"
    field         = "ingestion_timestamp"
    expiration_ms = null # no expiry for demo
  }

  # Cluster on store_id for efficient per-store queries
  clustering = ["store_id", "payment_method"]

  schema = jsonencode([
    # --- Identifiers ---
    {
      name        = "transaction_id"
      type        = "STRING"
      mode        = "REQUIRED"
      description = "Unique transaction identifier (e.g. TXN-20240315-084521)"
    },
    {
      name        = "store_id"
      type        = "STRING"
      mode        = "REQUIRED"
      description = "Store identifier (e.g. CYM-NYC-001)"
    },
    {
      name        = "store_name"
      type        = "STRING"
      mode        = "NULLABLE"
      description = "Human-readable store name"
    },
    {
      name        = "cashier_id"
      type        = "STRING"
      mode        = "NULLABLE"
      description = "Cashier employee identifier"
    },
    {
      name        = "customer_id"
      type        = "STRING"
      mode        = "NULLABLE"
      description = "Customer identifier (nullable for anonymous transactions)"
    },
    # --- Timestamps ---
    {
      name        = "transaction_timestamp"
      type        = "TIMESTAMP"
      mode        = "REQUIRED"
      description = "Original transaction time (from the POS system)"
    },
    {
      name        = "ingestion_timestamp"
      type        = "TIMESTAMP"
      mode        = "REQUIRED"
      description = "Time the record was processed and inserted by the Cloud Function"
    },
    # --- Line items ---
    {
      name        = "items"
      type        = "JSON"
      mode        = "NULLABLE"
      description = "Array of line items as JSON: [{sku, name, quantity, unit_price, discount}]"
    },
    {
      name        = "item_count"
      type        = "INTEGER"
      mode        = "NULLABLE"
      description = "Total number of units across all line items"
    },
    # --- Financials ---
    {
      name        = "subtotal"
      type        = "FLOAT"
      mode        = "NULLABLE"
      description = "Pre-tax subtotal (EUR)"
    },
    {
      name        = "tax_amount"
      type        = "FLOAT"
      mode        = "NULLABLE"
      description = "Tax amount (EUR)"
    },
    {
      name        = "total_discount"
      type        = "FLOAT"
      mode        = "NULLABLE"
      description = "Sum of all line-item discounts (EUR)"
    },
    {
      name        = "total_amount"
      type        = "FLOAT"
      mode        = "NULLABLE"
      description = "Final amount charged to the customer (EUR)"
    },
    {
      name        = "effective_total"
      type        = "FLOAT"
      mode        = "NULLABLE"
      description = "Computed total: subtotal - total_discount + tax_amount (cross-check)"
    },
    # --- Payment ---
    {
      name        = "payment_method"
      type        = "STRING"
      mode        = "NULLABLE"
      description = "Payment method: CARD, CASH, VOUCHER, MIXED"
    }
  ])

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
    app        = "retail-receipt-processor"
  }
}
