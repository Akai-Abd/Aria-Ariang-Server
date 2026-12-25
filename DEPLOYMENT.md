<p align="center">
  <a href="https://github.com/Akai-Abd/Aria-Ariang-Server/releases/tag/v1.4.1"><img src="https://img.shields.io/badge/Release-v1.4.1-22c55e?logo=github&logoColor=white" alt="Release v1.4.1" /></a>
  <a href="README.md"><img src="https://img.shields.io/badge/Docs-README-0ea5e9?logo=markdown&logoColor=white" alt="README" /></a>
  <a href="MAINTENANCE_CHEAT_SHEET.md"><img src="https://img.shields.io/badge/Docs-Cheat%20Sheet-0ea5e9?logo=markdown&logoColor=white" alt="Maintenance Cheat Sheet" /></a>
  <a href="Aria-Ariang%20Server.md"><img src="https://img.shields.io/badge/Docs-PRD%20%26%20Architecture-6366f1?logo=markdown&logoColor=white" alt="PRD and Architecture" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license" /></a>
</p>

<div align="center">

<table aria-label="Primary links">
<tr>
<td width="33%" align="center">
  <a href="#part-a-local">
    <strong>Part A: Local HTTP</strong>
  </a><br />
  <sub>Laptop / PC · WSL2 · Zero TLS</sub>
</td>
<td width="33%" align="center">
  <a href="#part-b-vps-cloudflare">
    <strong>Part B: VPS + Cloudflare</strong>
  </a><br />
  <sub>Origin CA · mTLS · Zero Trust Access</sub>
</td>
<td width="33%" align="center">
  <a href="#part-e-troubleshooting">
    <strong>Part E: Troubleshooting</strong>
  </a><br />
  <sub>Portainer token · Logs · Instant fixes</sub>
</td>
</tr>
</table>

</div>

<p align="center"><a href="#choose-your-path">Jump to deployment paths ↓</a></p>

# Deployment Guide

Get **Aria-AriaNg Server** (`v1.4.1`) running smoothly from scratch on either your **local machine** or a **VPS** — in one clean setup step.

```text
choose mode -> ./setup.sh -> TLS & edge auth -> docker compose up -> ./check.sh -> connect Rclone
```

<a id="choose-your-path"></a>
## Which Path Should I Pick?

