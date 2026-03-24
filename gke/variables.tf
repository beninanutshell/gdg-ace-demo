variable "project_id" {
  description = "The ID of the project in which the resource belongs."
  type        = string
}

variable "vpc_project_id" {
  description = "The ID of the project where the VPC network is located."
  type        = string
}

variable "region" {
  description = "The region in which the resource belongs."
  type        = string
}

variable "cluster_name" {
  description = "The name of the GKE cluster."
  type        = string
}

variable "network_name" {
  description = "The name of the VPC network."
  type        = string
}

variable "subnet_name" {
  description = "The name of the subnet."
  type        = string
}

variable "pods_range_name" {
  description = "The name of the secondary IP range for pods."
  type        = string
}
variable "svc_range_name" {
  description = "The name of the secondary IP range for services."
  type        = string
}

variable "authenticator_security_group" {
  description = "The name of the security group to be used for cluster authentication."
  type        = string
}

variable "node_service_account" {
  description = "The email of the service account to be used by the cluster nodes."
  type        = string
}

variable "default_workload_pool" {
  description = "The default workload identity pool for the cluster."
  type        = string
}
