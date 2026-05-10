variable "prefix" {
  description = "Prefix for all resource names"
  type        = string
  default     = "infra-cleaner"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "southcentralus"
}

variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "vm_size" {
  description = "Size for Windows endpoint VM"
  type        = string
  default     = "Standard_D2alds_v7"
}

variable "vm_admin_username" {
  description = "Admin username for Windows VM"
  type        = string
  default     = "azureuser"
}

variable "n8n_image" {
  description = "Docker image for n8n"
  type        = string
  default     = "ghcr.io/n8n-io/n8n:1.76.1"
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    project     = "n8n-infra-cleaner"
    environment = "lab"
  }
}
