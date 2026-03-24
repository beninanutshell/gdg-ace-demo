# =============================================================================
# function.tf — GCS source bucket + Cloud Run Function (2nd gen)
# =============================================================================

# ---------------------------------------------------------------------------
# Random suffix to make the bucket name globally unique
# ---------------------------------------------------------------------------
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# ---------------------------------------------------------------------------
# GCS bucket — stores the zipped function source code
# ---------------------------------------------------------------------------
resource "google_storage_bucket" "function_source" {
  project  = var.project_id
  name     = "${var.project_id}-fn-source-${random_id.bucket_suffix.hex}"
  location = var.region

  # Auto-delete old source archives after 30 days (keep bucket tidy)
  lifecycle_rule {
    condition { age = 30 }
    action { type = "Delete" }
  }

  # Prevent public access
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  force_destroy = true # OK for source-code bucket

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
  }

  depends_on = [google_project_service.apis]
}

# ---------------------------------------------------------------------------
# Upload function source zip
# Object name includes the MD5 hash → new upload on every code change
# ---------------------------------------------------------------------------
resource "google_storage_bucket_object" "source" {
  name   = "function-source-${data.archive_file.function_zip.output_md5}.zip"
  bucket = google_storage_bucket.function_source.name
  source = data.archive_file.function_zip.output_path
}

# ---------------------------------------------------------------------------
# Cloud Run Function — 2nd generation
# ---------------------------------------------------------------------------
resource "google_cloudfunctions2_function" "receipt_processor" {
  project  = var.project_id
  location = var.region
  name     = var.function_name

  description = "Processes Cymbal Superstore receipt Pub/Sub messages and inserts rows into BigQuery."

  # --- Build configuration ---
  build_config {
    runtime     = "python312"
    entry_point = "process_receipt" # must match @functions_framework.cloud_event decorated fn

    source {
      storage_source {
        bucket = google_storage_bucket.function_source.name
        object = google_storage_bucket_object.source.name
      }
    }
  }

  # --- Runtime configuration ---
  service_config {
    service_account_email = google_service_account.function_sa.email

    available_memory   = var.function_memory
    timeout_seconds    = var.function_timeout_seconds
    max_instance_count = var.function_max_instances
    min_instance_count = 0 # scale to zero between events

    # Inject runtime config as env vars (avoids hardcoding in function code)
    environment_variables = {
      PROJECT_ID = var.project_id
      DATASET_ID = google_bigquery_dataset.retail.dataset_id
      TABLE_ID   = google_bigquery_table.transactions.table_id
    }

    # Concurrency: how many requests one instance handles simultaneously
    # Keep at 1 for simplicity; increase for high-throughput scenarios
    max_instance_request_concurrency = 1
  }

  # --- Pub/Sub trigger via EventArc ---
  event_trigger {
    trigger_region        = var.region
    event_type            = "google.cloud.pubsub.topic.v1.messagePublished"
    pubsub_topic          = google_pubsub_topic.receipts.id
    service_account_email = google_service_account.function_sa.email

    # RETRY: re-deliver the message on non-200 / exception (up to 7 days)
    retry_policy = "RETRY_POLICY_RETRY"
  }

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
    app        = "retail-receipt-processor"
  }

  depends_on = [
    google_project_service.apis,
    google_project_iam_member.bq_job_user,
    google_bigquery_dataset_iam_member.bq_data_editor,
    google_service_account_iam_member.pubsub_token_creator,
    google_project_iam_member.eventarc_service_agent,
  ]
}
