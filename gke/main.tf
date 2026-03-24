data "google_client_config" "default" {}

provider "kubernetes" {
  host                   = "https://${module.gke.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(module.gke.ca_certificate)
}

module "gke" {
  source  = "terraform-google-modules/kubernetes-engine/google//modules/beta-autopilot-private-cluster"
  version = "~> 43.0"

  project_id                      = var.project_id
  name                            = var.cluster_name
  regional                        = true
  region                          = var.region
  network_project_id              = var.vpc_project_id
  network                         = var.network_name
  subnetwork                      = var.subnet_name
  ip_range_pods                   = var.pods_range_name
  ip_range_services               = var.svc_range_name
  authenticator_security_group    = var.authenticator_security_group
  dns_allow_external_traffic      = true
  create_service_account          = false
  service_account                 = var.node_service_account
  release_channel                 = "REGULAR"
  enable_vertical_pod_autoscaling = true
  enable_private_endpoint         = true
  enable_private_nodes            = true
  node_pools_cgroup_mode          = "CGROUP_MODE_V2"
  deletion_protection             = false
  network_tags                    = ["allow-health-checks"]
}
