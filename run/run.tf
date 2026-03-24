resource "google_cloud_run_v2_service" "cymbal_web" {
  project  = var.project_id
  location = var.region
  name     = "cymbal-web"

  ingress = "INGRESS_TRAFFIC_ALL"

  template {
    # Replace with your actual service account email if needed
    # service_account = "cloud-run-sa@your-service-project-id.iam.gserviceaccount.com"

    scaling {
      min_instance_count = 0
      max_instance_count = 10
    }

    max_instance_request_concurrency = 1

    containers {
      image = var.image
      command = [
        "sh", "-c",
        "envsubst < /usr/share/nginx/html/index.html > /tmp/index.html && cp /tmp/index.html /usr/share/nginx/html/index.html && exec nginx -g 'daemon off;'"
      ]
      env {
        name  = "GOOGLE_CLOUD_PROJECT"
        value = var.project_id
      }
      env {
        name  = "CLOUD_RUN_REGION"
        value = var.region
      }
      env {
        name  = "CLOUD_RUN_EXECUTION_ENVIRONMENT"
        value = "gen2"
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      ports {
        container_port = 80
      }
    }
  }
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.cymbal_web.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

output "cloud_run_url" {
  value = google_cloud_run_v2_service.cymbal_web.uri
}
