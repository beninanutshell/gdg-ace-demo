# =============================================================================
# instance_template.tf — Instance template (Debian + Apache + Cymbal page)
# =============================================================================

resource "google_compute_instance_template" "cymbal_web" {
  project = var.service_project_id
  region  = var.region

  name_prefix  = "${var.mig_base_name}-tpl-"
  machine_type = var.machine_type
  description  = "Cymbal Superstore web server — Debian 12 + Apache2"

  # Triggers a rolling replace when the template changes
  lifecycle {
    create_before_destroy = true
  }

  # ---------------------------------------------------------------------------
  # Boot disk — Debian 12 (Bookworm), balanced PD
  # ---------------------------------------------------------------------------
  disk {
    source_image = "debian-cloud/debian-12"
    auto_delete  = true
    boot         = true
    disk_type    = "pd-balanced"
    disk_size_gb = var.disk_size_gb
  }

  # ---------------------------------------------------------------------------
  # Network interface — Shared VPC subnet, no external IP (best practice)
  # ---------------------------------------------------------------------------
  network_interface {
    network    = data.google_compute_network.shared_vpc.self_link
    subnetwork = data.google_compute_subnetwork.instances.self_link
    # No access_config block → instance gets no ephemeral external IP
    # Use IAP (tag: iap-ssh) for SSH access
  }

  # ---------------------------------------------------------------------------
  # Startup script — installs Apache and renders the Cymbal HTML page
  # ---------------------------------------------------------------------------
  metadata = {
    startup-script = file("${path.module}/startup-script.sh")
  }

  # ---------------------------------------------------------------------------
  # Network tags — must match existing firewall rules in host project
  #   allow-health-checks  → permits GCP HC probes (130.211.0.0/22, 35.191.0.0/16)
  #   iap-ssh              → permits IAP SSH (35.235.240.0/20)
  # ---------------------------------------------------------------------------
  tags = var.network_tags

  # ---------------------------------------------------------------------------
  # Service account — Compute default SA with minimal scope
  # (Swap for a custom SA in production)
  # ---------------------------------------------------------------------------
  service_account {
    scopes = ["cloud-platform"]
  }

  labels = {
    managed-by = "terraform"
    team       = "socle"
    env        = "demo"
    app        = "cymbal-web"
  }

  depends_on = [google_project_service.apis]
}
