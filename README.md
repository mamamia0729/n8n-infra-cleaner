# n8n-infra-cleaner

Automated endpoint cleanup pipeline built with n8n, Terraform, and Azure.

Detects and removes residual .msi/.msp/.cab files left behind by deployment tools like Tanium, SCCM, and Intune. Uses Azure Monitor for alerting, n8n for orchestration, and PowerShell for detection and remediation.

## The Problem

Endpoint management tools (Tanium, SCCM, Intune) deploy patches and software but often leave behind installer residue - .msi, .msp, .cab files sitting in temp directories. Nobody cleans them up. Disks fill up. Helpdesk tickets pile up.

## The Solution

A self-healing cleanup pipeline:

1. **Detect** - Azure Monitor alerts when disk usage exceeds threshold, or n8n cron scans proactively
2. **Analyze** - PowerShell scans known residue paths on the endpoint
3. **Decide** - Filter by file age (> 7 days) and size (> 50MB)
4. **Act** - Delete residue files via Azure Run Command
5. **Report** - Log results, send Teams/email notification, update dashboard

## Tech Stack

- **Terraform** - deploys all Azure infrastructure (VMs, n8n, monitoring, networking)
- **n8n** - orchestration layer, single canvas for the entire pipeline
- **Azure Monitor** - disk space alerting (simulates SolarWinds/Tanium alerts)
- **PowerShell** - detection and cleanup scripts on Windows endpoints
- **Azure Container Instance** - hosts n8n
- **Log Analytics** - collects VM disk metrics
- **Azure Blob Storage** - stores cleanup reports

## Architecture

See [docs/architecture.md](docs/architecture.md) for full diagrams.

## Project Timeline

| Day | Focus | Status |
|-----|-------|--------|
| 1 | Brainstorming, architecture, diagrams | Done |
| 2-4 | Terraform: VMs, networking, n8n container, storage | |
| 5-6 | PowerShell: seeder + scanner scripts | |
| 7-9 | n8n: webhook, filter logic, Azure Run Command | |
| 10-11 | n8n: notifications + logging | |
| 12-13 | End-to-end testing | |
| 14-15 | Dashboard (Grafana or n8n) | |
| 16-17 | Documentation, architecture diagrams, README | |
| 18 | Demo video, LinkedIn carousel | |
| 19 | Tear down Azure resources, final publish | |

## Cost Estimate (19 days on Azure)

- 2x B1s Windows VMs: ~$20
- 1x Container Instance (n8n): ~$5
- Storage + networking: ~$2
- **Total: ~$27**

## Author

Thinh Le
