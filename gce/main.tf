# =============================================================================
# main.tf — Provider, data sources, API enablement
# =============================================================================

terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.service_project_id
  region  = var.region
}

# ---------------------------------------------------------------------------
# Enable required APIs on the service project
# ---------------------------------------------------------------------------
locals {
  required_apis = [
    "compute.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.required_apis)

  project                    = var.service_project_id
  service                    = each.value
  disable_dependent_services = false
  disable_on_destroy         = false
}

# ---------------------------------------------------------------------------
# Data sources — Shared VPC network & subnets (owned by host project)
# ---------------------------------------------------------------------------
data "google_compute_network" "shared_vpc" {
  project = var.host_project_id
  name    = var.vpc_name
}

data "google_compute_subnetwork" "instances" {
  project = var.host_project_id
  region  = var.region
  name    = var.subnet_instances
}