| Scenario | Go to | Mode Flag | TLS / Auth |
| :--- | :--- | :--- | :--- |
| Testing on my laptop/PC (Windows, macOS, Linux) | **[Part A](#part-a-local)** | `--local` | Plain `http://localhost` (no certs) |
| Running 24/7 on a VPS with a domain on Cloudflare | **[Part B](#part-b-vps-cloudflare)** | `--cloudflare` | Origin CA + AOP mTLS + Access |
| Running on a VPS with your own domain, *without* Cloudflare | **[Part C](#part-c-vps-direct)** | `--direct` | Let's Encrypt + HTTP Basic Auth |
| Connecting Google Drive, OneDrive, MEGA, Dropbox, S3 | **[Part D](#part-d-rclone)** | — | OAuth via `rclone config` |
| Fixing a broken route, login, or Portainer token | **[Part E](#part-e-troubleshooting)** | — | Canonical troubleshooting log |

> [!IMPORTANT]
> [setup.sh](setup.sh) supports three deployment modes (`--local`, `--cloudflare`, and `--direct`) and sets `NGINX_CONF` in `.env` automatically without modifying the tracked [aria2-nginx.conf](aria2-nginx.conf). Local installs use [aria2-nginx.local.conf](aria2-nginx.local.conf) (plain `http://localhost` + `http://rclone.localhost`, zero TLS/mTLS errors). VPS installs render a git-ignored `aria2-nginx.active.conf` for your domain. Existing production setups with no `NGINX_CONF` keep using `aria2-nginx.conf` unchanged.

## Table of Contents

- [Part A: Run on a Local Machine](#part-a-local)
- [Part B: Deploy on a VPS with Cloudflare (Recommended)](#part-b-vps-cloudflare)
- [Part C: Deploy on a VPS *Without* Cloudflare](#part-c-vps-direct)
- [Part D: Connect Cloud Storage (Optional — Rclone)](#part-d-rclone)
- [Part E: Common Problems & Instant Fixes](#part-e-troubleshooting)
  - [Finding the Portainer Setup Token](#portainer-setup-token)
- [Everyday Commands](#everyday-commands)
- [Uninstall Completely](#uninstall)
- [What's Running After Deployment](#running-services)

---

<a id="part-a-local"></a>
## Part A: Run on a Local Machine

### Step 1 — Install prerequisites

- **Linux (Ubuntu/Debian):** install Docker, Git, and OpenSSL:
  ```bash
  sudo apt update && sudo apt install -y git curl openssl
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
  newgrp docker
  ```
- **Windows:** install **Docker Desktop** (enable WSL2 backend) + **Ubuntu** from Microsoft Store, then run all commands below inside the **Ubuntu (WSL2)** terminal.
- **macOS:** install **Docker Desktop** and make sure `git` and `openssl` are available.

Make sure nothing else is using ports `80` or `443`.

### Step 2 — Download the project

```bash
git clone https://github.com/Akai-Abd/Aria-Ariang-Server.git
cd Aria-Ariang-Server
```

### Step 3 — Run one-time local setup

```bash
chmod +x setup.sh check.sh deploy.sh
./setup.sh --local
```
*(If you run `./setup.sh` without flags in a terminal, press **Enter** to pick option `1) Local machine`.)*

Example output:
```text
🔧 [1/6] Ensuring directory structure...
📁 [2/6] Fixing Docker bind-mount targets...
🔐 [3/6] Configuring Environment & Credentials...
🗄️ [4/6] Initializing FileBrowser Quantum config...
🛡️ [5/6] Setting least-privilege directory and file permissions...
✅ [6/6] Pre-flight initialization complete!
```

This automatically:
- Creates folders (`downloads`, `aria2`, `rclone`, `script`, `certs`, `filebrowser-data`) and file bind-mounts (`aria2/upload.log`, `aria2/history.jsonl`, `aria2/backup.log`, `aria2/tracker.log`, `aria2/upload-queue.json`, `cloud-destinations.json`)
- Copies `.env.example` → `.env` with strong random passwords and matches your `PUID`/`PGID`
- Sets `DOMAIN=localhost` and `NGINX_CONF=./aria2-nginx.local.conf` (plain HTTP, **no Cloudflare mTLS**, **no `nexly.dpdns.org` redirects**)
- Seeds `aria2/aria2.conf` and `filebrowser-data/config.yaml` (`minLength: 10`)
- Sets least-privilege permissions (`750` on data/config dirs, `600` on secrets, keys, DB, and logs)

> [!WARNING]
> **Do NOT run `cp .env.example .env` after `./setup.sh`.** That overwrites your generated secrets and `PUID`/`PGID`. To check your generated credentials, run:
> ```bash
> grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN|NGINX_CONF)=' .env
> ```
> Example output *(your values will be unique random hex strings)*:
> ```env
> RPC_SECRET=a1b2c3d4e5f6...
> RCLONE_USER=admin
> RCLONE_PASS=9f8e7d6c5b4a...
> FB_USER=admin
> FB_PASS=3c2b1a0f9e8d...
> DOMAIN=localhost
> NGINX_CONF=./aria2-nginx.local.conf
> ```
> *(Optional)* Edit `.env` (`nano .env`) only if you want to change `TZ` (for example, `TZ=UTC` or `TZ=America/New_York`).

### Step 4 — Start all services & verify

```bash
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
```
Wait ~30 seconds, then verify both containers and live `http://localhost` routes:
```bash
docker compose -f docker-compose.yml ps
bash check.sh
```
All 6 containers (`aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, `portainer`, `nexly-dashboard`) should show **Up** (`healthy` where a healthcheck exists), and Section 6 (`WEB ACCESS & NGINX MODE`) should report **Local HTTP** with HTTP `200`/`302` for all 5 routes.

<details>
<summary><strong>Example <code>docker compose ps</code> and <code>bash check.sh</code> output</strong></summary>

```text
NAME              IMAGE                                                STATUS
aria2-pro         baba2580/aria2-pro:latest                            Up 2 minutes (healthy)
filebrowser       ghcr.io/gtsteffaniak/filebrowser:2.1.1-stable-slim   Up 2 minutes (healthy)
nexly-dashboard   baba2580/nexly-dashboard:latest                      Up 2 minutes (healthy)
nginx-proxy       nginx:alpine                                         Up 2 minutes (healthy)
portainer         portainer/portainer-ce:lts                           Up 2 minutes
rclone            rclone/rclone:1.76.1                                 Up 2 minutes (healthy)
```
*(It is normal that `portainer` shows `Up` without `(healthy)` — the distroless image has no `/bin/sh`.)*

```text
   SERVICE          STATUS                         UPTIME
   aria2-pro        Up (healthy)                   2m
   nginx-proxy      Up (healthy)                   2m
   rclone           Up (healthy)                   2m
   filebrowser      Up (healthy)                   2m
   portainer        Up                             2m
   nexly-dashboard  Up (healthy)                   2m

🌐  WEB ACCESS & NGINX MODE
   ✓  AriaNg           http://localhost/           (HTTP 200)
   ✓  Nexly Live       http://localhost/live/      (HTTP 200)
   ✓  FileBrowser      http://localhost/download/  (HTTP 200)
   ✓  Portainer        http://localhost/portainer/ (HTTP 200)
   ✓  Rclone GUI       http://rclone.localhost/    (HTTP 302)
```

</details>

### Step 5 — Open the apps in your browser

Use **`http://`** (no certificate warning!):

| App | URL | Login |
| :--- | :--- | :--- |
| **AriaNg** (Downloader) | `http://localhost/` | Paste `RPC_SECRET` inside Settings (see Step 6) |
| **Nexly Live Dashboard** | `http://localhost/live/` | No login locally |
| **FileBrowser Quantum** | `http://localhost/download/` | `FB_USER` / `FB_PASS` from `.env` |
| **Portainer** (Docker UI) | `http://localhost/portainer/` | Create admin account + one-time [`setup_token`](#portainer-setup-token) on first visit *(note spelling: `/portainer/`)* |
| **Rclone Web GUI** | `http://rclone.localhost/` | `RCLONE_USER` / `RCLONE_PASS` from `.env` |

*(`http://localhost/rclone/` automatically redirects to `http://rclone.localhost/login?url=http%3A%2F%2Frclone.localhost%2Frclone-api`. If `rclone.localhost` does not resolve on your computer, add this line to your hosts file:)*
```text
127.0.0.1 rclone.localhost
```
- **Linux / macOS:** `echo "127.0.0.1 rclone.localhost" | sudo tee -a /etc/hosts`
- **Windows:** open Notepad as Administrator → open `C:\Windows\System32\drivers\etc\hosts` → append `127.0.0.1 rclone.localhost` → save.

### Step 6 — Connect AriaNg to Aria2 (1-time)

1. Open `http://localhost/`.
2. Go to **AriaNg Settings → RPC**.
3. Fill in these exact values *(local example)*:
   - **Aria2 RPC Address:** `localhost`
   - **Protocol:** `HTTP` (or `WebSocket (ws)`)
   - **Port:** `80`
   - **RPC Path:** `jsonrpc`
   - **Aria2 RPC Secret Token:** paste the `RPC_SECRET` value from `.env` (for example, `a1b2c3d4e5f6...` — without quotes or `RPC_SECRET=`)
4. Reload the page — **Aria2 Status** should turn **Connected** (green).

---

<a id="part-b-vps-cloudflare"></a>
## Part B: Deploy on a VPS with Cloudflare (Recommended)

### What you need before starting

- A fresh **Ubuntu/Debian VPS** (1 GB RAM minimum, **2 GB+ recommended**; e.g. Oracle Cloud Always Free ARM, Hetzner, DigitalOcean)
- A **domain name** added to Cloudflare (free plan is enough)
- SSH access to your VPS

### Step 1 — Set up Cloudflare DNS & SSL mode

> *Examples below use `example.com` and `203.0.113.10` — replace them with **your** real domain and VPS IP.*

1. In Cloudflare **DNS → Records**, add two **A records** pointing to your VPS public IP, both with **Proxy status = Proxied (orange cloud)**:

   | Type | Name | Content (IPv4) | Proxy status |
   | :--- | :--- | :--- | :--- |
   | `A` | `@` (`example.com`) | `203.0.113.10` | Proxied (orange cloud) |
   | `A` | `rclone` (`rclone.example.com`) | `203.0.113.10` | Proxied (orange cloud) |

2. Go to **SSL/TLS → Overview** and set encryption mode to **Full (strict)**.

### Step 2 — Open firewall ports on your VPS provider

- **Most VPS providers:** allow inbound **TCP `22`**, **TCP `80`**, and **TCP `443`**.
- **Oracle Cloud (important extra step):** go to **Networking → Virtual Cloud Networks → your VCN → Default Security List → Add Ingress Rules** and add TCP `80` and TCP `443` from `0.0.0.0/0` (or Cloudflare IP ranges). Add TCP/UDP `6888` only if you enable inbound BitTorrent/DHT in [docker-compose.yml](docker-compose.yml).

### Step 3 — Run the automated installer on your VPS

SSH into your server and run [deploy.sh](deploy.sh) with your domain (no `https://`, no trailing slash):
```bash
# Replace example.com with your domain
curl -fsSL https://raw.githubusercontent.com/Akai-Abd/Aria-Ariang-Server/main/deploy.sh | DOMAIN=example.com bash
cd ~/Aria-Ariang-Server
```
This installs system packages (`git`, `curl`, `jq`, `apache2-utils`, `iptables-persistent`), opens OS firewall ports `80`/`443`, installs Docker, clones the repo, runs `./setup.sh --mode cloudflare --domain yourdomain.com` (generating git-ignored `aria2-nginx.active.conf` and fetching `certs/authenticated_origin_pull_ca.pem`), pulls Docker Hub images, and starts the stack.

> [!NOTE]
> If you prefer manual setup instead of `deploy.sh`, install Docker (`curl -fsSL https://get.docker.com | sudo sh && sudo usermod -aG docker "$USER" && newgrp docker`), clone the repo, and run `./setup.sh --cloudflare --domain yourdomain.com`.

### Step 4 — Review `.env` (optional)

Your domain and generated secrets are already saved in `.env` (`setup.sh` rejects empty or `changeme` values). Edit `.env` only if you want to customize timezone, Rclone tuning, or `BACKUP_DEST`:
```bash
nano .env
```

Save your generated credentials:
```bash
grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN|NGINX_CONF)=' .env
```

### Step 5 — Install Cloudflare Origin CA + enable Authenticated Origin Pulls

1. In Cloudflare, go to **SSL/TLS → Origin Server → Create Certificate**:
   - Keep **Generate private key and CSR with Cloudflare**
   - Hostnames *(example)*: `example.com`, `*.example.com`
   - Validity: 15 years (default)
   - Click **Create**.
2. Save the **Origin Certificate** to `certs/aria2.pem`:
   ```bash
   nano certs/aria2.pem
   ```
3. Save the **Private Key** to `certs/aria2.key` and lock permissions:
   ```bash
   nano certs/aria2.key
   chmod 600 certs/aria2.key
   ```
4. Verify `certs/authenticated_origin_pull_ca.pem` was fetched by `setup.sh` (download manually if your server was offline):
   ```bash
   ls -l certs/authenticated_origin_pull_ca.pem || \
     curl -fsSL https://developers.cloudflare.com/ssl/static/authenticated_origin_pull_ca.pem -o certs/authenticated_origin_pull_ca.pem
   ```
   Example output:
   ```text
   -rw-r--r-- 1 ubuntu ubuntu 2167 Dec 25 12:00 certs/authenticated_origin_pull_ca.pem
   ```
5. In Cloudflare **SSL/TLS → Origin Server**, toggle **Authenticated Origin Pulls** to **ON**.

### Step 6 — Protect your server with Cloudflare Zero Trust Access

1. Open **Cloudflare Zero Trust → Access → Applications → Add an application → Self-hosted**.
2. **Application 1 (Main login protection):**
   - Domain 1 *(example)*: `example.com` (leave path empty)
   - Domain 2 *(example)*: `rclone.example.com` (leave path empty)
   - Policy: **Allow** → Emails → enter your own email address (for example, `you@example.com`).
3. **Application 2 (Allow Aria2 RPC with its token):**
   - Domain *(example)*: `example.com`, Path: `jsonrpc`
   - Policy: **Bypass** → Everyone. *(Aria2 still enforces `RPC_SECRET`.)*

### Step 7 — Restart Nginx & verify everything

```bash
docker compose -f docker-compose.yml up -d --remove-orphans
docker compose -f docker-compose.yml restart nginx-proxy
docker compose -f docker-compose.yml ps
./check.sh
```

> [!IMPORTANT]
> Always pass `-f docker-compose.yml` on production servers if a local `docker-compose.override.yml` exists; otherwise Compose attempts local image builds instead of pulling pre-built Docker Hub images.

#### Service URLs

| Service | URL *(example: `example.com`)* | Authentication |
| :--- | :--- | :--- |
| **AriaNg** | `https://example.com/` | Cloudflare Access + `RPC_SECRET` in Settings → RPC (`HTTPS`/`wss`, port `443`, path `jsonrpc`) |
| **Aria2 RPC** | `https://example.com/jsonrpc` | Access Bypass + `RPC_SECRET` |
| **Nexly Live Dashboard** | `https://example.com/live/` | Cloudflare Access |
| **FileBrowser Quantum** | `https://example.com/download/` | Cloudflare Access + `FB_USER` / `FB_PASS` |
| **Portainer** | `https://example.com/portainer/` | Cloudflare Access + initial admin setup ([`setup_token`](#portainer-setup-token)) |
| **Rclone Web GUI** | `https://rclone.example.com/` (`/rclone/` redirects here) | Cloudflare Access + `RCLONE_USER` / `RCLONE_PASS` |

---

<a id="part-c-vps-direct"></a>
## Part C: Deploy on a VPS *Without* Cloudflare

If you want to connect directly to your domain (no Cloudflare proxy):

1. Run **Step 2** from Part B, clone the repo, and run *(replace `example.com` with your domain)*:
   ```bash
   ./setup.sh --direct --domain example.com
   ```
   This renders git-ignored `aria2-nginx.active.conf` with Cloudflare mTLS commented out and generates a SAN self-signed cert in `certs/`.
2. **Turn on HTTP Basic Auth** so your server is password-protected (required on a public IP):
   - Edit `aria2-nginx.active.conf` (`nano aria2-nginx.active.conf`).
   - Inside **both** `listen 443 ssl;` `server { ... }` blocks, add `auth_basic`, and disable it only on `/jsonrpc` and `/rclone-api/` (example):
     ```nginx
     server {
         listen 443 ssl;
         server_name example.com;

         auth_basic "Restricted";
         auth_basic_user_file /etc/nginx/.htpasswd;

         location ^~ /jsonrpc {
             auth_basic off;
             # ...existing proxy settings...
         }
     }

     server {
         listen 443 ssl;
         server_name rclone.example.com;

         auth_basic "Restricted";
         auth_basic_user_file /etc/nginx/.htpasswd;

         location ^~ /rclone-api/ {
             auth_basic off;
             # ...existing proxy settings...
         }
     }
     ```
     *(So Aria2 uses `RPC_SECRET` and Rclone API uses `RCLONE_USER`/`RCLONE_PASS` instead of colliding with `.htpasswd`.)*
   - Uncomment `- ./.htpasswd:/etc/nginx/.htpasswd:ro` under `nginx-proxy.volumes` in [docker-compose.yml](docker-compose.yml), then re-run `./setup.sh` to generate `.htpasswd` with `FB_USER` / `FB_PASS` from `.env`.
   - *(Optional)* Also set `DASHBOARD_USER` / `DASHBOARD_PASS` in `.env` for app-level auth on Nexly Live.
3. Replace the self-signed `certs/aria2.pem` and `certs/aria2.key` with valid **Let's Encrypt** certificates (or mount Certbot's certs and add a `certbot` service with a reload hook).
4. Start/restart and verify:
   ```bash
   docker compose -f docker-compose.yml up -d --remove-orphans
   docker exec nginx-proxy nginx -t && docker exec nginx-proxy nginx -s reload
   ./check.sh
   ```
   Example `nginx -t` output:
   ```text
   nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
   nginx: configuration file /etc/nginx/nginx.conf test is successful
   ```

---

<a id="part-d-rclone"></a>
## Part D: Connect Cloud Storage (Optional — Rclone)

Cloud providers (Google Drive, OneDrive, etc.) need a browser to log in, so authorize on your **local machine** first:

```bash
# 1. On your local machine (with browser access):
rclone config
# Follow the prompts (example for Google Drive):
#   n (New remote) -> name: gdrive -> Storage: drive -> scope: 1 -> auto config: y

# Verify your remote was saved:
rclone listremotes
# Example output:
# gdrive:

# 2. Either paste the block from ~/.config/rclone/rclone.conf into:
#    Nexly Live (/live/) → Control Center → rclone.conf tab → Save Config
#    OR copy directly via scp (example IP: 203.0.113.10):
scp ~/.config/rclone/rclone.conf ubuntu@203.0.113.10:~/Aria-Ariang-Server/rclone/
ssh ubuntu@203.0.113.10 "chmod 600 ~/Aria-Ariang-Server/rclone/rclone.conf && cd ~/Aria-Ariang-Server && docker compose -f docker-compose.yml restart rclone dashboard"

# 3. Verify the container sees your remote (note --config flag because HOME=/tmp):
docker exec rclone rclone listremotes --config="/config/rclone/rclone.conf"
# Example output:
# gdrive:
```

Then add and enable destinations in **Nexly Live → Control Center → Cloud → Add Destination** (or edit `cloud-destinations.json` directly). Example `cloud-destinations.json`:
```json
{
  "destinations": [
    {
      "id": "gdrive-main",
      "name": "Google Drive (Main)",
      "remote": "gdrive",
      "path": "Aria2Downloads",
      "enabled": true,
      "icon": "📁"
    }
  ]
}
```
*(The `"remote"` value must match the section name in `rclone/rclone.conf`, e.g., `[gdrive]` → `"gdrive"`.)*

Completed downloads are uploaded automatically and deleted locally **only** after every enabled destination succeeds.

---

<a id="part-e-troubleshooting"></a>
## Part E: Common Problems & Instant Fixes

> [!TIP]
> This section is the canonical troubleshooting log for **Aria-AriaNg Server** — add newly discovered setup or runtime issues here so all fixes stay in one place.

| Problem | Cause | Fix |
| :--- | :--- | :--- |
| **Portainer asks for a "setup token" on first login** | Fresh Portainer CE `lts` (`2.39.4+` / `2.43+`) requires a one-time `setup_token=` printed to container logs on startup | See **[Finding the Portainer Setup Token](#portainer-setup-token)** below (Docker Desktop UI, terminal, Podman, Kubernetes, and optional bypass flags). |
| **Portainer shows no health status or `docker exec portainer sh` fails** | `portainer/portainer-ce:lts` is a distroless image with no `/bin/sh` | Expected. Verify it's running via `docker ps` / `docker logs portainer` or HTTP `http://localhost/portainer/` instead of `docker exec`. |
| **Pages won't open on `localhost` (`/`, `/live/`, `/download/`, `/portainer/`, `/rclone/`)** | Old `aria2-nginx.conf` (Cloudflare mTLS + `nexly.dpdns.org` redirect) is active, or browser cached a `301` redirect | Run `./setup.sh --local && docker compose -f docker-compose.yml up -d --force-recreate nginx-proxy`, clear browser site data for `localhost` (or try incognito), and run `bash check.sh`. Check spelling: `/portainer/` (not `/potainer/`). |
| **AriaNg shows "Disconnected"** | RPC address, protocol, port, path, or secret doesn't match your mode | Open **AriaNg Settings → RPC**. Use `HTTP`/`ws`, port `80` (local) or `HTTPS`/`wss`, port `443` (VPS), path `jsonrpc`, and `RPC_SECRET` from `.env`. |
| **Secret mismatch / login fails after running `cp .env.example .env`** | Copying `.env.example` after `./setup.sh` overwrote generated secrets | Never overwrite `.env` after `./setup.sh`. Match `rpc-secret=` in `aria2/aria2.conf` with `.env` (or remove `.env` + `aria2/aria2.conf` + `filebrowser-data/config.yaml` on a fresh install and re-run `./setup.sh --local`). |
| **`nginx-proxy` keeps restarting** | Missing `authenticated_origin_pull_ca.pem` or bad cert path | Check `docker compose -f docker-compose.yml logs nginx-proxy`. Run `./setup.sh --local` (local), download the CA cert (Part B Step 5), or run `./setup.sh --direct --domain yourdomain.com`. |
| **HTTP 400 ("No required SSL certificate was sent")** | Direct-to-origin request while Cloudflare mTLS is ON | On local machines, switch with `./setup.sh --local`. On VPS, visit via your Cloudflare-proxied domain and ensure **Authenticated Origin Pulls** is ON in Cloudflare SSL/TLS → Origin Server. |
| **Cloudflare 522 / 526** | Firewall blocked or wrong SSL mode | Open ports `80`/`443` (plus Oracle VCN Security List), check DNS A records, set SSL mode to **Full (strict)**, and verify `certs/aria2.pem` + `certs/aria2.key` match your domain. |
| **Aria2 `errorCode=16: Permission denied`** | `downloads/` owned by root instead of `${PUID}:${PGID}` | Re-run `./setup.sh` inside the project folder to repair ownership and permissions. |
| **Aria2 auto-paused unexpectedly** | **Disk Space Guard** triggered when free space dropped below `DISK_GUARD_MIN_FREE_GB` | Check the Disk Space Guard banner in `/live/` (`GET /api/disk-guard`), free disk space, or adjust `DISK_GUARD_MIN_FREE_GB` in `.env`. |
| **FileBrowser won't start or rejects login** | Missing or unreadable `filebrowser-data/config.yaml` | Run `docker compose -f docker-compose.yml stop filebrowser && ./setup.sh && docker compose -f docker-compose.yml up -d filebrowser`. |
| **Rclone Web GUI missing under `/rclone/` or `rclone.localhost` won't resolve** | `rclone/rclone:1.76.1` (`rclone gui`) requires root `/` path | Access via `http://rclone.localhost/` (local) or `https://rclone.yourdomain.com/` (VPS). `/rclone/` redirects there automatically. On local machines, add `127.0.0.1 rclone.localhost` to `/etc/hosts` (`C:\Windows\System32\drivers\etc\hosts` on Windows). |
| **Local files remain after download finishes** | Safe cleanup keeps files when no cloud destination is enabled or any upload fails | Check `aria2/upload.log`, `docker logs rclone`, and the **Queue** tab in `/live/` (`aria2/upload-queue.json`), then click **Retry** or **Delete**. |
| **`/live/` still shows old UI after `docker compose pull`** | Multi-arch image build in GitHub Actions hasn't finished yet, or browser cache | Wait for the release workflow to finish, hard-refresh the browser (`Ctrl+Shift+R`), and re-run `docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d`. |
| **Port 80/443 already in use (local)** | Another app (Apache/Nginx/IIS/Caddy) holds the ports | Stop the other web server and re-run `docker compose -f docker-compose.yml up -d`. |
| **Docker tries to build instead of pulling** | A local `docker-compose.override.yml` exists | Always pass `-f docker-compose.yml` to `docker compose` commands. |
| **BitTorrent downloads stay at 0 peers** | Inbound BT/DHT port `6888` is commented out | Uncomment ports `6888:6888/tcp` and `6888:6888/udp` in [docker-compose.yml](docker-compose.yml) and open TCP/UDP `6888` in your firewall/VCN. |
| **Windows: `.sh` scripts or `grep` commands fail** | Commands run in PowerShell/CMD instead of WSL2 | Run `./setup.sh` and `check.sh` inside **Ubuntu (WSL2)**. In PowerShell, replace `grep <text>` with `Select-String <text>`. |

<a id="portainer-setup-token"></a>
### Finding the Portainer Setup Token

Starting with Portainer CE `lts` (`2.39.4+` / `2.43+`), fresh instances require a one-time **setup token** during initial admin creation (official guide: [Portainer Setup Token FAQ](https://docs.portainer.io/faqs/installing/setup-token)). The token is printed in the container logs and **regenerates on every container restart**, so always copy the latest one. Once setup finishes, it is saved in the `portainer_data` volume and won't be asked again unless that volume is deleted.

- **Docker Desktop (UI — easiest):**
  1. Open **Docker Desktop → Containers**.
  2. Click the `portainer` container (image `portainer/portainer-ce:lts`).
  3. Open the **Logs** tab and press `Ctrl+F` / `Cmd+F` to search for `setup_token`.
  4. Copy **only the value after `setup_token=`** and paste it into the Portainer setup screen.
     Example log line:
     ```text
     level=info msg="starting Portainer" version=2.43.0
     level=info msg="setup token generated" setup_token=EXAMPLE_TOKEN_VALUE_NOT_REAL
     ```
     Paste `EXAMPLE_TOKEN_VALUE_NOT_REAL` (not the whole log line and not `setup_token=`).
- **Terminal (find container name if unsure):**
  ```bash
  # 1. Find the container name
  docker ps --format "table {{.Names}}\t{{.Image}}" | grep -i portainer
  ```
  Example output:
  ```text
  NAMES       IMAGE
  portainer   portainer/portainer-ce:lts
  ```
  ```bash
  # 2. Print the setup_token line using the name from the NAMES column
  # Docker (Linux / macOS / WSL2)
  docker logs portainer 2>&1 | grep setup_token

  # Windows PowerShell
  docker logs portainer 2>&1 | Select-String setup_token

  # Podman
  podman ps --format "table {{.Names}}\t{{.Image}}" | grep -i portainer
  podman logs portainer 2>&1 | grep setup_token

  # Kubernetes
  kubectl get pods -A | grep -i portainer
  kubectl logs <pod_name> -n <namespace> | grep setup_token
  ```
- **No token showing?** Restart the `portainer` container (`docker restart portainer` or click **Restart** in Docker Desktop) and check the logs again.

<details>
<summary><strong>Optional startup overrides (disable or fix <code>setup_token</code>)</strong></summary>

Only if you want to skip or customize the token in `docker-compose.yml` under `services.portainer`:
```yaml
portainer:
  image: portainer/portainer-ce:lts
  container_name: portainer
  # Option A: disable setup token completely (only on trusted/local networks)
  command: -H unix:///var/run/docker.sock -b /portainer/ --no-setup-token
  # Option B: or set your own fixed token
  # command: -H unix:///var/run/docker.sock -b /portainer/ --setup-token YOUR_CUSTOM_TOKEN
  # Option C: or disable via environment variable
  # environment:
  #   - PORTAINER_NO_SETUP_TOKEN=1
```
*(You can also pass `--admin-password <password>` or `--admin-password-file <path>` to pre-set the admin password and skip the token.)*

</details>

---

<a id="everyday-commands"></a>
## Everyday Commands

```bash
# Check health dashboard
./check.sh

# Check container status
docker compose -f docker-compose.yml ps

# View logs for one service (examples: nginx-proxy, aria2-pro, rclone, dashboard, filebrowser, portainer)
docker compose -f docker-compose.yml logs -f --tail=50 nginx-proxy
# Press Ctrl+C to stop following logs.

# Get Portainer first-time setup token
docker compose -f docker-compose.yml logs portainer | grep setup_token
# Example output: portainer  | ... setup_token=EXAMPLE_TOKEN_VALUE_NOT_REAL

# Restart a single service after changing its config
docker compose -f docker-compose.yml restart nginx-proxy
# Example output: [+] Restarting 1/1  ✔ Container nginx-proxy  Started

# Restart everything
docker compose -f docker-compose.yml restart

# Update to latest images
docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans

# Stop everything (keeps data & volumes)
docker compose -f docker-compose.yml down
# Example output: [+] Running 7/7  ✔ Network aria2-net  Removed
```

---

<a id="uninstall"></a>
## Uninstall Completely

Everything installed by [setup.sh](setup.sh) and Docker Compose lives inside Docker and the `Aria-Ariang-Server/` directory. No systemd services, cron jobs, or system packages are added, and `/etc/hosts` is not modified.

> [!CAUTION]
> The commands below permanently delete `downloads/`, `rclone/rclone.conf`, `.env`, `filebrowser-data/`, `certs/`, and the `portainer_data` volume. Back up anything you want to keep before proceeding.

1. **Remove containers, network, `portainer_data` volume, and pulled images** (run inside `Aria-Ariang-Server/`):
   ```bash
   docker compose -f docker-compose.yml down -v --rmi all --remove-orphans
   ```
   *(Omit `--rmi all` if you want to keep cached Docker images. Images shared by another stack will not be deleted.)*

2. **Delete the cloned directory and all local data/secrets:**
   ```bash
   cd ..
   rm -rf Aria-Ariang-Server
   ```
   *(If you hit a permission error on `aria2/`, `rclone/`, `filebrowser-data/`, or `downloads/`, run `sudo rm -rf Aria-Ariang-Server`.)*

3. **Optional manual cleanup (only if you configured these yourself):**
   - Remove `127.0.0.1 rclone.localhost` from `/etc/hosts` if you added it.
   - Clear browser site data/cookies for `http://localhost` and `http://rclone.localhost`.

4. **Verify nothing remains:**
   ```bash
   docker ps -a | grep -E 'aria2-pro|nginx-proxy|rclone|filebrowser|portainer|nexly-dashboard' || echo "No containers left"
   docker volume ls | grep portainer_data || echo "No volume left"
   docker network ls | grep aria2-net || echo "No network left"
   ```
   Expected output:
   ```text
   No containers left
   No volume left
   No network left
   ```

---

<a id="running-services"></a>
## What's Running After Deployment

| Container | Purpose | Internal Port | Memory Limit |
| :--- | :--- | :---: | :---: |
| **aria2-pro** | Download engine + `crond` (trackers & backups) | `6800` | `512m` |
| **nginx-proxy** | Reverse proxy, TLS 1.2/1.3, AOP mTLS, AriaNg | `80`, `443` | `128m` |
| **rclone** | Cloud sync engine & `rclone gui` (`1.76.1`) | `5580`, `5572` | `640m` |
| **filebrowser** | FileBrowser Quantum web file manager (`PUID:PGID`) | `80` | `128m` |
| **portainer** | Docker management UI (distroless) | `9000` | `192m` |
| **nexly-dashboard** | Precision Obsidian monitoring UI (`PUID:PGID`) | `3000` | `256m` |

---

## Documentation

| Document | Contents |
| :--- | :--- |
| [`README.md`](README.md) | Project overview, quick start, Nexly Live UI, REST API & architecture |
| [`MAINTENANCE_CHEAT_SHEET.md`](MAINTENANCE_CHEAT_SHEET.md) | Git sync workflows, Docker ops, container commands with example outputs, host maintenance |
| [`CHANGELOG.md`](CHANGELOG.md) | Release history, breaking changes, and upgrade notes |
| [`Aria-Ariang Server.md`](Aria-Ariang%20Server.md) | Full Production Requirements Document (PRD) & architecture reference |
| [`dashboard/README.md`](dashboard/README.md) | Standalone `baba2580/nexly-dashboard` deployment, verification & environment variables |
| [`aria2/README.md`](aria2/README.md) | Standalone `baba2580/aria2-pro` deployment, s6 `crond`, verification & environment variables |

---

## License

Distributed under the **MIT License**. See [LICENSE](LICENSE) for details.

```text
MIT License • Copyright (c) 2015-2026 ABDURRAHMAN
```

<p align="center">
  <strong>Built by <a href="https://github.com/Akai-Abd">ABDURRAHMAN</a></strong>
</p>
