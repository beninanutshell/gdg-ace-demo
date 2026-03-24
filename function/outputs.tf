# =============================================================================
# outputs.tf
# =============================================================================

output "function_name" {
  description = "Cloud Run Function name."
  value       = google_cloudfunctions2_function.receipt_processor.name
}

output "function_uri" {
  description = "HTTPS endpoint of the underlying Cloud Run service."
  value       = google_cloudfunctions2_function.receipt_processor.service_config[0].uri
}

output "pubsub_topic" {
  description = "Full Pub/Sub topic name to publish test messages."
  value       = google_pubsub_topic.receipts.name
}

output "pubsub_topic_id" {
  description = "Full resource ID of the Pub/Sub topic."
  value       = google_pubsub_topic.receipts.id
}

output "bq_table" {
  description = "Fully qualified BigQuery table reference."
  value       = "${var.project_id}.${google_bigquery_dataset.retail.dataset_id}.${google_bigquery_table.transactions.table_id}"
}

output "service_account_email" {
  description = "Email of the custom function service account."
  value       = google_service_account.function_sa.email
}

output "source_bucket" {
  description = "GCS bucket storing the function source archive."
  value       = google_storage_bucket.function_source.name
}
