variable "service_project_id" {
  description = "GCP service project where compute resources are deployed."
  type        = string
}

variable "host_project_id" {
  description = "GCP host project owning the Shared VPC."
  type        = string
}

variable "region" {
  description = "GCP region for all regional resources."
  type        = string
}

variable "vpc_name" {
  description = "Shared VPC network name (in host project)."
  type        = string
}

variable "subnet_instances" {
  description = "Subnet name for GCE instances (in host project)."
  type        = string
}

variable "machine_type" {
  description = "GCE machine type for web server instances."
  type        = string
}

variable "disk_size_gb" {
  description = "Boot disk size in GB."
  type        = number
  default     = 20
}

variable "mig_base_name" {
  description = "Base name for MIG instances."
  type        = string
  default     = "cymbal-web"
}

variable "mig_min_replicas" {
  description = "Minimum number of instances in the MIG."
  type        = number
  default     = 2
}

variable "mig_max_replicas" {
  description = "Maximum number of instances in the MIG (autoscaling ceiling)."
  type        = number
  default     = 6
}

variable "autoscaler_target_cpu" {
  description = "Target CPU utilization for autoscaling (0.0–1.0)."
  type        = number
  default     = 0.6
}

variable "network_tags" {
  description = "Network tags applied to instances (must match existing firewall rules)."
  type        = list(string)
}
