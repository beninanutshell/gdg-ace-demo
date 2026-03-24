# =============================================================================
# main.tf — Provider, APIs, data sources, source archive
# =============================================================================

terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# ---------------------------------------------------------------------------
# Data sources
# ---------------------------------------------------------------------------
data "google_project" "current" {
  project_id = var.project_id
}

# ---------------------------------------------------------------------------
# Enable required APIs
# ---------------------------------------------------------------------------
locals {
  required_apis = [
    "cloudfunctions.googleapis.com",   # Cloud Functions API (legacy namespace, still required)
    "run.googleapis.com",              # Cloud Run (underlies 2nd gen functions)
    "eventarc.googleapis.com",         # EventArc (Pub/Sub → function trigger)
    "pubsub.googleapis.com",           # Pub/Sub
    "bigquery.googleapis.com",         # BigQuery
    "cloudbuild.googleapis.com",       # Cloud Build (function deployment)
    "artifactregistry.googleapis.com", # Artifact Registry (function container image)
    "storage.googleapis.com",          # GCS (function source upload)
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.required_apis)

  project                    = var.project_id
  service                    = each.value
  disable_dependent_services = false
  disable_on_destroy         = false
}

# ---------------------------------------------------------------------------
# Zip the function source (auto-detects changes via output_md5)
# ---------------------------------------------------------------------------
data "archive_file" "function_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../src"
  output_path = "${path.module}/.build/function-source.zip"
}
