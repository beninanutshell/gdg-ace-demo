# =============================================================================
# outputs.tf
# =============================================================================

output "load_balancer_ip" {
  description = "External IP of the Regional Application Load Balancer."
  value       = google_compute_forwarding_rule.cymbal_web.ip_address
}

output "cymbal_url" {
  description = "Public URL of the Cymbal Superstore demo site."
  value       = "http://${google_compute_forwarding_rule.cymbal_web.ip_address}"
}

output "instance_template_name" {
  description = "Name of the latest instance template."
  value       = google_compute_instance_template.cymbal_web.name
}

output "mig_name" {
  description = "Name of the Regional Managed Instance Group."
  value       = google_compute_region_instance_group_manager.cymbal_web.name
}

output "mig_self_link" {
  description = "Self-link of the MIG (useful for gcloud commands)."
  value       = google_compute_region_instance_group_manager.cymbal_web.self_link
}

output "backend_service_name" {
  description = "Name of the regional backend service."
  value       = google_compute_region_backend_service.cymbal_web.name
}

output "health_check_name" {
  description = "Name of the HTTP health check."
  value       = google_compute_region_health_check.http.name
}
