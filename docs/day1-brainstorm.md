# Day 1 - Brainstorming (2026-05-08)

## Origin

Senior engineer mentioned n8n during an interview. Combined with a real-world pain point: Tanium leaving behind .msi residue files that fill up endpoint disk space. The idea: automate the detection and cleanup using n8n + Terraform + Azure.

## The Pain Point

At work, Tanium deploys patches and software to endpoints. After installation, it leaves behind installer files:
- `.msi` packages in `C:\Windows\Temp`
- `.msp` patches in `C:\Windows\Installer`
- `.cab` files in `C:\ProgramData\Tanium\Downloads`

Nobody cleans them up. Over weeks, these files accumulate. Disks fill up. Users complain. Helpdesk tickets pile up. IT manually RDPs into machines and deletes files one by one.

This is a repeatable, automatable problem.

## The Approach

Build it in the Azure lab (19 days of free trial remaining) with simulated Tanium residue. The automation logic is identical whether files are real or simulated.

**Simulate the problem:** PowerShell script drops fake .msi files in Tanium-style paths on Azure Windows VMs.

**Detect the problem:** Azure Monitor watches disk space (replaces SolarWinds in the lab). n8n also runs hourly proactive scans.

**Fix the problem:** n8n orchestrates the entire pipeline on a single canvas - receives alerts, scans VMs, decides what to delete, executes cleanup, logs results, sends notifications.

**Deploy everything with Terraform:** VMs, networking, n8n container, monitoring, storage - all as code.

## Why This Project

1. Solves a real IT operations pain point
2. Combines Terraform + n8n + Azure + PowerShell in one project
3. Visually demoable (n8n canvas, before/after disk charts)
4. Translates directly to enterprise environments
5. n8n is trending (187K GitHub stars, $60M funded)
6. The pattern works with any alerting tool (SolarWinds, Datadog, Tanium, SCCM)

## Key Decisions

- **n8n over Power Automate:** Open-source, self-hostable, more visual, no M365 licensing dependency
- **Azure Container Instance over AKS:** Simpler, cheaper for a lab - AKS is overkill for one container
- **Azure Monitor over custom scripts:** Production-realistic, same pattern enterprises use
- **Simulate Tanium residue:** Can't access Tanium outside of work, but the automation logic is identical

## Questions to Resolve

- [ ] Should n8n use SQLite or PostgreSQL? (PostgreSQL is production-grade but costs more)
- [ ] How many VMs to simulate? (2-3 should be enough to show the concept)
- [ ] Should we add a Grafana dashboard or keep reporting in n8n?
- [ ] Auto-approve cleanup or require manual approval step in n8n?
- [ ] What's the minimum file age before cleanup? (7 days seems safe)

## Resources

- n8n docs: https://docs.n8n.io
- n8n Azure Run Command: HTTP Request node with Azure REST API
- Terraform AzureRM provider: https://registry.terraform.io/providers/hashicorp/azurerm
- n8n Terraform provider: https://github.com/kodflow/terraform-provider-n8n
- Azure Monitor webhook actions: https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/action-groups

## Next Steps

- Day 2: Start Terraform scaffolding (resource group, networking, VMs)
