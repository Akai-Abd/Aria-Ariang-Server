<div align="center">

<p align="center">
  <img src="assets/banner.png" alt="Aria-AriaNg Server - Precision Obsidian Telemetry Banner" width="49%" />
  <img src="assets/banner-cube.png" alt="Aria-AriaNg Server - Isometric Server Stack & Multi-Cloud Sync" width="49%" />
</p>

# Aria-AriaNg Server

### **Self-Hosted Download Station with Multi-Cloud Sync**

[![Release](https://img.shields.io/badge/Release-v1.4.1-22c55e?style=for-the-badge&logo=github&logoColor=white)](https://github.com/Akai-Abd/Aria-Ariang-Server/releases/tag/v1.4.1)
[![MIT License](https://img.shields.io/badge/License-MIT-22c55e?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE)
[![Docker Hub](https://img.shields.io/badge/Docker%20Hub-Images-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://hub.docker.com/u/baba2580)
[![Docker Compose](https://img.shields.io/badge/Docker-Compose-2496ED?style=for-the-badge&logo=docker&logoColor=white)](docker-compose.yml)
[![Aria2](https://img.shields.io/badge/Aria2-Pro-FF6600?style=for-the-badge&logo=aria2&logoColor=white)](https://aria2.github.io/)
[![Nginx](https://img.shields.io/badge/Nginx-Reverse%20Proxy-009639?style=for-the-badge&logo=nginx&logoColor=white)](aria2-nginx.conf)

<br/>

> **A production-ready, automated download server** that fetches files via HTTP/HTTPS/FTP/SFTP/BitTorrent,
> syncs completed downloads to 70+ cloud providers, and ships with the **Nexly Live (Unified Control-Plane Shell · Precision Obsidian)**
> real-time dashboard — all behind TLS 1.2/1.3 Nginx secured by Cloudflare Access and Authenticated Origin Pulls (mTLS).

<br/>

[![Platform](https://img.shields.io/badge/Platform-amd64%20%7C%20arm64-0db7ed?style=flat-square&logo=docker&logoColor=white)](https://hub.docker.com/u/baba2580)
[![Dashboard](https://img.shields.io/badge/Dashboard-Node.js%20%2B%20Socket.IO-339933?style=flat-square&logo=node.js&logoColor=white)](dashboard/README.md)
[![Rclone](https://img.shields.io/badge/Cloud%20Sync-Rclone%201.76.1-3b82f6?style=flat-square&logo=rclone&logoColor=white)](https://rclone.org/)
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
- [Uninstall Completely](#uninstall-completely)
- [Troubleshooting](#troubleshooting)
- [Local Development](#local-development)
- [Security Architecture](#security-architecture)
- [Project Structure](#project-structure)
- [Documentation](#documentation)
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
Automatic post-download uploads to OneDrive, Google Drive, Dropbox, MEGA, S3, and 70+ providers via **Rclone 1.76.1** with `flock` locking, retry backoff, configurable `curl` timeouts, post-upload `.torrent` metadata cleanup, and safe cleanup (local files are deleted **only** when every enabled destination succeeds).

</td>
</tr>
<tr>
<td width="50%">

### Nexly Live Dashboard (`/live/`)
**Unified Control-Plane Shell** (Precision Obsidian aesthetic) with a single 5-tab **Control Center** drawer (`Tasks`, `Queue`, `History`, `Cloud`, `rclone.conf`), dual-series SVG traffic chart (`↓`/`↑` Peak, `KB/s`/`MB/s` auto-scale, legend toggles, `Area`/`Bars`, `60s`/`120s`), host vitals with real service status summary, inline Aria2 task controls, searchable log stream (`All`/`Info`/`Sync`/`Warn`/`Error`), and a consolidated **Trackers & Maintenance** footer.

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
Built-in `crond` (s6 service inside `aria2-pro`) refreshes BitTorrent trackers daily at 4:00 AM and uploads secret-redacted config backups daily at 3:00 AM (with 1 MB log capping and `BACKUP_KEEP_DAYS` snapshot pruning). Companion CLI restore via `script/restore.sh`.

</td>
</tr>
</table>

---

<a id="architecture"></a>
## Architecture

```
                     ┌──────────────────────────────────────────────┐
                     │              Cloudflare Edge                 │
                     │ Access Auth (UI) · Bypass (/jsonrpc)         │
                     │ Wildcard Origin CA TLS (*.domain) + AOP mTLS │
                     └───────────────────────┬──────────────────────┘
                                             │ :80 (→301 HTTPS)  :443 (HTTPS/HTTP2)
┌────────────────────────────────────────────▼─────────────────────────────────────────┐
│                              nginx-proxy (alpine)                                    │
│             Security headers · gzip · client_max_body_size 10G                       │
├────────┬──────────┬──────────────┬─────────────┬──────────────┬──────────────────────┤
│   /    │ /jsonrpc │  /download   │  /portainer │    /live     │   rclone.<domain>    │
│        │          │              │ (+/locales) │ (+/socket.io)│  / → :5580 (GUI)     │
│ AriaNg │  Aria2   │ FileBrowser  │  Portainer  │ Nexly Live   │  /rclone-api → :5572 │
│ (SPA)  │   RPC    │ Quantum :80  │    :9000    │    :3000     │  (/rclone/ → 301)    │
└────────┴────┬─────┴──────┬───────┴─────────────┴──────┬───────┴──────────┬───────────┘
              │            │                            │                  │
         ┌────▼────┐       │                            │             ┌────▼────┐
         │aria2-pro│       └────────────┐   ┌───────────┘             │ rclone  │
         │  :6800  │                    │   │                         │  1.76.1 │
         │ (+crond)├───────────────────►│   │◄───────────────────────►│:5580/72 │
         └────┬────┘                    ▼   ▼                         └────┬────┘
              │                  ┌──────────────────┐                      │
              └─────────────────►│   ./downloads    │                      │
                                 └──────────────────┘                      │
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
| **rclone** | `rclone/rclone:1.76.1` | `640m` | Multi-cloud sync engine & embedded `rclone gui` v1.2.3 (`PUID:PGID`, `HOME=/tmp`) |
| **filebrowser** | `ghcr.io/gtsteffaniak/filebrowser:2.1.1-stable-slim` | `128m` | FileBrowser Quantum web file manager & downloader (`PUID:PGID`, baseurl `/download`) |
| **portainer** | `portainer/portainer-ce:lts` | `192m` | Container & log management UI (distroless) |
| **dashboard** | [`baba2580/nexly-dashboard:latest`](https://hub.docker.com/r/baba2580/nexly-dashboard) | `256m` | Nexly Live WebSocket dashboard, Ops Suite & cloud manager (`PUID:PGID`) |

> [!NOTE]
> **Note on `rclone/rclone:1.76.1`:** `--rc-web-gui` was superseded by `rclone gui` (GUI on `:5580`, RC API on `:5572`). Because `rclone gui` uses `createBrowserRouter` at `/`, Nginx hosts it on its own subdomain (`https://rclone.<domain>/`) with `/rclone-api/` proxied to `:5572`, and redirects `/rclone/` there. Enter `https://rclone.<domain>/rclone-api` as the RC URL when signing in.

> [!NOTE]
> **Why Certbot is omitted:** Production uses a **Cloudflare Origin CA** certificate (valid through 2040) with Authenticated Origin Pulls. If you stop proxying through Cloudflare, add a `certbot` service with a reload hook for `nginx-proxy` and disable `ssl_verify_client on`.

---

<a id="services--access"></a>
## Services & Access

All HTTP requests on port `80` redirect permanently (`301`) to HTTPS on port `443` in VPS mode (`--cloudflare` / `--direct`); local mode (`--local`) serves plain `http://localhost` with zero TLS/mTLS redirects.

| Service | Route | Auth Layer | Description |
| :--- | :--- | :--- | :--- |
| **AriaNg Web UI** | `/` | Cloudflare Access | Download station frontend (static assets cached 30d) |
| **Aria2 RPC** | `/jsonrpc` | Access Bypass + `RPC_SECRET` | HTTP/WebSocket JSON-RPC endpoint for remote clients |
| **Nexly Live Dashboard** | `/live/` | Cloudflare Access *(or optional Basic Auth)* | Real-time metrics, logs, inline task controls & unified Control Center |
| **Socket.IO** | `/socket.io/` | Cloudflare Access | Live event stream for Nexly Live |
| **FileBrowser Quantum** | `/download/` | Cloudflare Access + FileBrowser | Browse, upload (up to `10G`), and download files |
| **Portainer CE** | `/portainer/` | Cloudflare Access + Portainer (`setup_token` on first visit) | Docker stack management (`/locales/` proxied for i18next) |
| **Rclone Web GUI** | `https://rclone.<domain>/` | Cloudflare Access + Rclone RC | `rclone gui` SPA on `:5580` (`/rclone-api/` → `:5572`; `/rclone/` redirects here with `?url=` pre-filled) |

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
| **Host Utilities** | `openssl`, `curl`, `git` | `jq` (for `check.sh` stats/capacity), `apache2-utils` (`htpasswd`, optional) |

---

<a id="quick-start"></a>
## Quick Start

> [!TIP]
> First time deploying? See the full step-by-step **[Deployment Guide](DEPLOYMENT.md)** (and note the Cloudflare Origin CA + mTLS notes below).

### Option 1: One-Time Local Setup (`http://localhost` — No Domain / No SSL Needed)

```bash
# 1. Clone the repository
git clone https://github.com/Akai-Abd/Aria-Ariang-Server.git
cd Aria-Ariang-Server

# 2. Run one-time setup (generates .env secrets, PUID/PGID, aria2.conf, FileBrowser config & local HTTP Nginx)
chmod +x setup.sh check.sh deploy.sh
./setup.sh --local
# Example output:
#   [1/6] Ensuring directory structure...
#   [2/6] Fixing Docker bind-mount targets...
#   [3/6] Configuring Environment & Credentials...
#   [4/6] Initializing FileBrowser Quantum config...
#   [5/6] Setting least-privilege directory and file permissions...
#   [6/6] Pre-flight initialization complete!

# 3. Start all 6 containers
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans

# 4. Verify containers and localhost routes
bash check.sh
# Example Section 6 output:
#   AriaNg       http://localhost/           (HTTP 200)
#   Nexly Live   http://localhost/live/      (HTTP 200)
#   FileBrowser  http://localhost/download/  (HTTP 200)
#   Portainer    http://localhost/portainer/ (HTTP 200)
#   Rclone GUI   http://rclone.localhost/    (HTTP 302)
```

Open in your browser (no certificate warning, no Cloudflare needed):

| App | Local URL | Login |
| :--- | :--- | :--- |
| **AriaNg** (Downloader) | `http://localhost/` | Paste `RPC_SECRET` in Settings → RPC (`HTTP`, port `80`, path `jsonrpc`) |
| **Nexly Live Dashboard** | `http://localhost/live/` | No login locally (optional `DASHBOARD_USER`/`DASHBOARD_PASS`) |
| **FileBrowser Quantum** | `http://localhost/download/` | `FB_USER` / `FB_PASS` from `.env` |
| **Portainer** (Docker UI) | `http://localhost/portainer/` | Create admin account + one-time [`setup_token`](DEPLOYMENT.md#portainer-setup-token) on first visit |
| **Rclone Web GUI** | `http://rclone.localhost/` (`/rclone/` redirects here) | `RCLONE_USER` / `RCLONE_PASS` from `.env` |

> [!WARNING]
> **Do NOT run `cp .env.example .env` after `./setup.sh`.** Doing so overwrites the auto-generated random secrets and `PUID`/`PGID` (causing mismatch with `aria2/aria2.conf` and `filebrowser-data/config.yaml`). View your generated credentials anytime with:
> ```bash
> grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN|NGINX_CONF)=' .env
> ```

### Option 2: Automated Fresh VPS Deploy

```bash
# Replace example.com with your domain
curl -fsSL https://raw.githubusercontent.com/Akai-Abd/Aria-Ariang-Server/main/deploy.sh | DOMAIN=example.com bash
```

> [!IMPORTANT]
> Running `./setup.sh` interactively prompts for mode (`1` Local HTTP `[default]`, `2` VPS Cloudflare, `3` VPS Direct). You can also run non-interactively with `./setup.sh --local`, `./setup.sh --cloudflare --domain yourdomain.com`, or `./setup.sh --direct --domain yourdomain.com`. `setup.sh` writes `NGINX_CONF` to `.env` (using `aria2-nginx.local.conf` or git-ignored `aria2-nginx.active.conf`) and leaves the tracked `aria2-nginx.conf` untouched so future `git pull` updates never conflict. Passing `-f docker-compose.yml` ensures pre-built Docker Hub images are pulled even if a local `docker-compose.override.yml` exists.

---

<a id="deploy-with-docker-hub"></a>
## Deploy with Docker Hub

Multi-arch (`linux/amd64`, `linux/arm64`) images are built and published automatically on `v*` tag pushes via [`.github/workflows/docker-publish.yml`](.github/workflows/docker-publish.yml). The workflow gates builds on dashboard unit tests (`npm --prefix dashboard test`) and shell syntax/smoke tests (`bash -n` + `bash test/scripts.test.sh`), and automatically publishes a GitHub Release from [`CHANGELOG.md`](CHANGELOG.md) on `v*` tags:

| Image | Architectures | Docker Hub |
| :--- | :---: | :--- |
| `baba2580/aria2-pro` | `amd64` / `arm64` | [hub.docker.com/r/baba2580/aria2-pro](https://hub.docker.com/r/baba2580/aria2-pro) |
| `baba2580/nexly-dashboard` | `amd64` / `arm64` | [hub.docker.com/r/baba2580/nexly-dashboard](https://hub.docker.com/r/baba2580/nexly-dashboard) |

### Step 1 — Configure `.env`

Running `./setup.sh` copies `.env.example` → `.env` and automatically generates random secrets (`openssl rand -hex 16`) for `RPC_SECRET`, `RCLONE_PASS`, and `FB_PASS`. Only edit `.env` to change optional settings (do **not** run `cp .env.example .env` after `./setup.sh`):

```bash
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
DOMAIN=localhost
NGINX_CONF=./aria2-nginx.local.conf

# Optional: Rclone memory/concurrency tuning (defaults are safe for 1-2 GB RAM VPS)
# RCLONE_DRIVE_CHUNK_SIZE=32M
# RCLONE_TRANSFERS=2
# RCLONE_BUFFER_SIZE=16M
# RCLONE_CHECKERS=4
# RCLONE_DRIVE_UPLOAD_CUTOFF=1000T  # Supported in docker-compose.yml (default: 1000T)

# Optional: App-level HTTP Basic Auth for Nexly Live Dashboard (when not behind Cloudflare Access)
# DASHBOARD_USER=admin
# DASHBOARD_PASS=your_secure_password

# Optional: Explicit backup destination & retention (defaults to first enabled remote + :Aria2Backups, keep 14 days)
# BACKUP_DEST=gdrive:Aria2Backups
# BACKUP_KEEP_DAYS=14

# Optional: Disk space guard for Nexly Live Dashboard (auto-pause Aria2 below threshold)
# DISK_GUARD_MIN_FREE_GB=2
# DISK_GUARD_AUTO_RESUME=true
```

> [!WARNING]
> `setup.sh` refuses to continue if `RPC_SECRET`, `RCLONE_PASS`, or `FB_PASS` are empty or left as `changeme`. FileBrowser Quantum is seeded with `minLength: 10`, `signup: false`, and your admin credentials in `filebrowser-data/config.yaml`.

### Step 2 — Set Up TLS Certificates & Origin Auth (VPS Only)

Skip this step for `--local` mode. For VPS deployments, `setup.sh` automatically renders a git-ignored `aria2-nginx.active.conf` for your domain and sets `NGINX_CONF=./aria2-nginx.active.conf` in `.env`:

- **Recommended (Cloudflare proxied):**
  1. Run `./setup.sh --cloudflare --domain yourdomain.com` (automatically fetches `certs/authenticated_origin_pull_ca.pem` and configures `yourdomain.com` + `rclone.yourdomain.com`).
  2. Generate a **wildcard Cloudflare Origin CA** certificate (`yourdomain.com` and `*.yourdomain.com`) and save to `certs/aria2.pem` and `certs/aria2.key` (`chmod 600 certs/aria2.key`).
  3. Enable **Authenticated Origin Pulls** in Cloudflare SSL/TLS → Origin Server.
  4. Create a **Cloudflare Access** application protecting both `yourdomain.com` and `rclone.yourdomain.com`, plus a Bypass policy for `/jsonrpc` (which enforces Aria2's `RPC_SECRET`).
- **Without Cloudflare (direct access):**
  1. Run `./setup.sh --direct --domain yourdomain.com` (disables Cloudflare mTLS and generates a SAN self-signed cert in `certs/`).
  2. Replace `certs/aria2.pem` and `certs/aria2.key` with Let's Encrypt certificates (or mount Certbot certs).
  3. Re-enable `auth_basic` / `auth_basic_user_file /etc/nginx/.htpasswd;` in `aria2-nginx.active.conf`, uncomment the `./.htpasswd:/etc/nginx/.htpasswd:ro` mount in `docker-compose.yml`, and re-run `./setup.sh` to generate `.htpasswd` (or set `DASHBOARD_USER`/`DASHBOARD_PASS` in `.env` for app-level Basic Auth on `/live/`).

### Step 3 — Start & Verify

```bash
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
docker compose ps
bash check.sh
```

`nginx-proxy` waits until all 4 backend services (`aria2-pro`, `rclone`, `filebrowser`, and `dashboard`) pass their healthchecks before starting.

### First-Time AriaNg Setup (Connect to RPC)

When opening AriaNg for the first time, it shows **Disconnected** until you configure the RPC token:

1. Open **AriaNg Settings → RPC**.
2. Set **Aria2 RPC Alias** (optional), **RPC Path** to `jsonrpc`, and:
   - **Local HTTP (`http://localhost/`):** **Aria2 RPC Address** = `localhost`, **Protocol** = `HTTP` (or `WebSocket (ws)`), **Port** = `80`.
   - **VPS HTTPS (`https://your.domain.com/`):** **Aria2 RPC Address** = `your.domain.com`, **Protocol** = `WebSocket (wss)` (or `HTTPS`), **Port** = `443`.
3. Paste `RPC_SECRET` from your `.env` into **Aria2 RPC Secret Token** and reload.

### Updating

```bash
cd Aria-Ariang-Server
git pull
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
```

Downloads, `rclone/rclone.conf`, `aria2/aria2.conf`, `cloud-destinations.json`, and `filebrowser-data/` live on local bind mounts and are preserved across updates.

To pin a specific release instead of `latest`, replace `:latest` on `baba2580/aria2-pro` and `baba2580/nexly-dashboard` in `docker-compose.yml` with a version tag (e.g. `:1.4.1`).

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

Originally rebuilt in `v1.2.0` (**Precision Obsidian**) and upgraded into the **Unified Control-Plane Shell (Option B)** (`1c5f790`, `459f764`, `5c1fd52`) — still a single self-contained `dashboard/public/index.html` with **zero frontend build step** and subpath-safe relative `./api/*` calls:

- **2-zone header bar:** Brand mark (`Nexly Live /live`), 4 external service status pills with `↗` indicators (`Aria2`, `Rclone`, `FileBrowser`, `Portainer`), single **`Control Center`** trigger (`Control` on narrow mobile, with live queue count `#queueCountBadge` and cloud quota warning `#quotaWarnBadge` badges), **`Theme`** menu popover (4 presets with checkmark + keyboard navigation stored in `localStorage` under `nexly-theme`: `Obsidian Sky` / `cyan-pink`, `Violet Rose` / `purple-magenta`, `Emerald Cyan` / `matrix-green`, `Indigo Sky` / `tron-blue`), and live connection pill (`Live · 2s` / `Reconnecting…` / `Offline`). Wraps into ≤2 compact rows on mobile (`≤640px`).
- **Stale connection & Disk Space Guard banners:** When disconnected, `#staleBanner` displays the `Last update` timestamp and dims stale metrics (`.stale-dim`). Below `DISK_GUARD_MIN_FREE_GB` (default `2`), `#diskGuardBanner` auto-pauses Aria2 (with a **Resume Anyway** button) and auto-resumes with `+0.5 GB` hysteresis when `DISK_GUARD_AUTO_RESUME=true`.
- **Vitals strip:**
  - **Network Load (`RX / TX`):** Download & Upload throughput with auto-formatted units (`KB/s` below `1 MB/s`, otherwise `MB/s`).
  - **Host:** Real OS + hostname and live service health summary (`All 4 services up` / `N offline`) — static fake progress bar removed.
  - **CPU / Memory:** Live load % and RAM usage with `role="progressbar"` meters.
  - **Disk:** Free/total storage via `statfs` — keyboard-accessible button shortcut (`Queue →`) that opens **Control Center → Queue**.
- **Real-Time Traffic chart:** Dual-series SVG chart with **separate `↓ Peak` and `↑ Peak`** (plus `Avg`), auto-formatted `KB/s`/`MB/s` Y-axis, clickable **`Down` / `Up` legend toggles**, `Area`/`Bars` mode, `60s`/`120s` history window, crosshair hover/touch inspect, and clamped tooltip.
- **Upload Log Stream:** Real-time Socket.IO tail (200-line client ring buffer, incremental DOM appends, ANSI stripping) with **5 filter chips** (`All`, `Info`, **`Sync`**, `Warn`, `Error`), **text search input** (`Search log lines…`), `Pause` auto-scroll, `Copy` visible logs, and inline-confirmed `Clear` (`DELETE ./api/logs`).
- **Active Operations & Consolidated `Trackers & Maintenance` footer:**
  - Grouped **Downloads · Aria2** and **Uploads · Rclone** with inline **`+ Add URL`** trigger, inline **Pause / Remove** buttons on Aria2 tasks (powered by exposed `gid`), indeterminate progress bars (`progress === -1`) in both **Active Operations** and **Tasks**, and actionable empty states (`+ Add URL / Magnet`, `Manage Destinations`).
  - Consolidated **Trackers & Maintenance** footer displaying loaded-vs-NewTrackon counts (`Loaded`, `Stable API`), live **Backup** & **Trackers** status pills with inline relative timestamps, and 4 action buttons: **`Enhance All`**, **`Cleanup Dead`**, **`Refresh Trackers`**, and **`Run Backup`** (companion CLI restore via `script/restore.sh`; retention controlled by `BACKUP_KEEP_DAYS`, default `14`).
- **Unified Control Center drawer (`#controlDrawer`):** Single accessible slide-over drawer (`540px` desktop / `100vw` mobile, `role="dialog"`, `aria-modal="true"`, focus trap, background `inert`, focus restore on close, `Escape` handling, ARIA `tablist` with arrow-key navigation) housing **5 tabs**:
  1. **`Tasks`:** Enter-key `<form>` to add HTTP(S)/FTP/magnet URIs, `Active` / `Waiting` / `Stopped` views, indeterminate progress (`progress === -1`), per-task Pause/Resume/Remove (inline confirm), and `Pause All` / `Resume All`.
  2. **`Queue`:** Failed uploads and stranded `/data` files, `Refresh`, retry all or single remote, and inline-confirmed `Delete`.
  3. **`History`:** `Last 24h` / `Last 7d` / `All Time` KPI cards, per-remote success-rate pills, status/remote dropdown filters, and inline-confirmed `Clear`.
  4. **`Cloud`:** **Cloud Quotas** summary (with `Refresh` and `>= 90%` warning badge) displayed *above* **Destinations** (toggle ON/OFF, `Test`, inline `Delete`) and the **`Add Destination`** `<form>` (Display name, Rclone remote, optional Folder path).
  5. **`rclone.conf`:** Raw config editor with **dirty-state dot** (`#tabConfigDirtyDot`), **Unsaved changes** badge & guard banner (`Keep Editing` / `Discard`), `[remote]` INI header validation, `.bak` backup, and atomic `0600` write.
- **Safety, accessibility & contrast:** Zero `alert()`/`confirm()`/`prompt()` dialogs (every destructive action uses `armInlineConfirm()`), `try/finally` busy/disabled button guards, inline error states with Retry, dismissible 8s error toasts, WCAG AA contrast (`--text-dim: #90909a`), responsive `320px`–`1920px+` layout with `pointer: coarse` touch targets and `prefers-reduced-motion` support.
- **Tracker data source:** Fetches stable working trackers from `https://newtrackon.com/api/stable` (cached 5 minutes; `?refresh=true` bypasses cache) and diffs loaded Aria2 trackers against it (`unknown` when unreachable).
- **Docker runtime:** Built on `node:22-alpine` (`USER node`, modular backend in `dashboard/lib/{state,ops,backup}.js`), overridden to `${PUID}:${PGID}` in Compose, with `CORS_ORIGIN=false` by default, optional timing-safe HTTP Basic Auth (`DASHBOARD_USER`/`DASHBOARD_PASS`, protecting HTTP and Socket.IO while exempting `/api/health`), and `GET /api/health` for healthchecks.
- **Compose mounts:** Mounts `./aria2:/aria2-state:rw` (for `upload-queue.json`, `history.jsonl`, `backup.log`, `tracker.log`) and `./downloads:/data:rw` (for disk guard & stranded upload management).

<details>
<summary><b>Nexly Live REST API Endpoints</b></summary>

| Method & Path | Purpose |
| :--- | :--- |
| `GET /api/health` | Container healthcheck (`status`, `uptime`) |
| `GET /api/top-trackers` | Top recommended BitTorrent trackers |
| `POST /api/add-trackers` | Append tracker URLs to a download (`gid`, `trackerUrls`) |
| `POST /api/enhance-all` | Enhance active downloads with top trackers |
| `POST /api/tracker-cleanup` | Remove dead trackers from active tasks |
| `GET /api/tracker-health` | Diffs Aria2 loaded `bt-tracker` list against NewTrackon (`?refresh=true`) |
| `GET /api/cloud/quota` | Cloud storage usage across enabled remotes (10 min cache; `?refresh=true`) |
| `GET /api/disk-guard` | Disk space guard status and pause threshold state |
| `GET /api/uploads/queue` | List failed queued uploads and stranded `/downloads` files |
| `POST /api/uploads/retry` | Retry an item via Rclone RC (`relPath`, optional `destinationId`) |
| `DELETE /api/uploads/stranded` | Safely remove a stranded local file/dir and queue entry |
| `GET /api/history` | Transfer history ledger with 24h/7d/all-time totals and per-remote stats |
| `DELETE /api/history` | Clear transfer history ledger (`history.jsonl`) |
| `GET /api/tasks` | List Aria2 `active`, `waiting`, and `stopped` tasks |
| `POST /api/tasks/add` | Add an HTTP(S)/FTP/magnet URI to Aria2 |
| `POST /api/tasks/:action` | `pause`, `unpause`, `remove`, `remove-result`, `pause-all`, `unpause-all` |
| `GET /api/maintenance/status` | Last-run backup & tracker log status and `backupKeepDays` |
| `POST /api/maintenance/backup` | Trigger sanitized config backup via Rclone RC + snapshot pruning |
| `POST /api/maintenance/trackers` | Fetch NewTrackon stable trackers and update Aria2 live |
| `GET /api/cloud/destinations` | List configured cloud destinations |
| `POST /api/cloud/destinations` | Add destination (`name`, `remote`, `path`, `icon`) |
| `PUT /api/cloud/destinations/:id` | Update whitelisted fields (`name`, `remote`, `path`, `enabled`, `icon`) |
| `DELETE /api/cloud/destinations/:id` | Remove destination |
| `GET /api/cloud/remotes` | List available remotes from `rclone.conf` and RC API |
| `GET /api/cloud/rclone-config` | Read raw `rclone.conf` |
| `POST /api/cloud/rclone-config` | Validate, back up, and atomically write `rclone.conf` |
| `POST /api/cloud/test` | Verify remote reachability via `operations/list` |
| `GET /api/logs` | Return last 50 lines of `upload.log` |
| `DELETE /api/logs` | Truncate `upload.log` and broadcast `logs:cleared` |

</details>

For standalone usage, see [`dashboard/README.md`](dashboard/README.md).

---

<a id="multi-cloud-upload"></a>
## Multi-Cloud Upload

Completed downloads are uploaded automatically to every enabled destination in `cloud-destinations.json`.

### Manage via Nexly Live Dashboard

1. Open `http://localhost/live/` (local) or `https://example.com/live/` (VPS).
2. Click **`Control Center`** in the header bar to open the unified slide-over drawer.
3. Open the **`rclone.conf`** tab and paste your remote config (or configure via `docker exec -it rclone rclone config --config="/config/rclone/rclone.conf"`), then click **`Save Config`**.
4. Switch to the **`Cloud`** tab, scroll to **`Add Destination`**, enter a Display name, pick your Rclone remote, optionally set a Folder path, and click **`Add Destination`**.
5. Under **`Destinations`** (below **Cloud Quotas**), toggle targets `ON`/`OFF`, click **`Test`** to verify access, or delete with inline confirmation.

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

For providers requiring browser OAuth (Google Drive, OneDrive, Dropbox), run `rclone config` on your local machine, then copy the generated block from `~/.config/rclone/rclone.conf` (Linux/macOS) or `%APPDATA%\rclone\rclone.conf` (Windows) into **`Control Center → rclone.conf`** in Nexly Live.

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
| `aria2-nginx.conf` | Yes | No | Production Cloudflare HTTPS + mTLS reverse proxy template (also legacy default when `NGINX_CONF` is unset) |
| `aria2-nginx.local.conf` | Yes | No | Local HTTP reverse proxy (`http://localhost` + `http://rclone.localhost`, zero TLS/mTLS) |
| `aria2-nginx.active.conf` | No | No | Generated domain-specific Nginx config created by `setup.sh --cloudflare` / `--direct` |
| `aria2/aria2.conf` | No | Yes | Live Aria2 config (seeded from `aria2/aria2.conf.example` by `setup.sh`) |
| `aria2/script.conf` | Yes | No | Active cleanup settings for `delete.sh`, `clean.sh`, and `upload.sh` (`.torrent` cleanup) |
| `aria2/history.jsonl` | No | No | Transfer history ledger (JSONL, rotated at 1 MB; seeded by `setup.sh`) |
| `aria2/upload-queue.json` | No | No | Failed upload queue & retry state (seeded by `setup.sh`) |
| `cloud-destinations.json` | No | No | Runtime multi-cloud target list (template: `cloud-destinations.example.json`) |
| `rclone/rclone.conf` | No | Yes | Rclone remote definitions & OAuth tokens |
| `certs/` | No | Yes | `aria2.pem`, `aria2.key`, `authenticated_origin_pull_ca.pem` |
| `.htpasswd` | No | Yes | Optional HTTP Basic Auth file (mounted read-only for non-Cloudflare setups) |
| `filebrowser-data/` | No | Yes | FileBrowser Quantum `config.yaml` and SQLite DB (auto-seeded by `setup.sh`) |
| `filebrowser-config.yaml.example` | Yes | No | FileBrowser Quantum configuration template |

---

<a id="automated-features"></a>
## Automated Features

| Task | Trigger / Schedule | Behavior |
| :--- | :--- | :--- |
| **Multi-Cloud Upload** | `on-download-complete` (`script/upload.sh`) | Acquires `flock` (2h wait cap), waits `15s` for stability, skips if `.aria2` control files remain, resolves target subfolders via Aria2 RPC `.result.dir` and `.torrent` metadata via JSON-RPC (respecting `delete-dot-torrent` in `script.conf`), uses `sync/copy` (dirs) or `operations/copyfile` (files) with configurable `curl` timeouts (`10s` connect / `60s` start / `30s` status), 5 start retries (`5s`→`120s` backoff), polls every `2s` up to `4h` (aborts after 5 consecutive failures), and retries full uploads up to 3 times (`60s`/`120s` backoff). Records failed uploads to `aria2/upload-queue.json` (clearing on success) and appends JSONL transfer stats to `aria2/history.jsonl` (rotated at 1 MB). Rotates `upload.log` at 1 MB (keeps `.1`/`.2`/`.3` via `copytruncate`). Deletes local files (and `.torrent` metadata) **only** when all enabled destinations succeed. |
| **Task Stop / Error Cleanup** | `on-download-stop` (`script/delete.sh`) | Removes incomplete `.aria2` and partial files for errored/removed tasks according to `aria2/script.conf` (`delete-on-removed`, `delete-on-error`, `delete-on-unknown`), using `jq`-escaped RPC payloads (with fallback) and `curl` timeouts (`5s`/`10s`). |
| **Config Cloud Backup** | Daily at 3:00 AM (`script/backup.sh`) | Copies sanitized `aria2.conf` (`rpc-secret=[REDACTED]`, strips `bt-tracker=`), `script.conf`, `cloud-destinations.json`, and scripts to `BACKUP_DEST` (or first enabled remote + `:Aria2Backups/<YYYYMMDD>`) via Rclone RC API (`chown`s staging dir to `PUID:PGID`, verifies upload via `operations/list`, prunes snapshots older than `BACKUP_KEEP_DAYS`). `tracker.log` and `backup.log` are capped at 1 MB (last 500 lines) in cron. |
| **Config Restore** | Manual CLI (`script/restore.sh`) | Lists (`--list`) or restores `<YYYYMMDD>` backup snapshots (`--dry-run`, `--yes`), shows unified diffs, backs up replaced files to `*.bak`, and stages `aria2.conf.sanitized` for manual review instead of overwriting live `aria2.conf`. |
| **BT Tracker Refresh** | Daily at 4:00 AM (`script/tracker.sh`) | Fetches tracker lists (supports `CUSTOM_TRACKER_URL`, falls back across 3 mirrors), filters IPv6 if disabled, updates `aria2.conf` and pushes live via hardened `jq` JSON-RPC. |
| **Healthchecks** | Every 30s (`nginx-proxy`: 60s) | Built-in Docker healthchecks for `aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, and `dashboard` (`portainer:lts` is distroless with no shell). |
| **Log Rotation** | Continuous | Docker `json-file` capped at `10m` × `3` files per service. |

> [!TIP]
> **Key Aria2 defaults (`aria2/aria2.conf.example`):** `max-concurrent-downloads=5`, `split=64`, `max-connection-per-server=32`, `disk-cache=64M`, `bt-force-encryption=true`, `seed-ratio=1.0`, `seed-time=0`, `bt-detach-seed-only=true`, `rpc-max-request-size=50M`. Uncomment ports `6888/tcp` and `6888/udp` in `docker-compose.yml` (and open in your firewall) for inbound BitTorrent/DHT peers.

> [!NOTE]
> **Manual cleanup & disaster recovery:** `script/clean.sh` is not hooked automatically and can be run via `docker exec aria2-pro /config/script/clean.sh "" 1 "/downloads/<file_or_folder>"` when needed. Because `script/backup.sh` intentionally excludes secrets, back up `.env`, `rclone/rclone.conf`, `certs/`, and `filebrowser-data/` separately to an encrypted store. `portainer_data` is a named Docker volume (avoid `docker system prune --volumes`).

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
docker compose -f docker-compose.yml ps
# Example output:
# NAME              STATUS
# aria2-pro         Up 5 minutes (healthy)
# filebrowser       Up 5 minutes (healthy)
# nexly-dashboard   Up 5 minutes (healthy)
# nginx-proxy       Up 5 minutes (healthy)
# portainer         Up 5 minutes
# rclone            Up 5 minutes (healthy)

# Follow logs (note: Compose service name is `dashboard`, container name is `nexly-dashboard`)
docker compose -f docker-compose.yml logs -f --tail=50 aria2-pro dashboard
```
</details>

<details>
<summary><b>Rclone & Cloud Diagnostics</b></summary>

```bash
# List configured remotes (--config is required because HOME=/tmp inside the container)
docker exec rclone rclone listremotes --config="/config/rclone/rclone.conf"
# Example output:
# gdrive:
# onedrive:

# Check storage quota
docker exec rclone rclone about gdrive: --config="/config/rclone/rclone.conf"
# Example output:
# Total:   15 GiB
# Used:    2.41 GiB
# Free:    12.59 GiB

# Test manual transfer with progress
docker exec -it rclone rclone copy /downloads/test.txt gdrive:/Uploads -P --config="/config/rclone/rclone.conf"

# Interactive remote configuration
docker exec -it rclone rclone config --config="/config/rclone/rclone.conf"
```
</details>

<details>
<summary><b>Health Check & Cron Logs</b></summary>

```bash
# Run system health dashboard (trackers, disk, containers, transfer queue, cloud capacity, upload log tail)
bash check.sh

# Inspect tracker update, backup, and upload logs
tail -n 30 aria2/tracker.log aria2/backup.log aria2/upload.log

# List or dry-run restore config snapshots from cloud backup
docker exec aria2-pro /config/script/restore.sh --list
# Example output:
# Available snapshots in gdrive:Aria2Backups:
#   20261222
#   20261221
docker exec aria2-pro /config/script/restore.sh 20261222 --dry-run
```
</details>

---

<a id="uninstall-completely"></a>
## Uninstall Completely

Everything created by `./setup.sh` and Docker Compose is self-contained inside Docker and the `Aria-Ariang-Server/` folder (no systemd services, cron jobs, or `/etc/hosts` edits are made).

> [!CAUTION]
> This permanently deletes `downloads/`, `rclone/rclone.conf`, `.env`, `filebrowser-data/`, `certs/`, and the `portainer_data` volume. Back up anything you need first.

```bash
# 1. Inside Aria-Ariang-Server/: remove containers, aria2-net, portainer_data, and pulled images
#    (omit --rmi all to keep cached images)
docker compose -f docker-compose.yml down -v --rmi all --remove-orphans

# 2. Delete the repository and all local data/secrets (use sudo if permissions deny)
cd ..
rm -rf Aria-Ariang-Server

# 3. Verify nothing remains
docker ps -a | grep -E 'aria2-pro|nginx-proxy|rclone|filebrowser|portainer|nexly-dashboard' || echo "No containers left"
docker volume ls | grep portainer_data || echo "No volume left"
docker network ls | grep aria2-net || echo "No network left"
# Expected output:
# No containers left
# No volume left
# No network left
```

If you manually added `127.0.0.1 rclone.localhost` to `/etc/hosts`, remove that line, and optionally clear browser site data for `localhost` and `rclone.localhost`. See **[Deployment Guide — Uninstall Completely](DEPLOYMENT.md#uninstall)** for details.

---

<a id="troubleshooting"></a>
## Troubleshooting

<details>
<summary><b>Common Issues & Fixes</b></summary>

- **Portainer asks for a "setup token" on first login:** Portainer CE `lts` (`2.39.4+` / `2.43+`) prints a one-time `setup_token=` to container logs on startup (regenerated on restart).
  - **Docker Desktop:** **Containers → `portainer` → Logs** → search `setup_token` → paste only the value after `setup_token=` (e.g., for `setup_token=EXAMPLE_TOKEN_VALUE_NOT_REAL`, paste `EXAMPLE_TOKEN_VALUE_NOT_REAL`).
  - **Terminal:** `docker logs portainer 2>&1 | grep setup_token` (Windows PowerShell: `Select-String setup_token`).
  - See **[Deployment Guide — Finding the Portainer Setup Token](DEPLOYMENT.md#portainer-setup-token)** for Podman/Kubernetes steps and optional bypass flags (`--no-setup-token`, `PORTAINER_NO_SETUP_TOKEN=1`).
- **Portainer shows no health status / `docker exec portainer sh` fails:** Expected — `portainer/portainer-ce:lts` is distroless (no `/bin/sh`). Use `docker logs portainer` or visit `/portainer/`.
- **Pages don't open on `localhost` (`/`, `/live/`, `/download/`, `/portainer/`, `/rclone/`):** Run `./setup.sh --local && docker compose -f docker-compose.yml up -d --force-recreate nginx-proxy`, then run `bash check.sh`. Use `/portainer/` (note the `r`). If your browser previously cached a `301` redirect to `https://localhost`, clear site data for `localhost` or test in an incognito window. For Rclone GUI, open `http://rclone.localhost/` (add `127.0.0.1 rclone.localhost` to `/etc/hosts` if it doesn't resolve).
- **AriaNg shows "Disconnected":** Open AriaNg **Settings → RPC**.
  - **Local example:** Address `localhost`, Protocol `HTTP` (or `ws`), Port `80`, Path `jsonrpc`, Secret `<RPC_SECRET from .env>`.
  - **VPS example:** Address `example.com`, Protocol `HTTPS` (or `wss`), Port `443`, Path `jsonrpc`, Secret `<RPC_SECRET from .env>`.
- **Secrets mismatch after setup:** Do **not** run `cp .env.example .env` after `./setup.sh`. If `setup.sh` or `check.sh` warns that `RPC_SECRET` doesn't match `aria2/aria2.conf`, sync `rpc-secret=` in `aria2/aria2.conf` with `.env` and restart `aria2-pro`.
- **HTTP 400 "No required SSL certificate was sent":** Expected when hitting the origin IP directly while Cloudflare Authenticated Origin Pulls (`ssl_verify_client on`) is enabled. Access via your Cloudflare-proxied domain.
- **Cloudflare 522 / 526:** Confirm SSL/TLS mode is **Full (strict)**, `certs/aria2.pem` + `certs/aria2.key` match your domain, DNS `A` record points to the VPS, and ports `80`/`443` are open in both cloud VCN/security group and `iptables`.
- **`errorCode=16: Permission denied` in Aria2:** Run `sudo chown -R "$(id -u):$(id -g)" downloads script aria2 rclone && chmod 750 downloads aria2 rclone && chmod 755 script`.
- **FileBrowser Quantum fails to start or rejects login:** Re-run `./setup.sh` to seed `filebrowser-data/config.yaml` (with `minLength: 10` and your `.env` admin credentials) and set `750`/`600` permissions. Check `docker logs filebrowser` and `curl http://localhost:80/download/health` inside the container.
- **Compose builds locally on production:** A local `docker-compose.override.yml` is present — pass `-f docker-compose.yml` (or remove the override file).
- **`rclone` Web GUI missing, broken, or shows "URL is not configured":** Ensure the `rclone.<domain>` DNS record and Cloudflare Access app exist, `certs/aria2.pem` covers `*.<domain>`, and Nginx routes `rclone.<domain>` `/` → `302 /login?url=...`, `/login` → `rclone:5580`, and `/rclone-api/` → `rclone:5572`.
- **Local files remain after download finishes:** Inspect `aria2/upload.log` and **`Control Center → Queue`** in Nexly Live (`/live/`, backed by `aria2/upload-queue.json`) — safe cleanup intentionally keeps files if no destination is enabled or if *any* destination fails. Use **Retry** or inline-confirmed **Delete** in the Queue tab after resolving the issue.

> For the full canonical troubleshooting log (including Windows/Docker Desktop notes and future issues), see **[DEPLOYMENT.md — Common Problems & Instant Fixes](DEPLOYMENT.md#part-e-troubleshooting)**.

</details>

---

<a id="local-development"></a>
## Local Development

To build `aria2-pro` and `nexly-dashboard` from local source (`Dockerfile.aria2` and `dashboard/Dockerfile`), keep or create a git-ignored `docker-compose.override.yml`:

```yaml
services:
  aria2-pro:
    build:
      context: .
      dockerfile: Dockerfile.aria2
  dashboard:
    build: ./dashboard
```

Then run `docker compose up -d --build`. Remove the file or pass `-f docker-compose.yml` on production servers to pull multi-arch Docker Hub images.

### Running Tests

```bash
# Dashboard backend & ops suite unit tests (Node built-in runner)
npm --prefix dashboard test

# Shell script syntax checks & smoke tests
for f in setup.sh deploy.sh check.sh script/*.sh script/core test/scripts.test.sh; do bash -n "$f"; done
bash test/scripts.test.sh
```

---

<a id="security-architecture"></a>
## Security Architecture

- **Cloudflare Access + Authenticated Origin Pulls (mTLS):** `nginx-proxy` enforces `ssl_verify_client on` using `certs/authenticated_origin_pull_ca.pem`, rejecting direct-to-origin requests that bypass Cloudflare.
- **TLS 1.2/1.3 & HTTP/2:** Port `80` redirects to HTTPS; responses (including AriaNg's cached static assets) include `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`, and `Referrer-Policy: strict-origin-when-cross-origin`. Proxy blocks forward `X-Forwarded-Proto $scheme`.
- **Token-Gated RPC & Optional Dashboard Auth:** `/jsonrpc` requires Aria2's `RPC_SECRET`; `dashboard/server.js` fails fast on missing secrets and supports optional timing-safe HTTP Basic Auth (`DASHBOARD_USER`/`DASHBOARD_PASS`, protecting HTTP and Socket.IO while exempting `/api/health`). Although `aria2.conf.example` sets `rpc-listen-all=true` and `rpc-allow-origin-all=true`, port `6800` is never published outside `aria2-net`.
- **Least-Privilege Runtime & Files:** `rclone`, `filebrowser`, and `nexly-dashboard` run as `${PUID}:${PGID}`. `setup.sh` auto-fetches `certs/authenticated_origin_pull_ca.pem` when missing, sets `750` on data/config dirs (`downloads`, `aria2`, `rclone`, `filebrowser-data`), and sets `600` on `.env`, `rclone/rclone.conf`, `aria2/aria2.conf`, `certs/aria2.key`, `filebrowser-data/config.yaml`, `filebrowser-data/filebrowser.sqlite`, and `aria2/{upload.log,history.jsonl,backup.log,tracker.log,upload-queue.json}`.
- **Isolated Bridge Network:** Only ports `80` and `443` are published; Aria2 (`6800`), Rclone (`5572` RC API, `5580` GUI), FileBrowser Quantum (`80`), Portainer (`9000`), and Dashboard (`3000`) communicate strictly inside `aria2-net`.
- **Zero Secrets in Git:** `.env`, `.htpasswd`, `certs/`, `rclone/rclone.conf`, `aria2/aria2.conf`, `cloud-destinations.json`, `filebrowser-data/`, and legacy `filebrowser.db` are git-ignored; `script/backup.sh` redacts `rpc-secret` before uploading.

---

<a id="project-structure"></a>
## Project Structure

```
Aria-Ariang-Server/
├── .github/workflows/
│   └── docker-publish.yml          # Test gate, multi-arch Docker Hub CI & auto GitHub Release (on v* tags)
├── aria2/
│   ├── aria2.conf.example          # Tracked Aria2 config template
│   ├── script.conf                 # Active post-download cleanup settings
│   └── README.md                   # Docker Hub overview for baba2580/aria2-pro
├── ariang/                         # AriaNg static SPA frontend
├── assets/
│   ├── banner.png                  # Repository telemetry hero banner
│   └── banner-cube.png             # Isometric server & cloud sync banner
├── certs/                          # Git-ignored TLS & AOP mTLS certificates
├── dashboard/                      # Nexly Live Dashboard (Node.js + Socket.IO)
│   ├── Dockerfile                  # Dashboard container image (node:22-alpine, USER node)
│   ├── .dockerignore
│   ├── package.json
│   ├── server.js                   # Express + Socket.IO backend
│   ├── lib/
│   │   ├── backup.js               # Maintenance backup trigger & status helpers
│   │   ├── ops.js                  # Queue, stranded scan, quota & history helpers
│   │   └── state.js                # Atomic state file & JSONL ledger utilities
│   ├── test/
│   │   ├── ops.test.js             # Ops Suite unit tests (node --test)
│   │   └── server.test.js          # Backend unit tests (node --test)
│   ├── README.md                   # Docker Hub overview for baba2580/nexly-dashboard
│   └── public/
│       └── index.html              # Single-file Unified Control-Plane Shell UI (Precision Obsidian)
├── docs/                           # Design specs & implementation plans
├── downloads/                      # Git-ignored download volume
├── filebrowser-data/               # Git-ignored FileBrowser Quantum config & SQLite DB
├── rclone/                         # Git-ignored Rclone config directory
├── script/                         # Mounted to /config/script in aria2-pro
│   ├── upload.sh                   # Locked multi-cloud uploader, RPC dir targeting, queue & history
│   ├── backup.sh                   # Daily sanitized backup, verification & retention pruning
│   ├── restore.sh                  # CLI snapshot list/diff/restore tool
│   ├── tracker.sh                  # Daily BT tracker updater (hardened jq RPC)
│   ├── clean.sh                    # Post-upload cleanup helper
│   ├── delete.sh                   # Task removal / error cleanup helper (jq RPC + timeouts)
│   └── core                        # Shared shell helpers
├── test/
│   └── scripts.test.sh             # Shell script smoke test suite
├── .env.example                    # Environment configuration template
├── aria2-nginx.conf                # Production Cloudflare HTTPS + mTLS Nginx template (legacy default)
├── aria2-nginx.local.conf          # Local HTTP Nginx config (localhost + rclone.localhost)
├── check.sh                        # CLI system health dashboard
├── cloud-destinations.example.json # Multi-cloud target list template
├── deploy.sh                       # Automated fresh VPS deploy script
├── docker-compose.yml              # 6-service Docker Compose stack
├── docker-compose.override.yml     # Git-ignored local dev build override (optional)
├── Dockerfile.aria2                # Aria2 Pro + s6 crond image definition
├── filebrowser-config.yaml.example # FileBrowser Quantum config template
├── setup.sh                        # Pre-flight init, secret gen & permission hardening
├── Aria-Ariang Server.md           # Production Requirements Document (PRD)
├── CHANGELOG.md                    # Release changelog
├── DEPLOYMENT.md                   # Detailed step-by-step deployment guide
├── MAINTENANCE_CHEAT_SHEET.md      # Daily ops & Git sync cheat sheet
├── LICENSE                         # MIT License
└── README.md                       # This file
```

---

<a id="documentation"></a>
## Documentation

| Document | Contents |
| :--- | :--- |
| [`DEPLOYMENT.md`](DEPLOYMENT.md) | Step-by-step VPS setup, Cloudflare Origin CA + mTLS, Oracle Cloud rules, troubleshooting |
| [`MAINTENANCE_CHEAT_SHEET.md`](MAINTENANCE_CHEAT_SHEET.md) | Git sync workflows, Docker ops, container commands, cron schedule, host maintenance |
| [`CHANGELOG.md`](CHANGELOG.md) | Release history, breaking changes, and upgrade notes |
| [`Aria-Ariang Server.md`](Aria-Ariang%20Server.md) | Full Production Requirements Document (PRD) & architecture reference |
| [`dashboard/README.md`](dashboard/README.md) | Standalone `baba2580/nexly-dashboard` deployment & environment variables |
| [`aria2/README.md`](aria2/README.md) | Standalone `baba2580/aria2-pro` deployment, s6 `crond`, & environment variables |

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
