# Day 2 Walkthrough - Terraform Infrastructure

## The Reverse Engineer: Start From What's Running

You just deployed 17 Azure resources with one command. Let's walk backwards from what's live to understand why each piece exists.

---

## What you see right now

Open https://portal.azure.com → Resource Groups → `infra-cleaner-rg`. You'll see a list of resources. Here's what each one does, explained by following the data flow.

---

## Start at the end: n8n is running

**What it is:** n8n is the brain. It's a workflow automation tool, like a visual scripting engine.

**What it does:** It receives alerts, decides what to do, runs commands on VMs, and sends notifications.

**How it got there:**

```
n8n.tf creates:
  azurerm_container_group.n8n  →  a Linux container running the n8n Docker image
```

Think of Azure Container Instance (ACI) like a single Docker container running in the cloud. No server to manage, no Kubernetes cluster. You give it an image, it runs it.

Key decisions in the Terraform:
- `cpu = 1, memory = 1.5` - minimum resources, keeps cost low
- `ip_address_type = "Public"` - so you can reach the web UI from your browser
- `dns_name_label` - gives it a readable URL instead of just an IP
- `N8N_SECURE_COOKIE = "false"` - because we're using HTTP, not HTTPS (lab only)

**But where does n8n store its data?** If the container restarts, everything inside it is gone. That's why we mounted an Azure File Share:

```
storage.tf creates:
  azurerm_storage_share.n8n_data  →  a network drive mounted at /home/node/.n8n
```

n8n saves its SQLite database, workflows, and credentials to `/home/node/.n8n`. By mounting a File Share there, the data survives container restarts.

---

## One step back: n8n needs permission to do things

n8n isn't just a dashboard. It needs to:
1. Run PowerShell scripts on the Windows VM (Azure Run Command)
2. Save cleanup reports to Blob Storage

Without permission, Azure blocks everything. That's what role assignments do:

```
n8n.tf creates:
  azurerm_role_assignment.n8n_vm_contributor   →  "you can run commands on VMs"
  azurerm_role_assignment.n8n_storage          →  "you can write to blob storage"
```

The container has a **managed identity** - think of it as an invisible Azure account attached to the container. Instead of hardcoding passwords, Azure says "this container IS this identity, and this identity has these permissions."

```hcl
identity {
  type = "SystemAssigned"    # Azure creates the identity automatically
}
```

---

## Another step back: what triggers n8n?

Azure Monitor watches the VM's disk space. When it drops below 10% free, it fires a webhook to n8n.

```
monitoring.tf creates:
  azurerm_log_analytics_workspace.main              →  where metrics data lives
  azurerm_monitor_data_collection_rule.disk          →  "collect disk metrics every 60s"
  azurerm_monitor_data_collection_rule_association   →  "collect FROM this specific VM"
  azurerm_virtual_machine_extension.ama              →  agent on the VM that sends metrics
  azurerm_monitor_scheduled_query_rules_alert_v2     →  "alert if disk < 10% free"
  azurerm_monitor_action_group.n8n_webhook           →  "when alert fires, POST to n8n"
```

The chain: VM agent collects disk metrics → sends to Log Analytics → query runs every 5 min → if disk < 10% free → webhook fires → n8n receives it.

The KQL query that triggers the alert:
```sql
Perf
| where ObjectName == "LogicalDisk" and CounterName == "% Free Space"
| where InstanceName == "C:"
| where CounterValue < 10
| summarize AggregatedValue = avg(CounterValue) by Computer, bin(TimeGenerated, 5m)
```

Translation: "Look at the Perf table. Find disk free space readings for the C: drive. If any computer has less than 10% free in the last 5 minutes, that's a match."

---

## Another step back: what VM is being monitored?

```
vm.tf creates:
  azurerm_public_ip.vm                        →  static IP so you can RDP in
  azurerm_network_interface.vm                →  connects the VM to the network
  azurerm_windows_virtual_machine.endpoint    →  Windows Server 2022, simulates an endpoint
```

This is the machine that "has the Tanium residue problem." In the real world, this would be a user's workstation or a server with leftover .msi files filling up the disk.

