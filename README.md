<p align="center">
  <img src="assets/banner.png" alt="Aria-AriaNg Server - Self-hosted download station telemetry banner" width="49%" />
  <img src="assets/banner-cube.png" alt="Aria-AriaNg Server - Isometric server stack and multi-cloud sync" width="49%" />
</p>

<p align="center">
  <a href="https://github.com/Akai-Abd/Aria-Ariang-Server/releases/tag/v1.4.1"><img src="https://img.shields.io/badge/Release-v1.4.1-22c55e?logo=github&logoColor=white" alt="Release v1.4.1" /></a>
  <a href="https://hub.docker.com/u/baba2580"><img src="https://img.shields.io/badge/Docker%20Hub-baba2580-2496ED?logo=docker&logoColor=white" alt="Docker Hub" /></a>
  <a href="DEPLOYMENT.md"><img src="https://img.shields.io/badge/Docs-Deployment%20Guide-0ea5e9?logo=markdown&logoColor=white" alt="Deployment Guide" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license" /></a>
</p>

<p align="center">
  <a href="https://github.com/Akai-Abd/Aria-Ariang-Server"><img src="https://img.shields.io/github/stars/Akai-Abd/Aria-Ariang-Server?style=flat" alt="GitHub stars" /></a>
  <a href="https://github.com/Akai-Abd/Aria-Ariang-Server/forks"><img src="https://img.shields.io/github/forks/Akai-Abd/Aria-Ariang-Server?style=flat" alt="GitHub forks" /></a>
  <a href="https://github.com/Akai-Abd/Aria-Ariang-Server/graphs/contributors"><img src="https://img.shields.io/github/contributors/Akai-Abd/Aria-Ariang-Server?style=flat" alt="Contributors" /></a>
  <a href="https://hub.docker.com/r/baba2580/aria2-pro"><img src="https://img.shields.io/docker/pulls/baba2580/aria2-pro?label=aria2-pro%20pulls&logo=docker" alt="aria2-pro Docker pulls" /></a>
  <a href="https://hub.docker.com/r/baba2580/nexly-dashboard"><img src="https://img.shields.io/docker/pulls/baba2580/nexly-dashboard?label=nexly-dashboard%20pulls&logo=docker" alt="nexly-dashboard Docker pulls" /></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/-Docker%20Compose-2496ED?logo=docker&logoColor=white" alt="Docker Compose" />
  <img src="https://img.shields.io/badge/-Aria2%20Pro-FF6600?logo=aria2&logoColor=white" alt="Aria2 Pro" />
  <img src="https://img.shields.io/badge/-Rclone%201.76.1-3b82f6?logo=rclone&logoColor=white" alt="Rclone 1.76.1" />
  <img src="https://img.shields.io/badge/-Nginx-009639?logo=nginx&logoColor=white" alt="Nginx" />
  <img src="https://img.shields.io/badge/-Node.js%2022-339933?logo=node.js&logoColor=white" alt="Node.js 22" />
  <img src="https://img.shields.io/badge/-Shell-4EAA25?logo=gnu-bash&logoColor=white" alt="Shell" />
  <img src="https://img.shields.io/badge/-amd64%20%7C%20arm64-0db7ed?logo=linux&logoColor=white" alt="amd64 and arm64" />
</p>

