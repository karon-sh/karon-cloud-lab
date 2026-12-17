variable "gcp_project" {
  description = "Dedicated GCP project ID (e.g. karon-cloud-lab)"
  type        = string
}

variable "gcp_region" {
  description = "GCP region (default europe-west2 London)"
  type        = string
  default     = "europe-west2"
}

variable "allowed_cidr" {
  description = "Your public IP/32 for SSH"
  type        = string
}

variable "karon_server_url" {
  description = "Central karon-server URL (e.g. http://<aws-server-ip>:8080)"
  type        = string
}

variable "karon_api_key" {
  description = "Bearer API key for karon-server"
  type        = string
  sensitive   = true
}

variable "karon_version" {
  description = "Published Karon release tag"
  type        = string
  default     = "v1.2.0"
}

variable "enable_gke" {
  description = "Optional: spin up a zonal GKE Standard cluster (1 free control plane per GCP billing account!)"
  type        = bool
  default     = false
}
