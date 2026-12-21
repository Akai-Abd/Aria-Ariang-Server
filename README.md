<div align="center">

<img src="assets/banner.png" alt="Aria-AriaNg Server - Self-Hosted Download Station with Multi-Cloud Sync" width="100%" style="border-radius: 12px; margin-bottom: 20px;" />

# Aria-AriaNg Server

### **Self-Hosted Download Station with Multi-Cloud Sync**

[![Release](https://img.shields.io/badge/Release-v1.2.0-22c55e?style=for-the-badge&logo=github&logoColor=white)](https://github.com/Akai-Abd/Aria-Ariang-Server/releases/tag/v1.2.0)
[![MIT License](https://img.shields.io/badge/License-MIT-22c55e?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE)
[![Docker Hub](https://img.shields.io/badge/Docker%20Hub-Images-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://hub.docker.com/u/baba2580)
[![Docker Compose](https://img.shields.io/badge/Docker-Compose-2496ED?style=for-the-badge&logo=docker&logoColor=white)](docker-compose.yml)
[![Aria2](https://img.shields.io/badge/Aria2-Pro-FF6600?style=for-the-badge&logo=aria2&logoColor=white)](https://aria2.github.io/)
[![Nginx](https://img.shields.io/badge/Nginx-Reverse%20Proxy-009639?style=for-the-badge&logo=nginx&logoColor=white)](aria2-nginx.conf)

<br/>

> **A production-ready, automated download server** that fetches files via HTTP/HTTPS/FTP/SFTP/BitTorrent,
> syncs completed downloads to 70+ cloud providers, and ships with the **Nexly Live (Precision Obsidian)**
> real-time dashboard — all behind TLS 1.2/1.3 Nginx secured by Cloudflare Access and Authenticated Origin Pulls (mTLS).

<br/>

[![Platform](https://img.shields.io/badge/Platform-amd64%20%7C%20arm64-0db7ed?style=flat-square&logo=docker&logoColor=white)](https://hub.docker.com/u/baba2580)
[![Dashboard](https://img.shields.io/badge/Dashboard-Node.js%20%2B%20Socket.IO-339933?style=flat-square&logo=node.js&logoColor=white)](dashboard/README.md)
[![Rclone](https://img.shields.io/badge/Cloud%20Sync-Rclone%201.73-3b82f6?style=flat-square&logo=rclone&logoColor=white)](https://rclone.org/)
[![TLS](https://img.shields.io/badge/Edge%20Security-Cloudflare%20Origin%20CA%20%2B%20mTLS-F38020?style=flat-square&logo=cloudflare&logoColor=white)](#security-architecture)

</div>

---

## Table of Contents

- [Features](#features)
- [Architecture](#architecture)
- [Stack Components](#stack-components)
- [Services & Access](#services--access)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Deploy with Docker Hub](#deploy-with-docker-hub)
- [Deploy on Oracle Cloud VPS](#deploy-on-oracle-cloud-vps)
- [Nexly Live Dashboard (`/live/`)](#nexly-live-dashboard)
- [Multi-Cloud Upload](#multi-cloud-upload)
- [Configuration Reference](#configuration-reference)
- [Automated Features](#automated-features)
- [Maintenance & Commands](#maintenance--commands)
- [Security Architecture](#security-architecture)
- [Project Structure](#project-structure)
- [License](#license)

---

<a id="features"></a>
## Features

<table>
<tr>
<td width="50%">

### Multi-Protocol Downloads
HTTP, HTTPS, FTP, SFTP, BitTorrent, and Magnet links managed through **AriaNg** backed by `baba2580/aria2-pro`.

</td>
<td width="50%">

### Resilient Multi-Cloud Sync
Automatic post-download uploads to OneDrive, Google Drive, Dropbox, MEGA, S3, and 70+ providers via **Rclone 1.73** with `flock` locking, retry backoff, and safe cleanup (local files are deleted **only** when every enabled destination succeeds).

</td>
</tr>
<tr>
<td width="50%">

### Nexly Live Dashboard (`/live/`)
**Precision Obsidian** real-time monitoring UI with dual-series SVG traffic chart (`Area`/`Bars`, `60s`/`120s`), host vitals, grouped active transfers, filterable log stream, tracker health controls, and a tabbed Cloud slide-over drawer.

</td>
<td width="50%">

### Edge Auth + Origin mTLS
Nginx runs TLS 1.2/1.3 with HTTP/2 behind **Cloudflare Origin CA**, **Cloudflare Access** edge auth, and **Authenticated Origin Pulls (mTLS)** to block direct-to-origin traffic. `/jsonrpc` bypasses Access and enforces `RPC_SECRET`.

</td>
</tr>
<tr>
<td width="50%">

### Low-RAM VPS Tuned
Docker Compose enforces per-container memory caps (~1.8 GB total ceiling), `json-file` log rotation (`10m` × `3`), healthchecks, and configurable Rclone memory/concurrency limits via `.env`.

</td>
<td width="50%">

### Automated Maintenance
Built-in `crond` (s6 service inside `aria2-pro`) refreshes BitTorrent trackers daily at 4:00 AM and uploads secret-redacted config backups daily at 3:00 AM.

</td>
</tr>
</table>

---

<a id="architecture"></a>
## Architecture

```
                     ┌────────────────────────────────────────┐
                     │          Cloudflare Edge               │
                     │  Access Auth (UI) · Bypass (/jsonrpc)  │
                     │       Origin CA TLS + AOP mTLS         │
                     └───────────────────┬────────────────────┘
                                         │ :80 (→301 HTTPS)  :443 (HTTPS/HTTP2)
┌────────────────────────────────────────▼────────────────────────────────────┐
│                          nginx-proxy (alpine)                               │
│         Security headers · gzip · client_max_body_size 10G                  │
├────────┬──────────┬───────────┬─────────────┬──────────────┬────────────────┤
│   /    │ /jsonrpc │ /download │  /portainer │    /live     │    /rclone     │
│        │          │           │ (+/locales) │ (+/socket.io)│                │
│ AriaNg │  Aria2   │FileBrowser│  Portainer  │ Nexly Live   │ Rclone Web GUI │
│ (SPA)  │   RPC    │    :80    │    :9000    │    :3000     │     :5572      │
└────────┴────┬─────┴─────┬─────┴─────────────┴──────┬───────┴────────┬───────┘
              │           │                          │                │
         ┌────▼────┐      │                          │           ┌────▼────┐
         │aria2-pro│      └──────────┐    ┌──────────┘           │ rclone  │
         │  :6800  │                 │    │                      │  1.73   │
         │ (+crond)├────────────────►│    │◄────────────────────►│  :5572  │
         └────┬────┘                 ▼    ▼                      └────┬────┘
              │               ┌──────────────────┐                    │
              └──────────────►│   ./downloads    │                    │
                              └──────────────────┘                    │
                                                          ┌───────────▼───────────┐
                                                          │    Cloud Providers    │
                                                          │ OneDrive · GDrive · S3│
                                                          │ Dropbox · MEGA · +70  │
                                                          └───────────────────────┘
```

All 6 services run on the isolated `aria2-net` Docker bridge network. Only ports `80` and `443` are published by default (inbound BitTorrent/DHT port `6888` TCP/UDP is commented out in `docker-compose.yml`).

---

<a id="stack-components"></a>
## Stack Components

| Service | Container Image | Memory Limit | Primary Purpose |
| :--- | :--- | :---: | :--- |
| **aria2-pro** | [`baba2580/aria2-pro:latest`](https://hub.docker.com/r/baba2580/aria2-pro) | `512m` | High-speed download engine + `crond` (trackers & backups) |
| **nginx-proxy** | `nginx:alpine` | `128m` | Reverse proxy, TLS termination, mTLS, AriaNg static hosting |
| **rclone** | `rclone/rclone:1.73` | `640m` | Multi-cloud sync engine & classic RC Web GUI |
| **filebrowser** | `filebrowser/filebrowser` | `128m` | Web file manager & downloader (`PUID:PGID`, baseurl `/download`) |
| **portainer** | `portainer/portainer-ce:lts` | `192m` | Container & log management UI (distroless) |
| **dashboard** | [`baba2580/nexly-dashboard:latest`](https://hub.docker.com/r/baba2580/nexly-dashboard) | `256m` | Nexly Live WebSocket dashboard & cloud manager (`PUID:PGID`) |

> [!NOTE]
> **Why `rclone/rclone:1.73` is pinned:** Rclone 1.74+ removed `--rc-web-gui`, and its newer `rclone gui` uses root `/assets/` paths that do not support subpath hosting under `/rclone/`.

> [!NOTE]
> **Why Certbot is omitted:** Production uses a **Cloudflare Origin CA** certificate (valid through 2040) with Authenticated Origin Pulls. If you stop proxying through Cloudflare, add a `certbot` service with a reload hook for `nginx-proxy` and disable `ssl_verify_client on`.

---

<a id="services--access"></a>
## Services & Access

All HTTP requests on port `80` redirect permanently (`301`) to HTTPS on port `443`.

| Service | Route | Auth Layer | Description |
| :--- | :--- | :--- | :--- |
| **AriaNg Web UI** | `/` | Cloudflare Access | Download station frontend (static assets cached 30d) |
| **Aria2 RPC** | `/jsonrpc` | Access Bypass + `RPC_SECRET` | HTTP/WebSocket JSON-RPC endpoint for remote clients |
| **Nexly Live Dashboard** | `/live/` | Cloudflare Access | Real-time metrics, logs, tracker health & cloud manager |
| **Socket.IO** | `/socket.io/` | Cloudflare Access | Live event stream for Nexly Live |
| **FileBrowser** | `/download/` | Cloudflare Access + FileBrowser | Browse, upload (up to `10G`), and download files |
| **Portainer CE** | `/portainer/` | Cloudflare Access + Portainer | Docker stack management (`/locales/` proxied for i18next) |
| **Rclone Web GUI** | `/rclone/` | Cloudflare Access + Rclone RC | Classic Web GUI for managing cloud remotes |

---

<a id="prerequisites"></a>
## Prerequisites

| Requirement | Minimum | Recommended |
| :--- | :--- | :--- |
| **OS** | Ubuntu 20.04 / Debian 11 | Ubuntu 22.04+ / Oracle Linux 8+ |
| **RAM** | 1 GB | 2 GB+ |
| **Storage** | 20 GB free | 50 GB+ SSD/NVMe |
| **Docker & Compose** | Engine 20.10+, Compose v2+ | Latest stable |
| **Domain & DNS** | Domain with `A` record | Proxied through Cloudflare (Origin CA + Access + AOP) |
| **Firewall Ports** | TCP `80`, `443` | Optional TCP/UDP `6888` for inbound BitTorrent/DHT |

---

<a id="quick-start"></a>
## Quick Start

> [!TIP]
> First time deploying? See the full step-by-step **[Deployment Guide](DEPLOYMENT.md)** (and note the Cloudflare Origin CA + mTLS notes below).

### Option 1: Automated Fresh VPS Deploy

```bash
curl -fsSL https://raw.githubusercontent.com/Akai-Abd/Aria-Ariang-Server/main/deploy.sh | bash
```

### Option 2: Manual Setup with `setup.sh`

```bash
# 1. Clone the repository
git clone https://github.com/Akai-Abd/Aria-Ariang-Server.git
cd Aria-Ariang-Server

# 2. Initialize directories, .env (with random secrets), aria2.conf, FileBrowser DB, and permissions
chmod +x setup.sh check.sh deploy.sh
./setup.sh

# 3. Configure certificates & Nginx server_name (see below), then launch
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans

# 4. Verify deployment health
bash check.sh
```

Passing `-f docker-compose.yml` ensures pre-built Docker Hub images are pulled even if a local `docker-compose.override.yml` exists.

---

<a id="deploy-with-docker-hub"></a>
## Deploy with Docker Hub

Multi-arch (`linux/amd64`, `linux/arm64`) images are built and published automatically on `v*` tag pushes via [`.github/workflows/docker-publish.yml`](.github/workflows/docker-publish.yml):

| Image | Architectures | Docker Hub |
| :--- | :---: | :--- |
| `baba2580/aria2-pro` | `amd64` / `arm64` | [hub.docker.com/r/baba2580/aria2-pro](https://hub.docker.com/r/baba2580/aria2-pro) |
| `baba2580/nexly-dashboard` | `amd64` / `arm64` | [hub.docker.com/r/baba2580/nexly-dashboard](https://hub.docker.com/r/baba2580/nexly-dashboard) |

### Step 1 — Configure `.env`

Running `./setup.sh` copies `.env.example` → `.env` and automatically generates random secrets (`openssl rand -hex 16`) for `RPC_SECRET`, `RCLONE_PASS`, and `FB_PASS`. You can also copy it manually:

```bash
cp .env.example .env
nano .env
```

```env
RPC_SECRET=your_secure_rpc_secret
RCLONE_USER=admin
RCLONE_PASS=your_secure_password
FB_USER=admin
FB_PASS=your_secure_password
TZ=Asia/Kolkata
PUID=1001
PGID=1001
DOMAIN=your.domain.com

# Optional: Rclone memory/concurrency tuning (defaults are safe for 1-2 GB RAM VPS)
# RCLONE_DRIVE_CHUNK_SIZE=32M
# RCLONE_TRANSFERS=2
# RCLONE_BUFFER_SIZE=16M
# RCLONE_CHECKERS=4

# Optional: Explicit backup destination (defaults to first enabled remote + :Aria2Backups)
# BACKUP_DEST=gdrive:Aria2Backups
```

> [!WARNING]
> `setup.sh` refuses to continue if `RPC_SECRET`, `RCLONE_PASS`, or `FB_PASS` are empty or left as `changeme`. FileBrowser is initialized with `--minimumPasswordLength 10`.

### Step 2 — Set Up TLS Certificates & Origin Auth

Update `server_name` in `aria2-nginx.conf` to match your domain, then place your TLS files under `certs/`:

- **Recommended (Cloudflare proxied — matches default `aria2-nginx.conf`):**
  1. Generate a **Cloudflare Origin CA** certificate and save to `certs/aria2.pem` and `certs/aria2.key` (`chmod 600 certs/aria2.key`).
  2. Download Cloudflare's **Authenticated Origin Pulls** CA certificate to `certs/authenticated_origin_pull_ca.pem` and enable **Authenticated Origin Pulls** in Cloudflare SSL/TLS → Origin Server.
  3. Create a **Cloudflare Access** application protecting your domain, plus a Bypass policy for `/jsonrpc` (which enforces Aria2's `RPC_SECRET`).
- **Without Cloudflare (direct access):**
  1. Use Let's Encrypt / self-signed certificates in `certs/aria2.pem` and `certs/aria2.key` (or mount Certbot certs).
  2. Remove/comment `ssl_client_certificate` and `ssl_verify_client on;` in `aria2-nginx.conf`.
  3. Re-enable `auth_basic` / `auth_basic_user_file /etc/nginx/.htpasswd;` (generated by `setup.sh` and mounted read-only at `/etc/nginx/.htpasswd`).

### Step 3 — Start & Verify

```bash
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
docker compose ps
bash check.sh
```

`nginx-proxy` waits until `filebrowser` and `dashboard` pass their healthchecks before starting.

### Updating

```bash
cd Aria-Ariang-Server
git pull
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
```

Downloads, `rclone/rclone.conf`, `aria2/aria2.conf`, `cloud-destinations.json`, and `filebrowser.db` live on local bind mounts and are preserved across updates.

To pin a specific release instead of `latest`, replace `:latest` on `baba2580/aria2-pro` and `baba2580/nexly-dashboard` in `docker-compose.yml` with a version tag (e.g. `:1.2.0`).

---

<a id="deploy-on-oracle-cloud-vps"></a>
## Deploy on Oracle Cloud VPS

Oracle Cloud's Always Free tier (`VM.Standard.A1.Flex`, up to 4 OCPUs / 24 GB RAM / 200 GB storage on ARM64) works out of the box with our `linux/arm64` images.

1. **Provision VM:** Ubuntu 22.04+ or Oracle Linux 8+, `VM.Standard.A1.Flex`, boot volume 50 GB+.
2. **Open ports in VCN Security List:** Ingress TCP `80` and `443` from `0.0.0.0/0` (or Cloudflare IP ranges). Add TCP/UDP `6888` only if enabling inbound BitTorrent peers.
3. **Open OS firewall:**
   ```bash
   sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80 -j ACCEPT
   sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
   sudo netfilter-persistent save
   sudo netfilter-persistent reload
   ```
4. **Deploy:** run Option 1 or Option 2 from [Quick Start](#quick-start).

---

<a id="nexly-live-dashboard"></a>
## Nexly Live Dashboard

Rebuilt in `v1.2.0` with the **Precision Obsidian** UI (single self-contained `dashboard/public/index.html`, zero frontend build step):

- **Header bar:** service status links (`Aria2`, `Rclone`, `FileBrowser`, `Portainer`), `Cloud` drawer trigger, `Theme` switcher (4 Obsidian accent presets persisted in `localStorage` under `nexly-theme`), and live connection badge (`Live · 2s` / `Reconnecting…` / `Offline`).
- **Vitals strip:** Network throughput (Down/Up MB/s), Host (OS + hostname), CPU load %, Memory usage, and Disk free/total.
- **Real-Time Traffic chart:** Dual-series SVG chart with `Area`/`Bars` toggle, `60s`/`120s` history window, Peak/Avg readout, auto-scaled Y-axis, and hover tooltip.
- **Active Operations & Tracker Health:** Grouped Aria2 downloads and Rclone uploads (with indeterminate progress support), plus Loaded/Stable tracker counts, **Enhance All** (`POST ./api/enhance-all`), and **Cleanup Dead** (`GET ./api/tracker-cleanup`).
- **Upload Log Stream:** Real-time Socket.IO tail with `All`/`Info`/`Warn`/`Error` filter chips, Pause auto-scroll, Copy visible logs, and inline-confirmed Clear (`DELETE ./api/logs`).
- **Cloud Slide-Over Drawer:** Tabbed interface for **Destinations** (toggle ON/OFF, Test, inline Delete), **Add**, and **rclone.conf** live editor.
- **Non-blocking UX:** Toast notifications and inline confirmations instead of `alert()`/`confirm()`, responsive mobile layout, and `prefers-reduced-motion` support.

For standalone usage, see [`dashboard/README.md`](dashboard/README.md).

---

<a id="multi-cloud-upload"></a>
## Multi-Cloud Upload

Completed downloads are uploaded automatically to every enabled destination in `cloud-destinations.json`.

### Manage via Nexly Live Dashboard

1. Open `https://your.domain.com/live/`.
2. Click **`Cloud`** in the header bar to open the slide-over drawer.
3. Add or paste remotes in the **`rclone.conf`** tab (or via `docker exec -it rclone rclone config`).
4. Switch to **`Add`**, enter a name, select a remote, optionally set a subfolder path, and save.
5. Under **`Destinations`**, toggle targets `ON`/`OFF`, click **`Test`** to verify access, or delete with inline confirmation.

### Manage via Config File

Copy [`cloud-destinations.example.json`](cloud-destinations.example.json) or edit `cloud-destinations.json` directly:

```json
{
  "destinations": [
    {
      "id": "onedrive-main",
      "name": "OneDrive (Main)",
      "remote": "onedrive",
      "path": "Aria2Downloads",
      "enabled": true,
      "icon": "💎"
    },
    {
      "id": "gdrive-backup",
      "name": "Google Drive (Backup)",
      "remote": "gdrive",
      "path": "Downloads",
      "enabled": true,
      "icon": "📁"
    }
  ]
}
```

### Configuring OAuth Remotes Locally

For providers requiring browser OAuth (Google Drive, OneDrive, Dropbox), run `rclone config` on your local machine, then copy the generated block from `~/.config/rclone/rclone.conf` (Linux/macOS) or `%APPDATA%\rclone\rclone.conf` (Windows) into the **`rclone.conf`** tab of the Nexly Live Cloud drawer.

- **Google Drive:** `n` → `gdrive` → `drive` → scope `1` → auto config `y`
- **OneDrive:** `n` → `onedrive` → `onedrive` → region `1` → auto config `y` → drive type `1`
- **MEGA:** `n` → `mega` → `mega` → email + password
- **Dropbox:** `n` → `dropbox` → `dropbox` → auto config `y`

---

<a id="configuration-reference"></a>
## Configuration Reference

| File Path | Tracked in Git | Secrets | Description |
| :--- | :---: | :---: | :--- |
| `.env` | No | Yes | Credentials, `PUID`/`PGID`, `TZ`, `DOMAIN`, Rclone & backup tuning |
| `.env.example` | Yes | No | Environment variable template |
| `docker-compose.yml` | Yes | No | 6-service orchestration, memory limits, logging & healthchecks |
| `aria2-nginx.conf` | Yes | No | Reverse proxy, TLS 1.2/1.3, mTLS, security headers & subpath routing |
| `aria2/aria2.conf` | No | Yes | Live Aria2 config (seeded from `aria2/aria2.conf.example` by `setup.sh`) |
| `aria2/script.conf` | Yes | No | Cleanup/filtering rules used by Aria2 hook scripts |
| `cloud-destinations.json` | No | No | Runtime multi-cloud target list (template: `cloud-destinations.example.json`) |
| `rclone/rclone.conf` | No | Yes | Rclone remote definitions & OAuth tokens |
| `certs/` | No | Yes | `aria2.pem`, `aria2.key`, `authenticated_origin_pull_ca.pem` |
| `.htpasswd` | No | Yes | Optional HTTP Basic Auth file (mounted read-only for non-Cloudflare setups) |
| `filebrowser.db` | No | Yes | FileBrowser SQLite database (auto-initialized by `setup.sh`) |
| `settings.json` | Yes | No | FileBrowser static settings |

---

<a id="automated-features"></a>
## Automated Features

| Task | Trigger / Schedule | Behavior |
| :--- | :--- | :--- |
| **Multi-Cloud Upload** | On download finish (`script/upload.sh`) | Acquires `flock`, waits `15s` for stability, uploads to all enabled destinations with backoff retries (`3` full attempts), rotates `upload.log` at 1 MB (`copytruncate`). Removes local files **only** if all destinations succeed. |
| **Config Cloud Backup** | Daily at 3:00 AM (`script/backup.sh`) | Copies sanitized `aria2.conf` (`rpc-secret=[REDACTED]`, strips `bt-tracker=`), `script.conf`, `cloud-destinations.json`, and scripts to `BACKUP_DEST` (or first enabled remote + `:Aria2Backups`) via Rclone RC API. |
| **BT Tracker Refresh** | Daily at 4:00 AM (`script/tracker.sh`) | Fetches tracker lists (supports `CUSTOM_TRACKER_URL`, falls back across 3 mirrors), filters IPv6 if disabled, updates `aria2.conf` and pushes live via hardened `jq` JSON-RPC. |
| **Healthchecks** | Every 30s (`nginx-proxy`: 60s) | Built-in Docker healthchecks for `aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, and `dashboard`. |
| **Log Rotation** | Continuous | Docker `json-file` capped at `10m` × `3` files per service. |

---

<a id="maintenance--commands"></a>
## Maintenance & Commands

> See **[Maintenance & Git Sync Cheat Sheet](MAINTENANCE_CHEAT_SHEET.md)** for full day-to-day workflows.

<details>
<summary><b>Docker Stack Operations</b></summary>

```bash
# Start / update stack using Docker Hub images
docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans

# Stop stack
docker compose down

# Restart a specific service
docker compose restart aria2-pro

# Check container health & status
docker compose ps

# Follow logs
docker compose logs -f aria2-pro nexly-dashboard
```
</details>

<details>
<summary><b>Rclone & Cloud Diagnostics</b></summary>

```bash
# List configured remotes
docker exec rclone rclone listremotes

# Check storage quota
docker exec rclone rclone about gdrive:
docker exec rclone rclone about onedrive:

# Test manual transfer
docker exec -it rclone rclone copy /downloads/test.txt gdrive:/Uploads -P

# Interactive remote configuration
docker exec -it rclone rclone config
```
</details>

<details>
<summary><b>Health Check & Cron Logs</b></summary>

```bash
# Run system health dashboard (trackers, disk, containers, transfer queue, cloud capacity, upload log tail)
bash check.sh

# Inspect tracker update & backup logs
tail -n 30 aria2/tracker.log aria2/backup.log aria2/upload.log
```
</details>

---

<a id="security-architecture"></a>
## Security Architecture

- **Cloudflare Access + Authenticated Origin Pulls (mTLS):** `nginx-proxy` enforces `ssl_verify_client on` using `certs/authenticated_origin_pull_ca.pem`, rejecting direct-to-origin requests that bypass Cloudflare.
- **TLS 1.2/1.3 & HTTP/2:** Port `80` redirects to HTTPS; responses include `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`, and `Referrer-Policy: strict-origin-when-cross-origin`.
- **Token-Gated RPC:** `/jsonrpc` requires Aria2's `RPC_SECRET`; `dashboard/server.js` fails fast on missing secrets.
- **Least-Privilege Runtime & Files:** `filebrowser` and `nexly-dashboard` run as `${PUID}:${PGID}`. `setup.sh` sets `750` on data/config dirs and `600` on `.env`, `rclone/rclone.conf`, `aria2/aria2.conf`, `certs/aria2.key`, `filebrowser.db`, and `aria2/upload.log`.
- **Isolated Bridge Network:** Only ports `80` and `443` are published; Aria2 (`6800`), Rclone (`5572`), FileBrowser (`80`), Portainer (`9000`), and Dashboard (`3000`) communicate strictly inside `aria2-net`.
- **Zero Secrets in Git:** `.env`, `.htpasswd`, `certs/`, `rclone/rclone.conf`, `aria2/aria2.conf`, `cloud-destinations.json`, and `filebrowser.db` are git-ignored; `script/backup.sh` redacts `rpc-secret` before uploading.

---

<a id="project-structure"></a>
## Project Structure

```
Aria-Ariang-Server/
├── .github/workflows/
│   └── docker-publish.yml          # Multi-arch Docker Hub CI (on v* tags)
├── aria2/
│   ├── aria2.conf.example          # Tracked Aria2 config template
│   ├── script.conf                 # Post-download cleanup & filter rules
│   └── README.md                   # Docker Hub overview for baba2580/aria2-pro
├── ariang/                         # AriaNg static SPA frontend
├── assets/
│   └── banner.png                  # Repository banner
├── certs/                          # Git-ignored TLS & AOP mTLS certificates
├── dashboard/                      # Nexly Live Dashboard (Node.js + Socket.IO)
│   ├── Dockerfile                  # Dashboard container image
│   ├── .dockerignore
│   ├── package.json
│   ├── server.js                   # Express + Socket.IO backend
│   ├── README.md                   # Docker Hub overview for baba2580/nexly-dashboard
│   └── public/
│       └── index.html              # Single-file Precision Obsidian UI
├── docs/                           # Design specs & implementation plans
├── downloads/                      # Git-ignored download volume
├── rclone/                         # Git-ignored Rclone config directory
├── script/                         # Mounted to /config/script in aria2-pro
│   ├── upload.sh                   # Locked multi-cloud uploader + safe cleanup
│   ├── backup.sh                   # Daily sanitized cloud config backup
│   ├── tracker.sh                  # Daily BT tracker updater (hardened jq RPC)
│   ├── clean.sh                    # Post-upload cleanup helper
│   ├── delete.sh                   # Task removal / error cleanup helper
│   └── core                        # Shared shell helpers
├── .env.example                    # Environment configuration template
├── aria2-nginx.conf                # Nginx reverse proxy & mTLS config
├── check.sh                        # CLI system health dashboard
├── cloud-destinations.example.json # Multi-cloud target list template
├── deploy.sh                       # Automated fresh VPS deploy script
├── docker-compose.yml              # 6-service Docker Compose stack
├── Dockerfile.aria2                # Aria2 Pro + s6 crond image definition
├── settings.json                   # FileBrowser configuration
├── setup.sh                        # Pre-flight init, secret gen & permission hardening
├── DEPLOYMENT.md                   # Detailed step-by-step deployment guide
├── MAINTENANCE_CHEAT_SHEET.md      # Daily ops & Git sync cheat sheet
├── LICENSE                         # MIT License
└── README.md                       # This file
```

---

<a id="license"></a>
## License

Distributed under the **MIT License**. See [LICENSE](LICENSE) for details.

```
MIT License • Copyright (c) 2015-2026 ABDURRAHMAN
```

---

<div align="center">

**Built by [ABDURRAHMAN](https://github.com/Akai-Abd)**

</div>
