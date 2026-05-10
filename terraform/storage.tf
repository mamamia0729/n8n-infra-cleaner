resource "azurerm_storage_account" "main" {
  name                     = "infracleaner${random_string.suffix.result}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  tags                     = var.tags
}

# Blob container for cleanup reports
resource "azurerm_storage_container" "reports" {
  name                  = "cleanup-reports"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# File share for n8n persistent data (SQLite DB, workflows)
resource "azurerm_storage_share" "n8n_data" {
  name                 = "n8n-data"
  storage_account_name = azurerm_storage_account.main.name
  quota                = 5
}
