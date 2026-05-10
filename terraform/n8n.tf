resource "azurerm_container_group" "n8n" {
  name                = "${var.prefix}-n8n"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = local.n8n_dns_label
  tags                = var.tags

  identity {
    type = "SystemAssigned"
  }

  container {
    name   = "n8n"
    image  = var.n8n_image
    cpu    = 1
    memory = 1.5

    ports {
      port     = 5678
      protocol = "TCP"
    }

    environment_variables = {
      N8N_HOST                = "0.0.0.0"
      N8N_PORT                = "5678"
      N8N_PROTOCOL            = "http"
      WEBHOOK_URL             = "http://${local.n8n_fqdn}:5678/"
      N8N_DIAGNOSTICS_ENABLED = "false"
      N8N_SECURE_COOKIE       = "false"
    }

    volume {
      name                 = "n8n-data"
      mount_path           = "/home/node/.n8n"
      share_name           = azurerm_storage_share.n8n_data.name
      storage_account_name = azurerm_storage_account.main.name
      storage_account_key  = azurerm_storage_account.main.primary_access_key
    }
  }
}

# n8n needs VM Contributor to run commands on VMs
resource "azurerm_role_assignment" "n8n_vm_contributor" {
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Virtual Machine Contributor"
  principal_id         = azurerm_container_group.n8n.identity[0].principal_id
}

# n8n needs Blob Data Contributor to write cleanup reports
resource "azurerm_role_assignment" "n8n_storage" {
  scope                = azurerm_storage_account.main.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_container_group.n8n.identity[0].principal_id
}
