resource "azurerm_log_analytics_workspace" "main" {
  name                = "${var.prefix}-law"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

# Azure Monitor Agent on the Windows VM
resource "azurerm_virtual_machine_extension" "ama" {
  name                       = "AzureMonitorAgent"
  virtual_machine_id         = azurerm_windows_virtual_machine.endpoint.id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorWindowsAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
}

# Collect disk performance counters from the VM
resource "azurerm_monitor_data_collection_rule" "disk" {
  name                = "${var.prefix}-disk-dcr"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = var.tags

  destinations {
    log_analytics {
      workspace_resource_id = azurerm_log_analytics_workspace.main.id
      name                  = "log-analytics"
    }
  }

  data_flow {
    streams      = ["Microsoft-Perf"]
    destinations = ["log-analytics"]
  }

  data_sources {
    performance_counter {
      name                          = "disk-counters"
      streams                       = ["Microsoft-Perf"]
      sampling_frequency_in_seconds = 60
      counter_specifiers = [
        "\\LogicalDisk(*)\\% Free Space",
        "\\LogicalDisk(*)\\Free Megabytes"
      ]
    }
  }
}

# Link the data collection rule to the VM
resource "azurerm_monitor_data_collection_rule_association" "vm_disk" {
  name                    = "${var.prefix}-vm-dcr-assoc"
  target_resource_id      = azurerm_windows_virtual_machine.endpoint.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.disk.id
}

# Webhook action group - fires to n8n when alert triggers
resource "azurerm_monitor_action_group" "n8n_webhook" {
  name                = "${var.prefix}-n8n-webhook"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "n8nclean"
  tags                = var.tags

  webhook_receiver {
    name        = "n8n-trigger"
    service_uri = "http://${azurerm_container_group.n8n.fqdn}:5678/webhook/disk-alert"
  }
}

# Alert when disk free space drops below 10%
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "disk_alert" {
  name                 = "${var.prefix}-disk-alert"
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  scopes               = [azurerm_log_analytics_workspace.main.id]
  severity             = 2
  window_duration      = "PT5M"
  evaluation_frequency = "PT5M"
  tags                 = var.tags

  criteria {
    query = <<-QUERY
      Perf
      | where ObjectName == "LogicalDisk" and CounterName == "% Free Space"
      | where InstanceName == "C:"
      | where CounterValue < 10
      | summarize AggregatedValue = avg(CounterValue) by Computer, bin(TimeGenerated, 5m)
    QUERY

    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0

    dimension {
      name     = "Computer"
      operator = "Include"
      values   = ["*"]
    }
  }

  action {
    action_groups = [azurerm_monitor_action_group.n8n_webhook.id]
  }
}
