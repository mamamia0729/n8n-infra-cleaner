# Architecture - n8n Infra Cleaner

## High-Level Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                        AZURE CLOUD                              │
│                                                                 │
│  ┌─────────────┐     ┌──────────────┐     ┌──────────────────┐ │
│  │ Windows VMs │     │ Azure Monitor│     │ n8n (Container   │ │
│  │ (Endpoints) │────>│ + Log        │────>│  Instance)       │ │
│  │             │     │ Analytics    │     │                  │ │
│  └──────┬──────┘     └──────────────┘     └────────┬─────────┘ │
│         │                                          │           │
│         │         Azure Run Command                │           │
│         │<─────────────────────────────────────────┘           │
│         │                                                       │
│         │  ┌──────────────┐  ┌──────────────┐                  │
│         │  │ Azure Blob   │  │ Teams/Email  │                  │
│         │  │ (Reports)    │  │ (Alerts)     │                  │
│         │  └──────────────┘  └──────────────┘                  │
│         │                                                       │
└─────────┘───────────────────────────────────────────────────────┘
```

## Real World vs Lab Mapping

```
┌──────────────────────┐          ┌──────────────────────┐
│     REAL WORLD       │          │     OUR LAB          │
│                      │          │                      │
│  SolarWinds          │  ------> │  Azure Monitor       │
│  (disk alert)        │          │  (disk alert)        │
│                      │          │                      │
│  Tanium sensor       │  ------> │  PowerShell task     │
│  (detects .msi)      │          │  (scans for .msi)    │
│                      │          │                      │
│  Tanium leaves       │  ------> │  Seeder script       │
│  residue files       │          │  (fake .msi files)   │
│                      │          │                      │
│  ServiceNow ticket   │  ------> │  n8n notification    │
│  (remediation)       │          │  (Teams/email)       │
│                      │          │                      │
│  Manual cleanup      │  ------> │  Automated cleanup   │
│  (RDP + delete)      │          │  (Azure Run Command) │
└──────────────────────┘          └──────────────────────┘
```

## n8n Workflow - Single Canvas

Three entry points, one pipeline:

```
TRIGGERS (any of these can start the flow)
──────────────────────────────────────────

  [Azure Monitor Webhook]     [Cron: Every Hour]     [Manual Button]
   disk > 90% alert            proactive scan          for demos
         │                          │                      │
         └────────────┬─────────────┘──────────────────────┘
                      v

ANALYZE
──────────────────────────────────────────

  ┌─────────────────────────────────────┐
  │  Azure Run Command                  │
  │  Run PowerShell on target VM:       │
  │                                     │
  │  Scan paths:                        │
  │   - C:\Windows\Temp\*.msi           │
  │   - C:\ProgramData\Tanium\*         │
  │   - C:\Windows\Installer\*.msp      │
  │   - C:\Windows\Temp\*.cab           │
  │                                     │
  │  Return: filename, size, age, path  │
  └──────────────────┬──────────────────┘
                     v

DECIDE
──────────────────────────────────────────

  ┌─────────────────────────────────────┐
  │  Filter node:                       │
  │   - File older than 7 days? AND     │
  │   - File larger than 50MB?          │
  │                                     │
  │         YES            NO           │
  │          │              │            │
  │          v              v            │
  │       [Clean]     [Log + Skip]      │
  └─────────────────────────────────────┘

ACT (if YES)
──────────────────────────────────────────

  ┌─────────────────────────────────────┐
  │  Azure Run Command                  │
  │  Run cleanup PowerShell:            │
  │                                     │
  │  1. Record disk space BEFORE        │
  │  2. Delete flagged files            │
  │  3. Record disk space AFTER         │
  │  4. Return: files deleted, GB freed │
  └──────────────────┬──────────────────┘
                     v

REPORT
──────────────────────────────────────────

  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐
  │ Azure Blob   │  │ Teams/Email  │  │ Grafana      │
  │              │  │              │  │ Dashboard    │
  │ Save JSON    │  │ "Cleaned     │  │              │
  │ report:      │  │  2.3 GB from │  │ Disk usage   │
  │ - VM name    │  │  VM-01,      │  │ over time,   │
  │ - files      │  │  deleted 4   │  │ cleanup      │
  │ - size freed │  │  .msi files" │  │ events       │
  │ - timestamp  │  │              │  │              │
  └──────────────┘  └──────────────┘  └──────────────┘
