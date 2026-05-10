# Error Log - n8n Infra Cleaner

Tracking every error encountered during the build and how it was resolved.

---

## Day 2 - Terraform Infrastructure (2026-05-10)

### Error 1: Azure CLI not installed
- **What happened:** `az` command not found on Ubuntu
- **Fix:** Installed via `curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash`

### Error 2: `az login` opened in text browser (w3m)
- **What happened:** No GUI browser configured, `az login` tried to open w3m in the terminal
- **Fix:** Used `az login --use-device-code` instead, which gives a code to enter at https://login.microsoft.com/device in a real browser

### Error 3: HashiCorp apt source list malformed (line breaks)
- **What happened:** Terminal auto-wrapped long commands, causing the apt source entry to split across multiple lines. `apt-get update` failed with "Malformed entry 1 in list file"
- **Attempts:**
  1. Tried `echo ... | sudo tee` - terminal wrapped it
  2. Tried `sudo bash -c 'echo ...'` - terminal wrapped it
  3. Tried variable assignment + tee - terminal wrapped it
- **Fix:** Manually edited `/etc/apt/sources.list.d/hashicorp.list` with vim to put everything on one line

### Error 4: Standard_B1ms VM SKU not available
- **What happened:** `terraform apply` failed with `SkuNotAvailable: Standard_B1ms is currently not available in location 'southcentralus'`
- **Attempts:**
  1. Checked B-series availability - all unrestricted B-series in southcentralus are ARM-based (p-suffix), won't run Windows
  2. Checked B1ms in eastus, centralus, westus2, eastus2 - not available anywhere (deprecated)
- **Fix:** Switched to `Standard_D2alds_v7` (2 vCPU, 4GB RAM) - cheapest x86 SKU available in southcentralus

### Error 5: Docker Hub rate limiting on n8n image pull
- **What happened:** ACI failed to create with `RegistryErrorResponse: An error response is received from the docker registry 'index.docker.io'`
- **Attempts:**
  1. Retried after 30 seconds - same error
  2. Pinned version `docker.io/n8nio/n8n:1.93.0` instead of `latest` - same error
- **Fix:** Switched to GitHub Container Registry: `ghcr.io/n8n-io/n8n:1.93.0`

### Error 6: n8n secure cookie error
- **What happened:** n8n UI showed "Your n8n server is configured to use a secure cookie, however you are either visiting this via an insecure URL"
- **Why:** n8n defaults to secure cookies (HTTPS), but our lab uses HTTP
- **Fix:** Added `N8N_SECURE_COOKIE = "false"` environment variable in n8n.tf

### Error 7: n8n SQLite schema error on account creation
- **What happened:** Creating the owner account failed with `SQLITE_ERROR: no such column: User.role`
- **Why:** n8n 1.93.0 created a database, then we redeployed. Possible schema mismatch between versions or corrupted migration
- **Attempts:**
  1. Tried deleting SQLite files from Azure File Share - files were locked by running container (`SharingViolation`)
  2. Deleted the container first with `az container delete`
  3. Deleted database.sqlite, database.sqlite-shm, database.sqlite-wal from file share
- **Fix:** Downgraded to `ghcr.io/n8n-io/n8n:1.76.1` and redeployed with a clean file share. Fresh database created on startup.

### Error 8: n8n URL timed out after container recreation
- **What happened:** `ERR_CONNECTION_TIMED_OUT` when visiting the FQDN after redeploying
- **Why:** Container got a new public IP (`20.189.20.42`) but DNS was still pointing to old IP
- **Fix:** Used direct IP `http://20.189.20.42:5678` instead. DNS propagation catches up eventually.
