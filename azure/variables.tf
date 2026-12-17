variable "azure_subscription_id" {
  description = "Azure Subscription ID (from `az account show --query id -o tsv`)"
  type        = string
}

variable "location" {
  description = "Azure region (default ukwest — unrestricted Free Trial VM capacity)"
  type        = string
  default     = "ukwest"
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
  default     = "v1.2.1"
}

variable "enable_azure_app_service" {
  description = "Optional Azure App Service Web App (new Free Trial subscriptions sometimes start with 0 App Service quota)"
  type        = bool
  default     = false
}