```

## Terraform Resource Map

What Terraform creates:

```
terraform/
│
├── networking/
│   ├── azurerm_virtual_network        (lab-vnet, 10.0.0.0/16)
│   ├── azurerm_subnet                 (vm-subnet, 10.0.1.0/24)
│   ├── azurerm_subnet                 (n8n-subnet, 10.0.2.0/24)
│   └── azurerm_network_security_group (allow SSH/RDP/n8n port)
│
├── compute/
│   ├── azurerm_windows_virtual_machine (endpoint-vm-01, B1s)
│   ├── azurerm_windows_virtual_machine (endpoint-vm-02, B1s)
│   ├── azurerm_network_interface       (x2)
│   └── azurerm_public_ip              (x2, for RDP access)
│
├── n8n/
│   ├── azurerm_container_group        (n8n on ACI)
│   ├── azurerm_postgresql_flexible_server (n8n database)
│   └── azurerm_public_ip             (n8n web UI access)
│
├── monitoring/
│   ├── azurerm_log_analytics_workspace
│   ├── azurerm_monitor_data_collection_rule (disk metrics)
│   ├── azurerm_monitor_scheduled_query_rules_alert_v2
│   └── azurerm_monitor_action_group   (webhook to n8n)
│
└── storage/
    └── azurerm_storage_account        (cleanup reports)
    └── azurerm_storage_container      (reports blob container)
```

## PowerShell Scripts

```
scripts/
│
├── seed-residue.ps1
│   Drops fake .msi/.msp/.cab files to simulate Tanium residue:
│   - C:\Windows\Temp\tanium-patch-KB5034441.msi       (500MB)
│   - C:\ProgramData\Tanium\Downloads\update-7.4.msi   (200MB)
│   - C:\Windows\Temp\tanium-scan-result.msi            (300MB)
│   - C:\Windows\Installer\cleanup-cache.msp            (150MB)
│   - C:\Windows\Temp\tanium-deploy-7.4.8.cab           (100MB)
│
├── scan-residue.ps1
│   Scans known paths for residue files:
│   - Returns JSON: [{filename, path, sizeMB, ageDays}]
│   - Filters: .msi, .msp, .cab extensions
│   - Paths: C:\Windows\Temp, C:\ProgramData\Tanium, C:\Windows\Installer
│
└── clean-residue.ps1
    Deletes flagged files and reports results:
    - Accepts file list as input
    - Records disk free space before and after
    - Returns JSON: {filesDeleted, gbFreed, diskBefore, diskAfter}
```

## Data Flow Summary

```
1. Azure Monitor detects disk > 90%
         |
2. Fires webhook to n8n
         |
3. n8n triggers scan-residue.ps1 on the VM via Azure Run Command
         |
4. Script returns list of residue files as JSON
         |
5. n8n filters: only files > 50MB and > 7 days old
         |
6. n8n triggers clean-residue.ps1 on the VM via Azure Run Command
         |
7. Script deletes files, returns disk space recovered
         |
8. n8n saves report to Azure Blob Storage
         |
9. n8n sends Teams/email notification with summary
         |
10. Grafana dashboard updates with new data point
```

## Simulating Tanium Residue (The Lab Trick)

Since we don't have Tanium in the lab, we simulate its behavior:

1. Run `seed-residue.ps1` on each VM to create fake installer files
2. These files sit in the same paths real Tanium would use
3. The scanner and cleaner scripts work identically on real or fake files
4. For demos, run the seeder, wait, then trigger the n8n workflow

This means the entire pipeline is production-ready. Swap "fake files" for "real Tanium residue" and it works the same way.

## Security Considerations

- n8n runs inside the VNet, not exposed to public internet (optional)
- Azure Run Command uses managed identity, no passwords stored
- Cleanup scripts only target specific file extensions in specific paths
- All actions are logged to Blob Storage for audit trail
- Delete operations are logged BEFORE execution for rollback reference
