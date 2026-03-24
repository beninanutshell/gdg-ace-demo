# =============================================================================
# load_balancer.tf — Regional External Application Load Balancer (Envoy)
#
# Stack:
#   Forwarding Rule (EXTERNAL_MANAGED)
#     └─► Regional Target HTTP Proxy
#           └─► Regional URL Map
#                 └─► Regional Backend Service
#                       └─► MIG (named port: http)
#                       └─► Health Check (HTTP /index.html)
#
# The proxy-only subnet (purpose=REGIONAL_MANAGED_PROXY) is pre-existing in the 
# host project — Terraform only reads it via data source.
# =============================================================================

# ---------------------------------------------------------------------------
# Health check — HTTP on port 80, path /index.html
# ---------------------------------------------------------------------------
resource "google_compute_region_health_check" "http" {
  project = var.service_project_id
  name    = "${var.mig_base_name}-hc-http"
  region  = var.region

  description         = "HTTP health check for Cymbal web instances"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = 80
    request_path = "/index.html"
  }
}

# ---------------------------------------------------------------------------
# Regional Backend Service
# load_balancing_scheme = EXTERNAL_MANAGED → Envoy-based regional LB
# ---------------------------------------------------------------------------
resource "google_compute_region_backend_service" "cymbal_web" {
  project     = var.service_project_id
  region      = var.region
  name        = "${var.mig_base_name}-backend"
  description = "Backend service for Cymbal web MIG"

  protocol              = "HTTP"
  port_name             = "http"             # matches named_port in MIG
  load_balancing_scheme = "EXTERNAL_MANAGED" # required for Envoy / regional L7 LB
  timeout_sec           = 30

  health_checks = [google_compute_region_health_check.http.id]

  backend {
    group           = google_compute_region_instance_group_manager.cymbal_web.instance_group
    balancing_mode  = "UTILIZATION"
    capacity_scaler = 1.0
  }

  log_config {
    enable      = true
    sample_rate = 1.0 # log 100% of requests — useful for demo
  }
}

# ---------------------------------------------------------------------------
# Regional URL Map — simple catch-all to the backend service
# ---------------------------------------------------------------------------
resource "google_compute_region_url_map" "cymbal_web" {
  project         = var.service_project_id
  region          = var.region
  name            = "${var.mig_base_name}-url-map"
  description     = "URL map for Cymbal Superstore"
  default_service = google_compute_region_backend_service.cymbal_web.id
}

# ---------------------------------------------------------------------------
# Regional Target HTTP Proxy
# ---------------------------------------------------------------------------
resource "google_compute_region_target_http_proxy" "cymbal_web" {
  project = var.service_project_id
  region  = var.region
  name    = "${var.mig_base_name}-http-proxy"
  url_map = google_compute_region_url_map.cymbal_web.id
}

# ---------------------------------------------------------------------------
# Forwarding Rule — External ephemeral IP, port 80
# network / subnetwork must point to the Shared VPC network and
# the proxy-only subnet respectively.
# ---------------------------------------------------------------------------
resource "google_compute_forwarding_rule" "cymbal_web" {
  project     = var.service_project_id
  region      = var.region
  name        = "${var.mig_base_name}-fwd-rule"
  description = "Regional External Application LB — Cymbal Superstore"

  load_balancing_scheme = "EXTERNAL_MANAGED"
  target                = google_compute_region_target_http_proxy.cymbal_web.id
  port_range            = "80"
  ip_protocol           = "TCP"
  network               = data.google_compute_network.shared_vpc.self_link

}
