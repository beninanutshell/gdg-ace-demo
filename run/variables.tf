variable "project_id" {
  description = "GCP service project where compute resources are deployed."
  type        = string
}

variable "region" {
  description = "GCP region for all regional resources."
  type        = string
}

variable "image" {
  description = "Container image for Cloud Run service."
  type        = string
}
