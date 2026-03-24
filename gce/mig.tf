# =============================================================================
# mig.tf — Regional Managed Instance Group + Autoscaler
# =============================================================================

# ---------------------------------------------------------------------------
# Regional MIG — distributes instances across zones in the specified region
# ---------------------------------------------------------------------------
resource "google_compute_region_instance_group_manager" "cymbal_web" {
  project            = var.service_project_id
  region             = var.region
  name               = "${var.mig_base_name}-mig"
  base_instance_name = var.mig_base_name
  description        = "Cymbal Superstore web tier — regional MIG"

  # Instance template version
  version {
    name              = "primary"
    instance_template = google_compute_instance_template.cymbal_web.self_link
  }

  # Named port — referenced by the backend service health check
  named_port {
    name = "http"
    port = 80
  }

  # Keep at least min_replicas healthy during rolling updates
  update_policy {
    type                  = "PROACTIVE" // PROACTIVE (default) or OPPORTUNISTIC
    minimal_action        = "REPLACE"
    max_surge_fixed       = 3
    max_unavailable_fixed = 3
    replacement_method    = "SUBSTITUTE"
  }

  # Auto-healing — replace instances that fail the health check for 300s
  auto_healing_policies {
    health_check      = google_compute_region_health_check.http.id
    initial_delay_sec = 300
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [google_compute_instance_template.cymbal_web]
}

# ---------------------------------------------------------------------------
# Regional autoscaler — scales on CPU utilization
# ---------------------------------------------------------------------------
resource "google_compute_region_autoscaler" "cymbal_web" {
  project = var.service_project_id
  region  = var.region
  name    = "${var.mig_base_name}-autoscaler"
  target  = google_compute_region_instance_group_manager.cymbal_web.id

  autoscaling_policy {
    min_replicas    = var.mig_min_replicas
    max_replicas    = var.mig_max_replicas
    cooldown_period = 60 # seconds — wait after scaling before re-evaluating

    cpu_utilization {
      target = var.autoscaler_target_cpu
    }
    scale_in_control {
      max_scaled_in_replicas {
        fixed = 3
      }
      time_window_sec = 60
    }
  }
}