Key decisions:
- `Standard_D2alds_v7` - cheapest x86 VM available (B1ms was sold out in southcentralus)
- `2022-datacenter-azure-edition-smalldisk` - 30GB OS disk, so it fills up fast for demos
- `computer_name = "endpoint-vm-01"` - Windows hostnames max 15 chars, separate from the Azure resource name
- `identity { type = "SystemAssigned" }` - the VM gets its own identity for Azure Monitor Agent

---

## Another step back: where does the VM live?

```
networking.tf creates:
  azurerm_virtual_network.main                          →  10.0.0.0/16 address space
  azurerm_subnet.vm                                     →  10.0.1.0/24 for VMs
  azurerm_network_security_group.vm                     →  firewall rules
  azurerm_network_security_rule.rdp                     →  allow RDP (port 3389) inbound
  azurerm_subnet_network_security_group_association.vm   →  attach firewall to subnet
```

The VNet is a private network. The subnet carves out a range for VMs. The NSG acts as a firewall - without the RDP rule, you couldn't remote into the VM.

---

## The foundation: everything needs a home

```
main.tf creates:
  azurerm_resource_group.main  →  "infra-cleaner-rg" in southcentralus
  random_password.vm_admin     →  20-char password for the VM
  random_string.suffix         →  6-char random string for unique names
```

Resource groups are Azure's folder system. Every resource lives inside one. When you're done with the project, `terraform destroy` deletes the group and everything in it.

The random suffix solves a real problem: storage account names and DNS labels must be globally unique across ALL of Azure. "infracleaner" alone would probably be taken. "infracleaner4989k7" is unique.

---

## The plumbing: variables and outputs

```
variables.tf  →  knobs you can turn without touching the code
outputs.tf    →  values printed after deploy (VM IP, n8n URL, etc.)
```

Variables with defaults mean you can deploy with zero configuration. The only required input is `subscription_id` in terraform.tfvars (which is gitignored so it never hits GitHub).

---

## Where does cleanup report data go?

```
storage.tf creates:
  azurerm_storage_account.main       →  "infracleaner4989k7" (LRS = cheapest replication)
  azurerm_storage_container.reports  →  "cleanup-reports" blob container
  azurerm_storage_share.n8n_data     →  "n8n-data" file share (mounted in n8n container)
```

One storage account, two purposes:
1. **Blob container** - n8n will save JSON cleanup reports here after each run
2. **File share** - n8n's database and config (mounted as a volume in the container)

---

## The full picture, bottom to top

```
terraform.tfvars          your subscription ID (secret, gitignored)
        ↓
main.tf                   resource group + random values
        ↓
networking.tf             VNet → Subnet → NSG (allow RDP)
        ↓
vm.tf                     Windows VM (the "dirty endpoint")
        ↓
storage.tf                storage account (reports + n8n data)
        ↓
n8n.tf                    n8n container + permissions (VM + Storage)
        ↓
monitoring.tf             Log Analytics → disk metrics → alert → webhook → n8n
        ↓
outputs.tf                print the important stuff (IPs, URLs, passwords)
```

---

## File-by-file summary

| File | Resources | Purpose |
|------|-----------|---------|
| main.tf | 3 | Provider config, resource group, random values |
| variables.tf | 0 | Input knobs (region, VM size, prefix) |
| networking.tf | 5 | Private network + firewall |
| vm.tf | 3 | Windows endpoint VM |
| storage.tf | 3 | Blob storage + file share |
| n8n.tf | 3 | n8n container + IAM permissions |
| monitoring.tf | 6 | Metrics pipeline + alerting |
| outputs.tf | 0 | Print results |

**Total: 23 resources from 8 files.**

---

## What's next (Day 3-4)

The infrastructure is deployed but empty. Next steps:
- Day 3-4: Terraform refinements if needed, test RDP into VM
- Day 5-6: PowerShell scripts (seed fake .msi files, scan, clean)
- Day 7-9: Wire up n8n workflows to orchestrate the whole pipeline
