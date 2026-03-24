variable "project_id" {
  description = "GCP Project ID where all resources will be deployed."
  type        = string
}

variable "region" {
  description = "GCP region for all regional resources (Cloud Run, Pub/Sub, GCS)."
  type        = string
}

variable "bq_location" {
  description = "BigQuery dataset location (multi-region or region)."
  type        = string
}

variable "function_name" {
  description = "Name of the Cloud Run Function (2nd gen)."
  type        = string
  default     = "receipt-processor"
}

variable "pubsub_topic_name" {
  description = "Pub/Sub topic name that triggers the function."
  type        = string
  default     = "retail-receipts"
}

variable "bq_dataset_id" {
  description = "BigQuery dataset ID."
  type        = string
  default     = "retail_demo"
}

variable "bq_table_id" {
  description = "BigQuery table ID for transactions."
  type        = string
  default     = "transactions"
}

variable "function_memory" {
  description = "Memory allocated to each function instance."
  type        = string
  default     = "256Mi"
}

variable "function_timeout_seconds" {
  description = "Max execution time per invocation (seconds)."
  type        = number
  default     = 60
}

variable "function_max_instances" {
  description = "Maximum number of concurrent function instances."
  type        = number
  default     = 10
}
