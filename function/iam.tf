# =============================================================================
# iam.tf — Custom service account + least-privilege IAM bindings
# =============================================================================
#
# Roles granted to the function SA:
# ┌─────────────────────────────────────┬──────────────────────────────────────┐
# │ Role                                │ Scope                                │
# ├─────────────────────────────────────┼──────────────────────────────────────┤
# │ roles/bigquery.dataEditor           │ BQ dataset (insert rows)             │
# │ roles/bigquery.jobUser              │ Project (run BQ streaming jobs)      │
# │ roles/run.invoker                   │ Cloud Run service (EventArc trigger)  │
# └─────────────────────────────────────┴──────────────────────────────────────┘
#
# Additional binding for EventArc/Pub/Sub plumbing:
# • The Pub/Sub service agent needs roles/iam.serviceAccountTokenCreator
#   on the function SA so it can generate OIDC tokens for EventArc.
# =============================================================================

# ---------------------------------------------------------------------------
# Custom Service Account
# ---------------------------------------------------------------------------
resource "google_service_account" "function_sa" {
  project      = var.project_id
  account_id   = "sa-${var.function_name}"
  display_name = "Receipt Processor — Cloud Run Function SA"
  description  = "Runtime identity for the ${var.function_name} Cloud Run Function."

  depends_on = [google_project_service.apis]
}

# ---------------------------------------------------------------------------
# BigQuery — dataEditor on the dataset (not project-wide)
# ---------------------------------------------------------------------------
resource "google_bigquery_dataset_iam_member" "bq_data_editor" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.retail.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${google_service_account.function_sa.email}"
}

# ---------------------------------------------------------------------------
# BigQuery — jobUser at project level (required for streaming inserts)
# ---------------------------------------------------------------------------
resource "google_project_iam_member" "bq_job_user" {
  project = var.project_id
  role    = "roles/bigquery.jobUser"
  member  = "serviceAccount:${google_service_account.function_sa.email}"
}

# ---------------------------------------------------------------------------
# Cloud Run — invoker on the specific Cloud Run service
# (Cloud Functions 2nd gen creates a Cloud Run service with the same name)
# EventArc uses this SA to call the function endpoint via OIDC.
# ---------------------------------------------------------------------------
resource "google_cloud_run_v2_service_iam_member" "invoker" {
  project  = var.project_id
  location = var.region
  name     = var.function_name # Cloud Run service name == function name

  role   = "roles/run.invoker"
  member = "serviceAccount:${google_service_account.function_sa.email}"

  depends_on = [google_cloudfunctions2_function.receipt_processor]
}

# ---------------------------------------------------------------------------
# Pub/Sub service agent → serviceAccountTokenCreator on function SA
#
# Required so Pub/Sub can generate an OIDC token on behalf of the function SA
# when delivering messages via EventArc.
# ---------------------------------------------------------------------------
resource "google_service_account_iam_member" "pubsub_token_creator" {
  service_account_id = google_service_account.function_sa.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

# ---------------------------------------------------------------------------
# EventArc service agent — required when using Pub/Sub triggers with EventArc
# (Google-managed SA; just needs the eventarc.serviceAgent role)
# ---------------------------------------------------------------------------
resource "google_project_iam_member" "eventarc_service_agent" {
  project = var.project_id
  role    = "roles/eventarc.serviceAgent"
  member  = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-eventarc.iam.gserviceaccount.com"

  depends_on = [google_project_service.apis]
}
