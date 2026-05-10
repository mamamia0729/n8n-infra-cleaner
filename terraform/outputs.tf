output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "vm_public_ip" {
  value = azurerm_public_ip.vm.ip_address
}

output "vm_admin_username" {
  value = var.vm_admin_username
}

output "vm_admin_password" {
  value     = random_password.vm_admin.result
  sensitive = true
}

output "n8n_url" {
  value = "http://${azurerm_container_group.n8n.fqdn}:5678"
}

output "storage_account_name" {
  value = azurerm_storage_account.main.name
}
