# =============================================================================
# pubsub.tf — Pub/Sub topic (trigger source)
# =============================================================================

resource "google_pubsub_topic" "receipts" {
  project = var.project_id
  name    = var.pubsub_topic_name

  # Message retention: keep undelivered messages for 7 days
  message_retention_duration = "604800s"

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
    app        = "retail-receipt-processor"
  }

  depends_on = [google_project_service.apis]
}

# ---------------------------------------------------------------------------
# Dead-letter topic — captures messages that fail after max delivery attempts
# ---------------------------------------------------------------------------
resource "google_pubsub_topic" "receipts_dlq" {
  project = var.project_id
  name    = "${var.pubsub_topic_name}-dlq"

  message_retention_duration = "604800s"

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
    app        = "retail-receipt-processor"
    type       = "dead-letter"
  }

  depends_on = [google_project_service.apis]
}