> [!WARNING]
> **Official sources only.** Pull and run Aria-AriaNg Server only from verified channels: the GitHub repository [github.com/Akai-Abd/Aria-Ariang-Server](https://github.com/Akai-Abd/Aria-Ariang-Server) and the Docker Hub images [`baba2580/aria2-pro`](https://hub.docker.com/r/baba2580/aria2-pro) and [`baba2580/nexly-dashboard`](https://hub.docker.com/r/baba2580/nexly-dashboard).

<div align="center">

<table aria-label="Primary links">
<tr>
<td width="33%" align="center">
  <a href="#install-aria-ariang-server">
    <strong>Quick Start (Local / VPS)</strong>
  </a><br />
  <sub>One command with <code>./setup.sh</code> · HTTP or TLS</sub>
</td>
<td width="33%" align="center">
  <a href="DEPLOYMENT.md">
    <strong>Deployment Guide</strong>
  </a><br />
  <sub>Cloudflare Origin CA · mTLS · Examples</sub>
</td>
<td width="33%" align="center">
  <a href="DEPLOYMENT.md#part-e-troubleshooting">
    <strong>Troubleshooting</strong>
  </a><br />
  <sub>Portainer token · Logs · Instant fixes</sub>
</td>
</tr>
</table>

</div>

<p align="center"><a href="#install-aria-ariang-server">Jump to install ↓</a></p>

# Aria-AriaNg Server

Your downloader can grab files, but **Aria-AriaNg Server** gives you a production-ready, automated download and multi-cloud sync stack: it fetches over HTTP/HTTPS/FTP/SFTP/BitTorrent, verifies completion, uploads to every enabled cloud remote with retries and locking, deletes local files only after every upload succeeds, monitors everything from the **Nexly Live** Unified Control-Plane Shell, and backs up sanitized configs automatically.

```text
download -> verify -> upload -> retry-safe cleanup -> monitor -> back up -> restore
```

Instead of wiring Aria2, Rclone, Nginx, TLS, file browsing, and cron scripts together by hand, run `./setup.sh` once and start all 6 containers.

> Download anywhere. Sync safely. Delete only after every remote succeeds.

Aria-AriaNg Server is MIT-licensed open source with native multi-arch (`linux/amd64`, `linux/arm64`) images — tuned for low-RAM VPS instances (Oracle Cloud Always Free ARM, Hetzner, DigitalOcean) as well as local laptops and Docker Desktop.

| Included | Count / Spec | What it gives you |
| --- | ---: | --- |
| Containers | 6 services | `aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, `portainer`, `nexly-dashboard` |
| Cloud providers | 70+ remotes | OneDrive, Google Drive, Dropbox, MEGA, S3, and more via Rclone `1.76.1` |
| Dashboard | Unified Shell | **Nexly Live** (`/live/`) — single **Control Center** drawer with 5 tabs |
| REST API | 29 endpoints | Tasks, upload queue, history, quotas, disk guard, trackers, backups, logs |
| Automation | Daily `crond` | `03:00` sanitized config backup + `04:00` live BitTorrent tracker refresh |
| Security | Zero-trust ready | Cloudflare Access + Authenticated Origin Pulls (mTLS) + `RPC_SECRET` |
| Platforms | `amd64` / `arm64` | Linux servers, Raspberry Pi, Oracle ARM, macOS, Windows (WSL2) |

---

<a id="install-aria-ariang-server"></a>
<a id="quick-start"></a>
## Install Aria-AriaNg Server

> [!IMPORTANT]
> **Prerequisites:** Docker Engine 20.10+ with Compose v2+ (or Docker Desktop), `git`, `curl`, and `openssl` (`jq` recommended for `check.sh` stats). Only ports `80` and `443` need to be free on the host.

### Recommended: one-time local setup (`http://localhost`)

No domain, no SSL certificates, and no Cloudflare required:

```bash
# 1. Clone the repository
git clone https://github.com/Akai-Abd/Aria-Ariang-Server.git
cd Aria-Ariang-Server

# 2. Run one-time setup (generates .env secrets, PUID/PGID, aria2.conf, FileBrowser config & local Nginx)
chmod +x setup.sh check.sh deploy.sh
./setup.sh --local
# Example output:
#   [1/6] Ensuring directory structure...
#   [2/6] Fixing Docker bind-mount targets...
#   [3/6] Configuring Environment & Credentials...
#   [4/6] Initializing FileBrowser Quantum config...
#   [5/6] Setting least-privilege directory and file permissions...
#   [6/6] Pre-flight initialization complete!

# 3. Pull and start all 6 containers
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans

# 4. Verify containers and live HTTP routes
bash check.sh
# Example Section 6 output:
#   AriaNg       http://localhost/           (HTTP 200)
#   Nexly Live   http://localhost/live/      (HTTP 200)
#   FileBrowser  http://localhost/download/  (HTTP 200)
#   Portainer    http://localhost/portainer/ (HTTP 200)
#   Rclone GUI   http://rclone.localhost/    (HTTP 302)
```

> [!WARNING]
> **Do NOT run `cp .env.example .env` after `./setup.sh`.** Doing so overwrites your generated random secrets and `PUID`/`PGID` (causing mismatch with `aria2/aria2.conf` and `filebrowser-data/config.yaml`). View your generated credentials anytime with:
> ```bash
> grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN|NGINX_CONF)=' .env
> ```

#### Windows / Docker Desktop first-time walkthrough

If you are running on Windows with Docker Desktop:

1. Enable the **WSL2 backend** in Docker Desktop and install **Ubuntu** from the Microsoft Store.
2. Run all clone, `./setup.sh --local`, `docker compose`, and `bash check.sh` commands inside the **Ubuntu (WSL2)** terminal (not CMD/PowerShell).
3. If `http://rclone.localhost/` does not resolve, open Notepad as Administrator, edit `C:\Windows\System32\drivers\etc\hosts`, and append:
   ```text
   127.0.0.1 rclone.localhost
   ```
4. For **Portainer's first-time setup token**, open **Docker Desktop → Containers → `portainer` → Logs**, search `setup_token`, and copy only the value after `setup_token=` (in PowerShell: `docker logs portainer 2>&1 | Select-String setup_token`). See [DEPLOYMENT.md#portainer-setup-token](DEPLOYMENT.md#portainer-setup-token).

### Choose your deployment mode

`setup.sh` writes `NGINX_CONF` to `.env` and leaves the tracked `aria2-nginx.conf` untouched so future `git pull` updates never conflict. Always pass `-f docker-compose.yml` on production servers to avoid picking up a local `docker-compose.override.yml`.

| Mode | Command | Best for |
| :--- | :--- | :--- |
| **Local HTTP** | `./setup.sh --local` | Laptops, desktops, LAN testing (`http://localhost`, zero TLS) |
| **VPS + Cloudflare** | `./setup.sh --cloudflare --domain example.com` | Production 24/7 VPS with Origin CA, Access & AOP mTLS |
| **VPS Direct** | `./setup.sh --direct --domain example.com` | Public VPS without Cloudflare (enable Basic Auth + Let's Encrypt) |

<details>
<summary><strong>Automated VPS install (Cloudflare recommended)</strong></summary>

```bash
# Replace example.com with your domain
curl -fsSL https://raw.githubusercontent.com/Akai-Abd/Aria-Ariang-Server/main/deploy.sh | DOMAIN=example.com bash
```

1. Point Cloudflare proxied `A` records for `example.com` and `rclone.example.com` to your VPS IP; set SSL/TLS mode to **Full (strict)**.
2. Save your wildcard Cloudflare Origin CA cert to `certs/aria2.pem` and key to `certs/aria2.key` (`chmod 600 certs/aria2.key`), and enable **Authenticated Origin Pulls**.
3. Create Cloudflare Access apps protecting `example.com` and `rclone.example.com`, plus a **Bypass** policy for `example.com/jsonrpc` (Aria2 enforces `RPC_SECRET`).
4. Verify with `docker compose -f docker-compose.yml ps && bash check.sh`.

Full walkthrough with screenshots/examples: **[DEPLOYMENT.md — Part B](DEPLOYMENT.md#part-b-vps-cloudflare)**.
</details>

<details>
<summary><strong>Oracle Cloud Always Free VPS notes</strong></summary>

Oracle Cloud's `VM.Standard.A1.Flex` (up to 4 OCPUs / 24 GB RAM / 200 GB ARM64) works out of the box with our `linux/arm64` images.

1. Provision Ubuntu 22.04+ or Oracle Linux 8+ with 50 GB+ boot volume.
2. Add ingress rules in **VCN → Default Security List** for TCP `80` and `443` from `0.0.0.0/0` (add TCP/UDP `6888` only if enabling inbound BitTorrent peers).
3. Open OS firewall ports:
   ```bash
   sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80 -j ACCEPT
   sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
   sudo netfilter-persistent save
   sudo netfilter-persistent reload
   ```
4. Run the automated VPS install above (or `./setup.sh --local` for local testing).
</details>

<details>
<summary><strong>First-time app logins (AriaNg &amp; Portainer)</strong></summary>

| App | Local URL | VPS URL *(example)* | First-time login |
| :--- | :--- | :--- | :--- |
| **AriaNg** | `http://localhost/` | `https://example.com/` | Settings → RPC: paste `RPC_SECRET` from `.env` |
| **Nexly Live** | `http://localhost/live/` | `https://example.com/live/` | No login locally (Cloudflare Access or `DASHBOARD_USER`/`PASS` on VPS) |
| **FileBrowser** | `http://localhost/download/` | `https://example.com/download/` | `FB_USER` / `FB_PASS` from `.env` |
| **Portainer** | `http://localhost/portainer/` | `https://example.com/portainer/` | Admin account + one-time [`setup_token`](DEPLOYMENT.md#portainer-setup-token) |
| **Rclone GUI** | `http://rclone.localhost/` | `https://rclone.example.com/` | `RCLONE_USER` / `RCLONE_PASS` from `.env` |

**Connect AriaNg to Aria2 (1-time):** open **AriaNg Settings → RPC**, set **RPC Path** to `jsonrpc`, paste `RPC_SECRET` from `.env`, and use:
- **Local HTTP:** Address `localhost`, Protocol `HTTP` (or `ws`), Port `80`
- **VPS HTTPS:** Address `example.com`, Protocol `WebSocket (wss)` (or `HTTPS`), Port `443`
</details>

<details>
<summary><strong>Environment variables (<code>.env</code>) &amp; Docker Hub images</strong></summary>

Multi-arch (`linux/amd64`, `linux/arm64`) images are built and published on `v*` tag pushes via [`.github/workflows/docker-publish.yml`](.github/workflows/docker-publish.yml) (gated on `npm --prefix dashboard test`, `bash -n`, and `bash test/scripts.test.sh`, with automated GitHub Releases from [`CHANGELOG.md`](CHANGELOG.md)):

| Image | Architectures | Docker Hub |
| :--- | :---: | :--- |
| `baba2580/aria2-pro` | `amd64` / `arm64` | [hub.docker.com/r/baba2580/aria2-pro](https://hub.docker.com/r/baba2580/aria2-pro) |
| `baba2580/nexly-dashboard` | `amd64` / `arm64` | [hub.docker.com/r/baba2580/nexly-dashboard](https://hub.docker.com/r/baba2580/nexly-dashboard) |

`setup.sh` generates strong secrets (`openssl rand -hex 16`) and refuses empty or `changeme` values. Optional tuning variables in `.env`:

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

# Optional: Rclone memory/concurrency tuning (safe for 1-2 GB RAM VPS)
# RCLONE_DRIVE_CHUNK_SIZE=32M
# RCLONE_TRANSFERS=2
# RCLONE_BUFFER_SIZE=16M
# RCLONE_CHECKERS=4
# RCLONE_DRIVE_UPLOAD_CUTOFF=1000T

# Optional: App-level Basic Auth for Nexly Live (when not behind Cloudflare Access)
# DASHBOARD_USER=admin
# DASHBOARD_PASS=your_secure_password

# Optional: Backup target & retention (default: first enabled remote + :Aria2Backups, 14 days)
# BACKUP_DEST=gdrive:Aria2Backups
# BACKUP_KEEP_DAYS=14

# Optional: Disk Space Guard (auto-pause Aria2 below threshold)
# DISK_GUARD_MIN_FREE_GB=2
# DISK_GUARD_AUTO_RESUME=true
```
</details>

<details>
<summary><strong>Update, reset, or uninstall completely</strong></summary>

### Update to latest release
```bash
cd Aria-Ariang-Server
git pull
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
```
To pin a specific release instead of `latest`, change `:latest` on `baba2580/aria2-pro` and `baba2580/nexly-dashboard` in `docker-compose.yml` to a tag (for example `:1.4.1`). Local bind mounts (`downloads/`, `rclone/rclone.conf`, `aria2/aria2.conf`, `cloud-destinations.json`, `filebrowser-data/`) are preserved across updates.

### Uninstall completely

> [!CAUTION]
> This permanently deletes `downloads/`, `rclone/rclone.conf`, `.env`, `filebrowser-data/`, `certs/`, and the `portainer_data` volume. Back up anything you need first.

```bash
# 1. Remove containers, aria2-net, portainer_data, and pulled images (omit --rmi all to keep cached images)
docker compose -f docker-compose.yml down -v --rmi all --remove-orphans

# 2. Delete the repository and local data/secrets (use sudo if permissions deny)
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
If you manually added `127.0.0.1 rclone.localhost` to `/etc/hosts`, remove that line and optionally clear browser site data for `localhost`. See **[DEPLOYMENT.md — Uninstall Completely](DEPLOYMENT.md#uninstall)**.
</details>

---

## Start Using Aria-AriaNg Server

Start with the task you need:

| What you are doing | Start here |
| :--- | :--- |
| Downloading a file or magnet | Open AriaNg (`/`) or click **`+ Add URL`** in **Nexly Live (`/live/`)** |
| Connecting Google Drive / OneDrive / S3 | Run `rclone config` locally → paste into **`Control Center → rclone.conf`** → add target in **`Cloud`** |
| Retrying a failed or stranded upload | Open **`Control Center → Queue`** (or click the **Disk** card shortcut `Queue →`) |
| Checking transfer totals & success rate | Open **`Control Center → History`** (`Last 24h` / `Last 7d` / `All Time`) |
| Refreshing or cleaning dead BT trackers | Click **`Enhance All`**, **`Cleanup Dead`**, or **`Refresh Trackers`** in **Trackers & Maintenance** |
| Finding Portainer's first-time setup token | `docker logs portainer 2>&1 \| grep setup_token` (or Docker Desktop → Logs) |
| Checking overall stack health | Run `bash check.sh` |
| Restoring a cloud config backup | `docker exec aria2-pro /config/script/restore.sh --list` then `<YYYYMMDD> --dry-run` |
| Diagnosing a broken page or login | See **[Troubleshooting](#troubleshooting)** or **[DEPLOYMENT.md Part E](DEPLOYMENT.md#part-e-troubleshooting)** |

---

<a id="nexly-live-dashboard"></a>
## Nexly Live Dashboard (`/live/`)

Originally rebuilt in `v1.2.0` (**Precision Obsidian**) and upgraded into the **Unified Control-Plane Shell (Option B)** (`5c1fd52`, `1c5f790`, `459f764`) — a single self-contained `dashboard/public/index.html` with **zero frontend build step** and subpath-safe relative `./api/*` calls:

- **2-zone header bar:** Brand mark (`Nexly Live /live`), 4 external service status pills with `↗` indicators (`Aria2`, `Rclone`, `FileBrowser`, `Portainer`), single **`Control Center`** button (`Control` on narrow mobile, with live `#queueCountBadge` and `#quotaWarnBadge` badges), keyboard-navigable **`Theme`** menu (4 presets persisted in `localStorage['nexly-theme']`: `Obsidian Sky` / `cyan-pink`, `Violet Rose` / `purple-magenta`, `Emerald Cyan` / `matrix-green`, `Indigo Sky` / `tron-blue`), and live connection pill (`Live · 2s` / `Reconnecting…` / `Offline`). Wraps into ≤2 compact rows on mobile (`≤640px`).
- **Stale connection & Disk Space Guard banners:** `#staleBanner` displays the `Last update` timestamp and dims stale metrics (`.stale-dim`) when offline. Below `DISK_GUARD_MIN_FREE_GB` (default `2`), `#diskGuardBanner` auto-pauses Aria2 (with **Resume Anyway**) and auto-resumes with `+0.5 GB` hysteresis when `DISK_GUARD_AUTO_RESUME=true`.
- **Vitals strip:** Auto-scaled **Network Load** (`RX / TX`, `KB/s` below `1 MB/s`), **Host** card showing OS/hostname and real service health summary (`All 4 services up` / `N offline` — static fake bar removed), **CPU / Memory** `progressbar` meters, and keyboard-accessible **Disk** card (`Queue →` shortcut).
- **Real-Time Traffic chart:** Dual-series SVG chart with **separate `↓ Peak` and `↑ Peak`** (plus `Avg`), `KB/s`/`MB/s` auto-formatted Y-axis, clickable **`Down` / `Up` legend toggles**, `Area`/`Bars` mode, `60s`/`120s` history window, hover/touch crosshair, and clamped tooltip.
- **Upload Log Stream:** Real-time Socket.IO tail (200-line ring buffer, incremental DOM appends, ANSI stripping) with **5 filter chips** (`All`, `Info`, **`Sync`**, `Warn`, `Error`), **text search** (`Search log lines…`), `Pause` auto-scroll, `Copy` visible logs, and inline-confirmed `Clear` (`DELETE ./api/logs`).
- **Active Operations & Consolidated `Trackers & Maintenance` footer:** Grouped **Downloads · Aria2** and **Uploads · Rclone** with inline **`+ Add URL`**, per-task **Pause / Remove** (`gid`), indeterminate progress (`progress === -1`) in both **Active Operations** and **Tasks**, actionable empty states, loaded-vs-NewTrackon counts, live **Backup** & **Trackers** status pills with relative timestamps, and **`Enhance All`**, **`Cleanup Dead`**, **`Refresh Trackers`**, and **`Run Backup`** (companion CLI restore via `script/restore.sh`; retention controlled by `BACKUP_KEEP_DAYS`, default `14`).
- **Unified Control Center drawer (`#controlDrawer`):** Single accessible dialog (`540px` desktop / `100vw` mobile, `role="dialog"`, `aria-modal="true"`, focus trap, background `inert`, focus restore on close, `Escape` handling, ARIA `tablist` arrow-key navigation) with **5 tabs**:
  1. **`Tasks`:** Enter-key `<form>` to add HTTP(S)/FTP/magnet URIs, `Active` / `Waiting` / `Stopped` views, indeterminate progress (`progress === -1`), per-task Pause/Resume/Remove (inline confirm), and `Pause All` / `Resume All`.
  2. **`Queue`:** Failed uploads and stranded `/data` files, `Refresh`, retry all or single remote, and inline-confirmed `Delete`.
  3. **`History`:** `Last 24h` / `Last 7d` / `All Time` KPI cards, per-remote success-rate pills, status/remote filters, and inline-confirmed `Clear`.
  4. **`Cloud`:** **Cloud Quotas** summary (with `Refresh` and `>= 90%` warning badge) displayed *above* **Destinations** (toggle ON/OFF, `Test`, inline `Delete`) and the **`Add Destination`** `<form>`.
  5. **`rclone.conf`:** Raw editor with **dirty-state dot** (`#tabConfigDirtyDot`), **Unsaved changes** guard banner (`Keep Editing` / `Discard`), `[remote]` INI header validation, `.bak` backup, and atomic `0600` write.
- **Safety, accessibility & runtime:** Zero `alert()`/`confirm()`/`prompt()` dialogs (`armInlineConfirm()`), `try/finally` busy/disabled button guards, inline error states with Retry, dismissible 8s error toasts, WCAG AA contrast (`--text-dim: #90909a`), responsive `320px`–`1920px+` layout (`pointer: coarse` touch targets, `prefers-reduced-motion`). Runs on `node:22-alpine` (`USER node`, modular `dashboard/lib/{state,ops,backup}.js`) with `CORS_ORIGIN=false`, optional Basic Auth (`DASHBOARD_USER`/`DASHBOARD_PASS`, exempting `/api/health`), and Compose mounts `./aria2:/aria2-state:rw` and `./downloads:/data:rw`.

<details>
<summary><strong>Nexly Live REST API Endpoints (29 routes)</strong></summary>

| Method & Path | Purpose |
| :--- | :--- |
| `GET /api/health` | Container healthcheck (`status`, `uptime`) |
| `GET /api/top-trackers` | Top recommended BitTorrent trackers (NewTrackon, 5m cache) |
| `POST /api/add-trackers` | Append tracker URLs to a download (`gid`, `trackerUrls`) |
| `POST /api/enhance-all` | Enhance active downloads with top trackers |
| `POST /api/tracker-cleanup` | Remove dead trackers from active tasks |
| `GET /api/tracker-health` | Diffs Aria2 loaded `bt-tracker` list against NewTrackon (`?refresh=true`) |
| `GET /api/cloud/quota` | Cloud storage usage across enabled remotes (10m cache; `?refresh=true`) |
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

For standalone deployment and full environment variables, see [`dashboard/README.md`](dashboard/README.md).
</details>

---

## Architecture & Deep Dives

<details>
<summary><strong>Architecture &amp; Stack Components</strong></summary>

```text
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

All 6 services run on the isolated `aria2-net` bridge network. Only ports `80` and `443` are published by default (inbound BT/DHT `6888` TCP/UDP is commented out in `docker-compose.yml`).

| Service | Container Image | Memory Limit | Primary Purpose |
| :--- | :--- | :---: | :--- |
| **aria2-pro** | [`baba2580/aria2-pro:latest`](https://hub.docker.com/r/baba2580/aria2-pro) | `512m` | High-speed download engine + `crond` (trackers & backups) |
| **nginx-proxy** | `nginx:alpine` | `128m` | Reverse proxy, TLS termination, mTLS, AriaNg static hosting |
| **rclone** | `rclone/rclone:1.76.1` | `640m` | Multi-cloud sync engine & embedded `rclone gui` (`PUID:PGID`, `HOME=/tmp`) |
| **filebrowser** | `ghcr.io/gtsteffaniak/filebrowser:2.1.1-stable-slim` | `128m` | FileBrowser Quantum web file manager (`PUID:PGID`, baseurl `/download`) |
| **portainer** | `portainer/portainer-ce:lts` | `192m` | Container & log management UI (distroless, no `/bin/sh`) |
| **dashboard** | [`baba2580/nexly-dashboard:latest`](https://hub.docker.com/r/baba2580/nexly-dashboard) | `256m` | Nexly Live Unified Control-Plane Shell (`PUID:PGID`) |

> **Note on `rclone/rclone:1.76.1`:** `--rc-web-gui` was superseded by `rclone gui` (GUI `:5580`, RC API `:5572`). Nginx hosts it on its own subdomain (`https://rclone.<domain>/` or `http://rclone.localhost/`) and redirects `/rclone/` there with `?url=` pre-filled.
</details>

<details>
<summary><strong>Multi-Cloud Upload &amp; OAuth Guide</strong></summary>

Completed downloads are uploaded automatically to every enabled destination in `cloud-destinations.json`.

**Via Nexly Live Dashboard:**
1. Open `http://localhost/live/` (local) or `https://example.com/live/` (VPS).
2. Click **`Control Center`** in the header bar.
3. Open **`rclone.conf`**, paste your remote config (or run `docker exec -it rclone rclone config --config="/config/rclone/rclone.conf"`), and click **`Save Config`**.
4. Switch to **`Cloud`**, scroll to **`Add Destination`**, enter a Display name, pick your Rclone remote, optionally set a Folder path, and click **`Add Destination`**.
5. Under **`Destinations`** (below **Cloud Quotas**), toggle targets `ON`/`OFF`, click **`Test`**, or delete with inline confirmation.

**Via `cloud-destinations.json` (template: [`cloud-destinations.example.json`](cloud-destinations.example.json)):**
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

**OAuth setup locally** (copy generated block from `~/.config/rclone/rclone.conf` or `%APPDATA%\rclone\rclone.conf` into **`Control Center → rclone.conf`**):
- **Google Drive:** `n` → `gdrive` → `drive` → scope `1` → auto config `y`
- **OneDrive:** `n` → `onedrive` → `onedrive` → region `1` → auto config `y` → drive type `1`
- **MEGA:** `n` → `mega` → `mega` → email + password
- **Dropbox:** `n` → `dropbox` → `dropbox` → auto config `y`
</details>

<details>
<summary><strong>Configuration Reference</strong></summary>

| File Path | Tracked in Git | Secrets | Description |
| :--- | :---: | :---: | :--- |
| `.env` | No | Yes | Credentials, `PUID`/`PGID`, `TZ`, `DOMAIN`, `NGINX_CONF`, Rclone & backup tuning |
| `.env.example` | Yes | No | Environment variable template |
| `docker-compose.yml` | Yes | No | 6-service orchestration, memory limits, logging & healthchecks |
| `aria2-nginx.conf` | Yes | No | Production Cloudflare HTTPS + mTLS Nginx template |
| `aria2-nginx.local.conf` | Yes | No | Local HTTP Nginx config (`localhost` + `rclone.localhost`) |
| `aria2-nginx.active.conf` | No | No | Domain-specific Nginx config rendered by `setup.sh --cloudflare` / `--direct` |
| `aria2/aria2.conf` | No | Yes | Live Aria2 config (seeded from `aria2/aria2.conf.example`) |
| `aria2/script.conf` | Yes | No | Active cleanup settings for `delete.sh`, `clean.sh`, and `upload.sh` |
| `aria2/history.jsonl` | No | No | Transfer history ledger (JSONL, rotated at 1 MB) |
| `aria2/upload-queue.json` | No | No | Failed upload queue & retry state |
| `cloud-destinations.json` | No | No | Runtime multi-cloud target list |
| `rclone/rclone.conf` | No | Yes | Rclone remote definitions & OAuth tokens |
| `certs/` | No | Yes | `aria2.pem`, `aria2.key`, `authenticated_origin_pull_ca.pem` |
| `.htpasswd` | No | Yes | Optional HTTP Basic Auth file (non-Cloudflare deployments) |
| `filebrowser-data/` | No | Yes | FileBrowser Quantum `config.yaml` and SQLite DB |
| `filebrowser-config.yaml.example` | Yes | No | FileBrowser Quantum configuration template |
</details>

<details>
<summary><strong>Automated Features &amp; Aria2 Defaults</strong></summary>

| Task | Trigger / Schedule | Behavior |
| :--- | :--- | :--- |
| **Multi-Cloud Upload** | `on-download-complete` (`script/upload.sh`) | `flock` lock (2h cap), `15s` stability wait, skips if `.aria2` remains, RPC `.result.dir` subfolder targeting & `.torrent` cleanup, `sync/copy` (dirs) or `operations/copyfile` (files), `curl` timeouts (`10s`/`60s`/`30s`), 5 start retries (`5s`→`120s`), polls every `2s` up to `4h`, 3 upload retries (`60s`/`120s`), writes `upload-queue.json` & `history.jsonl`, rotates `upload.log` at 1 MB. Deletes local files **only** when every enabled destination succeeds. |
| **Task Stop / Error Cleanup** | `on-download-stop` (`script/delete.sh`) | Cleans `.aria2` and partial files per `aria2/script.conf` with `jq`-escaped RPC payloads and `curl` timeouts (`5s`/`10s`). |
| **Config Cloud Backup** | Daily `03:00` (`script/backup.sh`) | Redacts `rpc-secret` and strips `bt-tracker=`, verifies upload via `operations/list`, prunes snapshots older than `BACKUP_KEEP_DAYS`, caps logs at 1 MB. |
| **Config Restore** | Manual CLI (`script/restore.sh`) | Lists (`--list`) or restores `<YYYYMMDD>` (`--dry-run`, `--yes`), shows unified diffs, backs up replaced files to `*.bak`, stages `aria2.conf.sanitized`. |
| **BT Tracker Refresh** | Daily `04:00` (`script/tracker.sh`) | Fetches tracker lists (3-mirror fallback, supports `CUSTOM_TRACKER_URL`), updates `aria2.conf` and pushes live via `jq` JSON-RPC. |
| **Healthchecks** | Every `30s` (`nginx-proxy`: `60s`) | Built-in checks for `aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, and `dashboard` (`portainer:lts` is distroless). |
| **Log Rotation** | Continuous | Docker `json-file` capped at `10m` × `3` files per service. |

- **Key Aria2 defaults:** `max-concurrent-downloads=5`, `split=64`, `max-connection-per-server=32`, `disk-cache=64M`, `bt-force-encryption=true`, `seed-ratio=1.0`, `seed-time=0`, `bt-detach-seed-only=true`, `rpc-max-request-size=50M`.
- **Manual cleanup:** `docker exec aria2-pro /config/script/clean.sh "" 1 "/downloads/<file_or_folder>"`. Back up secrets (`.env`, `rclone/rclone.conf`, `certs/`, `filebrowser-data/`) separately, and avoid `docker system prune --volumes` so `portainer_data` stays intact.
</details>

<details>
<summary><strong>Maintenance &amp; Diagnostics Commands</strong></summary>

Full workflows: **[MAINTENANCE_CHEAT_SHEET.md](MAINTENANCE_CHEAT_SHEET.md)**.

```bash
# Container status & healthchecks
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

# Rclone remotes & quota (--config is required because HOME=/tmp inside the container)
docker exec rclone rclone listremotes --config="/config/rclone/rclone.conf"
docker exec rclone rclone about gdrive: --config="/config/rclone/rclone.conf"

# System health dashboard & cron logs
bash check.sh
tail -n 30 aria2/tracker.log aria2/backup.log aria2/upload.log

# List or dry-run restore config snapshots
docker exec aria2-pro /config/script/restore.sh --list
docker exec aria2-pro /config/script/restore.sh 20261222 --dry-run
```
</details>

<a id="troubleshooting"></a>
<details>
<summary><strong>Troubleshooting (common issues &amp; instant fixes)</strong></summary>

- **Portainer asks for a "setup token" on first login:** Portainer CE `lts` (`2.39.4+` / `2.43+`) prints a one-time `setup_token=` to logs on startup (regenerated on restart).
  - **Docker Desktop:** **Containers → `portainer` → Logs** → search `setup_token` → paste only the value after `setup_token=` (for `setup_token=EXAMPLE_TOKEN_VALUE_NOT_REAL`, paste `EXAMPLE_TOKEN_VALUE_NOT_REAL`).
  - **Terminal:** `docker logs portainer 2>&1 | grep setup_token` (PowerShell: `Select-String setup_token`).
  - Podman/Kubernetes commands and `--no-setup-token` overrides: **[DEPLOYMENT.md#portainer-setup-token](DEPLOYMENT.md#portainer-setup-token)**.
- **Portainer has no healthcheck / `docker exec portainer sh` fails:** Expected — `portainer/portainer-ce:lts` is distroless (no `/bin/sh`).
- **Pages don't open on `localhost`:** Run `./setup.sh --local && docker compose -f docker-compose.yml up -d --force-recreate nginx-proxy && bash check.sh`. Check spelling: `/portainer/`. Clear cached `301` redirects if needed.
- **AriaNg shows "Disconnected":** Open **Settings → RPC** → path `jsonrpc` + `RPC_SECRET` from `.env`:
  - Local: `localhost`, `HTTP`/`ws`, port `80`
  - VPS: `example.com`, `HTTPS`/`wss`, port `443`
- **Secret mismatch after setup:** Never run `cp .env.example .env` after `./setup.sh`. Match `rpc-secret=` in `aria2/aria2.conf` with `.env` and restart `aria2-pro`.
- **HTTP 400 "No required SSL certificate was sent":** Expected when hitting origin IP directly while Cloudflare AOP mTLS is active. Access via your Cloudflare-proxied domain (or run `./setup.sh --local` locally).
- **Cloudflare 522 / 526:** Confirm **Full (strict)** SSL, matching `certs/aria2.{pem,key}`, proxied DNS `A` record, and open ports `80`/`443` (VCN + `iptables`).
- **`errorCode=16: Permission denied` in Aria2:** Re-run `./setup.sh` to repair ownership and permissions.
- **FileBrowser fails healthcheck / login:** Re-run `./setup.sh` to re-seed `filebrowser-data/config.yaml` and permissions; check `docker logs filebrowser`.
- **Compose builds locally on production:** Pass `-f docker-compose.yml` to skip `docker-compose.override.yml`.
- **Rclone GUI missing under `/rclone/`:** Open `http://rclone.localhost/` (local) or `https://rclone.example.com/` (VPS).
- **Local files remain after download finishes:** Check `aria2/upload.log` and **`Control Center → Queue`** in `/live/` — safe cleanup keeps files when no remote is enabled or any upload fails.

> Full canonical troubleshooting log (including Windows/WSL2 notes): **[DEPLOYMENT.md — Part E](DEPLOYMENT.md#part-e-troubleshooting)**.
</details>

<details>
<summary><strong>Local Development &amp; Running Tests</strong></summary>

Create a git-ignored `docker-compose.override.yml` to build `aria2-pro` and `dashboard` from source:

```yaml
services:
  aria2-pro:
    build:
      context: .
      dockerfile: Dockerfile.aria2
  dashboard:
    build: ./dashboard
```

```bash
# Build & run locally
docker compose up -d --build

# Dashboard backend & Ops Suite unit tests (Node built-in runner)
npm --prefix dashboard test

# Shell script syntax checks & smoke tests
for f in setup.sh deploy.sh check.sh script/*.sh script/core test/scripts.test.sh; do bash -n "$f"; done
bash test/scripts.test.sh
```
</details>

<details>
<summary><strong>Security Architecture</strong></summary>

- **Cloudflare Access + AOP mTLS:** `nginx-proxy` enforces `ssl_verify_client on` with `certs/authenticated_origin_pull_ca.pem` in VPS Cloudflare mode.
- **TLS 1.2/1.3 & Security Headers:** Port `80` redirects to HTTPS in VPS mode; responses include `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`, and `Referrer-Policy: strict-origin-when-cross-origin`.
- **Token-Gated RPC & Optional Auth:** `/jsonrpc` enforces `RPC_SECRET`; `dashboard/server.js` fails fast on missing secrets and supports timing-safe Basic Auth (`DASHBOARD_USER`/`DASHBOARD_PASS`, exempting `/api/health`).
- **Least-Privilege Runtime & Files:** `rclone`, `filebrowser`, and `nexly-dashboard` run as `${PUID}:${PGID}`. `setup.sh` sets `750` on data/config dirs and `600` on secrets, keys, DBs, and logs.
- **Isolated Network & Zero Secrets in Git:** Only ports `80`/`443` are published; runtime secrets and data directories are git-ignored; `script/backup.sh` redacts `rpc-secret` before uploading.
</details>

<details>
<summary><strong>Project Structure</strong></summary>

```text
Aria-Ariang-Server/
├── .github/workflows/
│   └── docker-publish.yml          # Test gate, multi-arch Docker Hub CI & auto GitHub Release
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
│   ├── Dockerfile                  # node:22-alpine, USER node
│   ├── server.js                   # Express + Socket.IO backend (29 REST routes)
│   ├── lib/                        # backup.js, ops.js, state.js
│   ├── test/                       # ops.test.js, server.test.js (node --test)
│   ├── README.md                   # Docker Hub overview for baba2580/nexly-dashboard
│   └── public/index.html           # Single-file Unified Control-Plane Shell UI
├── docs/                           # Design specs & implementation plans
├── downloads/                      # Git-ignored download volume
├── filebrowser-data/               # Git-ignored FileBrowser Quantum config & SQLite DB
├── rclone/                         # Git-ignored Rclone config directory
├── script/                         # upload.sh, backup.sh, restore.sh, tracker.sh, clean.sh, delete.sh, core
├── test/scripts.test.sh            # Shell script smoke test suite
├── .env.example                    # Environment configuration template
├── aria2-nginx.conf                # Production Cloudflare HTTPS + mTLS Nginx template
├── aria2-nginx.local.conf          # Local HTTP Nginx config (localhost + rclone.localhost)
├── check.sh                        # CLI system health dashboard
├── cloud-destinations.example.json # Multi-cloud target list template
├── deploy.sh                       # Automated fresh VPS deploy script
├── docker-compose.yml              # 6-service Docker Compose stack
├── Dockerfile.aria2                # Aria2 Pro + s6 crond image definition
├── filebrowser-config.yaml.example # FileBrowser Quantum config template
├── setup.sh                        # Pre-flight init, secret gen & permission hardening
├── Aria-Ariang Server.md           # Full PRD & architecture reference
├── CHANGELOG.md                    # Release changelog
├── DEPLOYMENT.md                   # Step-by-step deployment & troubleshooting guide
├── MAINTENANCE_CHEAT_SHEET.md      # Daily ops & Git sync cheat sheet
├── LICENSE                         # MIT License
└── README.md                       # This file
```
</details>

---

## Documentation

| Document | Contents |
| :--- | :--- |
| [`DEPLOYMENT.md`](DEPLOYMENT.md) | Step-by-step local & VPS setup, Cloudflare Origin CA + mTLS, concrete examples, canonical troubleshooting |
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
