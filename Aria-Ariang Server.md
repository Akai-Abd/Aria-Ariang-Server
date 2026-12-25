<p align="center">
  <a href="https://github.com/Akai-Abd/Aria-Ariang-Server/releases/tag/v1.4.1"><img src="https://img.shields.io/badge/Release-v1.4.1-22c55e?logo=github&logoColor=white" alt="Release v1.4.1" /></a>
  <img src="https://img.shields.io/badge/PRD-v2.4.0-6366f1?logo=markdown&logoColor=white" alt="PRD v2.4.0" />
  <img src="https://img.shields.io/badge/Status-Production%20Live-16a34a" alt="Production Live" />
  <a href="README.md"><img src="https://img.shields.io/badge/Docs-README-0ea5e9?logo=markdown&logoColor=white" alt="README" /></a>
  <a href="DEPLOYMENT.md"><img src="https://img.shields.io/badge/Docs-Deployment%20Guide-0ea5e9?logo=markdown&logoColor=white" alt="Deployment Guide" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license" /></a>
</p>

<div align="center">

<table aria-label="Primary links">
<tr>
<td width="33%" align="center">
  <a href="#4-network-architecture">
    <strong>Network Architecture</strong>
  </a><br />
  <sub>Cloudflare · AOP mTLS · Nginx Routes</sub>
</td>
<td width="33%" align="center">
  <a href="#8-service-definitions">
    <strong>Services &amp; APIs</strong>
  </a><br />
  <sub>6 Containers · 29 REST Routes · Socket.IO</sub>
</td>
<td width="33%" align="center">
  <a href="#22-cicd--deployment-guide">
    <strong>CI/CD &amp; Runbook</strong>
  </a><br />
  <sub>Multi-Arch Builds · Backups · Troubleshooting</sub>
</td>
</tr>
</table>

</div>

<p align="center"><a href="#1-executive-summary">Jump to executive summary ↓</a></p>

# Aria-Ariang Server — Production Requirements Document (PRD)

```text
download -> verify -> upload -> retry-safe cleanup -> monitor -> back up -> restore
```

| Field | Value | Field | Value |
| :--- | :--- | :--- | :--- |
| **Project** | Aria-Ariang Server | **Release Tag** | `v1.4.1` (`main`) |
| **Author** | ABDURRAHMAN | **PRD Version** | `2.4.0` |
| **Created** | `2026-06-23` | **Last Updated** | `2026-12-25` |
| **License** | MIT (`2015–2026`) | **Status** | Production — Live |

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [Infrastructure & Hardware](#2-infrastructure--hardware)
3. [Operating System & Base Environment](#3-operating-system--base-environment)
4. [Network Architecture](#4-network-architecture)
5. [Domain & DNS](#5-domain--dns)
6. [SSL / TLS Certificates & Edge Auth](#6-ssl--tls-certificates--edge-auth)
7. [Docker Container Stack](#7-docker-container-stack)
8. [Service Definitions](#8-service-definitions)
   - 8.1 [Aria2 Pro — Download Engine](#81-aria2-pro--download-engine)
   - 8.2 [Nginx — Reverse Proxy](#82-nginx--reverse-proxy)
   - 8.3 [Rclone — Cloud Sync](#83-rclone--cloud-sync)
   - 8.4 [FileBrowser Quantum — File Manager](#84-filebrowser-quantum--file-manager)
   - 8.5 [Portainer — Docker Management](#85-portainer--docker-management)
   - 8.6 [Nexly Dashboard — Real-Time Monitor (`/live/`)](#86-nexly-dashboard--real-time-monitor-live)
9. [Automation & Scripts](#9-automation--scripts)
10. [Data Flow & Pipeline](#10-data-flow--pipeline)
11. [Authentication & Security](#11-authentication--security)
12. [Monitoring & Health Checks](#12-monitoring--health-checks)
13. [Backup & Disaster Recovery](#13-backup--disaster-recovery)
14. [Cron Jobs & Scheduled Tasks](#14-cron-jobs--scheduled-tasks)
15. [Configuration Files Inventory](#15-configuration-files-inventory)
16. [Environment Variables](#16-environment-variables)
17. [Port Mapping](#17-port-mapping)
18. [Volume Mounts & Data Persistence](#18-volume-mounts--data-persistence)
19. [Performance Tuning & Memory Limits](#19-performance-tuning--memory-limits)
20. [Known Issues & Limitations](#20-known-issues--limitations)
21. [Maintenance Procedures](#21-maintenance-procedures)
22. [CI/CD & Deployment Guide](#22-cicd--deployment-guide)
23. [Troubleshooting Runbook](#23-troubleshooting-runbook)
24. [Future Roadmap](#24-future-roadmap)
25. [Appendix](#25-appendix)

---

## 1. Executive Summary

**Aria-Ariang Server (Nexly Download Station)** is a self-hosted, automated download-and-cloud-sync stack running on an **Oracle Cloud Always Free** VPS. It combines:

- **High-performance downloads** via **Aria2 Pro** (HTTP/HTTPS/FTP/BitTorrent/Magnet)
- **Automated multi-cloud uploads** via **Rclone** RC API (`cloud-destinations.json`)
- **Web-based file management** via **FileBrowser Quantum** (`/download/`, YAML-configured)
- **Real-time monitoring & control** via **Nexly Live Dashboard** (`/live/`, **Precision Obsidian** `v1.2.0`, **Ops Suite** `v1.4.0`, responsive polish `v1.4.1`, **Unified Control-Plane Shell Option B** `1c5f790` / `459f764` / `5c1fd52`)
- **Rclone Web GUI** via **`rclone gui` (`1.76.1`)** hosted on a dedicated subdomain (`rclone.nexly.dpdns.org`)
- **Docker orchestration** via **Portainer** (`/portainer/`)
- **Reverse-proxied HTTPS** via **Nginx** with **wildcard Cloudflare Origin CA** + **Cloudflare Authenticated Origin Pulls (mTLS)**
- **Edge authentication** via **Cloudflare Access** (with optional app-level timing-safe HTTP Basic Auth on `/live/` via `DASHBOARD_USER`/`DASHBOARD_PASS`)
- **Automated daily config backups** (sanitized, verified, and pruned after `BACKUP_KEEP_DAYS`) with companion CLI restore (`script/restore.sh`) and BitTorrent tracker updates via s6-managed `crond` (1 MB log capping)

The stack is designed for **zero-touch operation** and **low-RAM VPS stability** (explicit container memory limits, log rotation, non-root `rclone`, `filebrowser`, and `dashboard` containers, and `rclone/rclone:1.76.1` with `--drive-upload-cutoff 1000T`).

### Key Metrics

| Metric | Value |
|:---|:---|
| Total containers | **6** (`certbot` removed; Origin CA valid through 2040) |
| Custom images | `baba2580/aria2-pro:latest`, `baba2580/nexly-dashboard:latest` (multi-arch `amd64` + `arm64`) |
| Rclone version | `rclone/rclone:1.76.1` (`rclone gui` on `:5580`, RC API on `:5572`, non-root `${PUID}:${PGID}`, upload cutoff `1000T`) |
| FileBrowser image | `ghcr.io/gtsteffaniak/filebrowser:2.1.1-stable-slim` (FileBrowser Quantum, YAML + SQLite) |
| Dashboard runtime | `node:22-alpine` (non-root `USER node`, modular `dashboard/lib/{state,ops,backup}.js`) |
| Upload destinations | Multi-cloud via `cloud-destinations.json` (managed in `/live/` **Control Center → Cloud** with live quota bars) |
| Auth model | Cloudflare Access (edge) + AOP mTLS (origin) + `RPC_SECRET` on `/jsonrpc` + optional `DASHBOARD_USER`/`DASHBOARD_PASS` Basic Auth |
| Test suites | `npm --prefix dashboard test` (`server.test.js`, `ops.test.js`) + `bash test/scripts.test.sh` (CI-gated) |
| Secrets management | Centralized `.env` (auto-generated by `setup.sh`, excluded from VCS) |
| Total memory caps | `1,856 MB` across 6 containers (tuned for 1–2 GB RAM VPS + swap) |

---

## 2. Infrastructure & Hardware

### Oracle Cloud Instance *(last recorded from live VPS; verify if resized)*

| Property | Value |
|:---|:---|
| **Cloud Provider** | Oracle Cloud Infrastructure (OCI) |
| **Tier** | Always Free |
| **Shape** | `VM.Standard.E2.1.Micro` |
| **CPU** | AMD EPYC 7551 (1 OCPU / 2 threads) |
| **RAM** | 1 GB (+ 2.0 GiB swap recommended) |
| **Boot Volume** | ~46.5 GB (ext4) |
| **Region** | `eu-zurich-1` (Zurich, Switzerland) |
| **Availability Domain** | `xoaM:EU-ZURICH-1-AD-1` |
| **Instance Display Name** | `Ariang` |
| **Last Recorded Public IP** | `144.24.251.98` *(verify current OCI public IP if instance changed)* |
| **Private Subnet** | `10.0.0.0/24` |

### Compute Constraints (Free Tier)

- Tight RAM budget on 1 GB instances — **2.0 GiB swap** is strongly recommended to avoid OOM kills during parallel downloads/uploads.
- **Egress**: 10 TB/month (Oracle Always Free).
- All containers define explicit `mem_limit` ceilings and JSON log rotation (`10m` × `3` files).

---

## 3. Operating System & Base Environment

| Property | Value |
|:---|:---|
| **OS** | Ubuntu 24.04 LTS (Noble Numbat) |
| **Architectures Supported** | `linux/amd64`, `linux/arm64` |
| **Shell** | `bash` |
| **Docker** | Docker Engine + Compose v2 plugin |
| **System User** | `ubuntu` (UID 1000) |
| **Volume Owner (`PUID`/`PGID`)** | Configurable in `.env` (Compose default `1000:1000`; `.env.example` `1001:1001`; `setup.sh` sets caller UID/GID on fresh `.env`) |
| **Project Directory** | `~/Aria-Ariang-Server` *(standard for `deploy.sh` & current VPS)* |

### System Packages Required

Installed by `deploy.sh`:
- `git`, `curl`, `jq`, `apache2-utils`, `iptables-persistent`
- Docker Engine (`https://get.docker.com`) with Compose v2 plugin
- `openssl` (optional; `setup.sh` falls back to `/dev/urandom` for secret generation)

---

## 4. Network Architecture

```text
User Browser / API Client
        │
        ▼
Cloudflare Edge (DNS Proxy, DDoS, SSL/TLS, Cloudflare Access)
   ├── /jsonrpc → Access Bypass app (secured by Aria2 RPC_SECRET)
   └── All UI routes → Cloudflare Access login
        │
        │ HTTPS + Authenticated Origin Pulls (mTLS client cert)
        ▼
Oracle Cloud VCN Security List (TCP 80, 443)
        │
        ▼
Host iptables (ACCEPT TCP 80, 443)
        │
        ▼
Docker Bridge Network: aria2-net
   ├── nginx-proxy (:80, :443)
   │     ├── nexly.dpdns.org
   │     │     ├── /              → AriaNg static UI (/usr/share/nginx/html)
   │     │     ├── /jsonrpc       → http://aria2-pro:6800/jsonrpc
   │     │     ├── /download/     → http://filebrowser:80
   │     │     ├── /portainer/    → http://portainer:9000/
   │     │     ├── /locales/      → http://portainer:9000/locales/
   │     │     ├── /rclone/       → 301 https://rclone.nexly.dpdns.org/login?url=...
   │     │     ├── /live/         → http://nexly-dashboard:3000/
   │     │     └── /socket.io/    → http://nexly-dashboard:3000/socket.io/
   │     └── rclone.nexly.dpdns.org
   │           ├── /              → 302 /login?url=https%3A%2F%2Frclone.nexly.dpdns.org%2Frclone-api
   │           ├── /login         → http://rclone:5580 (adds ?url= if missing)
   │           ├── /rclone-api/   → http://rclone:5572/
   │           └── /              → http://rclone:5580 (GUI SPA)
   ├── aria2-pro (:6800 internal RPC, optional :6888 TCP/UDP commented out)
   ├── rclone (:5580 internal GUI, :5572 internal RC API)
   ├── filebrowser (:80 internal — FileBrowser Quantum)
   ├── portainer (:9000 internal)
   └── nexly-dashboard (:3000 internal)
```

### Docker Network

| Property | Value |
|:---|:---|
| Name | `aria2-net` |
| Driver | `bridge` |

### Firewall Rules

| Port | Protocol | Purpose |
|:---|:---|:---|
| `80` | TCP | HTTP → HTTPS `301` redirect |
| `443` | TCP | HTTPS (Nginx + Origin CA + AOP mTLS) |
| `6888` | TCP/UDP | Optional inbound BitTorrent/DHT (commented out in `docker-compose.yml`) |

> Only ports `80` and `443` are published on the host. No backend service ports are exposed publicly.

---

## 5. Domain & DNS

| Property | Value |
|:---|:---|
| **Primary domain** | `nexly.dpdns.org` |
| **Rclone GUI subdomain** | `rclone.nexly.dpdns.org` |
| **DNS provider** | Cloudflare (Proxied / orange cloud) |
| **SSL/TLS mode** | Full (Strict) |
| **Authenticated Origin Pulls** | Enabled (blocks direct-to-origin IP bypass) |
| **Always Use HTTPS / Auto Rewrites** | Enabled |
| **Minimum TLS version** | TLSv1.2 (`TLSv1.2 TLSv1.3` enforced in Nginx) |

---

## 6. SSL / TLS Certificates & Edge Auth

| File | Location | Purpose | Validity |
|:---|:---|:---|:---|
| Origin CA Cert | `certs/aria2.pem` | Wildcard Cloudflare Origin CA cert (`nexly.dpdns.org`, `*.nexly.dpdns.org`) | Jan 4, 2026 → Dec 31, 2040 |
| Origin CA Key | `certs/aria2.key` | 2048-bit RSA private key | — |
| AOP Client CA | `certs/authenticated_origin_pull_ca.pem` | Verifies requests originate from Cloudflare (`CN=origin-pull.cloudflare.net`) | Oct 10, 2019 → Nov 1, 2029 |

- **Certbot removed**: No Let's Encrypt container or ACME webroot is used in `docker-compose.yml`.
- **Direct-IP rejection**: `ssl_verify_client on;` rejects direct requests to the VPS IP with HTTP `400 No required SSL certificate was sent`.
- **`.htpasswd`**: Mount is commented out in `docker-compose.yml` by default; `setup.sh` only generates `.htpasswd` if `auth_basic_user_file` is enabled in `aria2-nginx.conf` (non-Cloudflare deployments). Production relies on **Cloudflare Access** + **AOP mTLS**.
- **Auto-fetch AOP CA**: `setup.sh` automatically downloads `certs/authenticated_origin_pull_ca.pem` (and verifies it with `openssl x509`) when missing and enabled in `aria2-nginx.conf`.

---

## 7. Docker Container Stack

### Overview — `docker-compose.yml`

**6 services** (all use `restart: unless-stopped` and shared `json-file` logging `max-size: 10m`, `max-file: 3`):

| # | Service | Container | Image | Memory Limit | Healthcheck |
|:-:|:---|:---|:---|:---:|:---|
| 1 | `aria2-pro` | `aria2-pro` | `baba2580/aria2-pro:latest` | `512m` | `aria2.getVersion` RPC (30s) |
| 2 | `nginx-proxy` | `nginx-proxy` | `nginx:alpine` | `128m` | `nginx -t` (60s) |
| 3 | `rclone` | `rclone` | `rclone/rclone:1.76.1` | `640m` | `rclone rc core/version` (30s, `start_period: 15s`) |
| 4 | `filebrowser` | `filebrowser` | `ghcr.io/gtsteffaniak/filebrowser:2.1.1-stable-slim` | `128m` | `curl -fsS http://localhost:80/download/health` (30s, `start_period: 15s`) |
| 5 | `portainer` | `portainer` | `portainer/portainer-ce:lts` | `192m` | None (distroless image has no `/bin/sh`) |
| 6 | `dashboard` | `nexly-dashboard` | `baba2580/nexly-dashboard:latest` | `256m` | `wget http://localhost:3000/api/health` (30s) |

> **Dev override**: `docker-compose.override.yml` (git-ignored) restores local `build:` directives for `aria2-pro` and `dashboard`. Remove or rename it on production servers so Compose pulls Docker Hub images.

### Named Volumes

| Volume | Used By | Purpose |
|:---|:---|:---|
| `portainer_data` | `portainer` | Persistent Portainer state |

---

## 8. Service Definitions

### 8.1 Aria2 Pro — Download Engine

| Property | Value |
|:---|:---|
| **Image** | `baba2580/aria2-pro:latest` (built from `Dockerfile.aria2`) |
| **Base Image** | `p3terx/aria2-pro` |
| **Internal Ports** | `6800` (JSON-RPC); `6888` TCP/UDP optional |
| **Cron** | Runs `crond -f` as an **s6 service** (`/etc/services.d/crond/run`) |
| **Docker Socket** | **Not mounted** (legacy `docker-cli` and socket mount removed; uploads use Rclone RC API) |
| **Env Vars** | `RPC_SECRET`, `PUID`, `PGID`, `TZ`, `RCLONE_RC_URL`, `RCLONE_USER`, `RCLONE_PASS`, `BACKUP_DEST`, `BACKUP_KEEP_DAYS` |

<details>
<summary><strong><code>Dockerfile.aria2</code></strong></summary>

```dockerfile
FROM p3terx/aria2-pro
# Auto-update BT trackers daily at 4 AM and backup configs at 3 AM (cap logs at 1 MB)
RUN printf '%s\n' \
    '0 4 * * * ([ ! -f /config/tracker.log ] || [ "$(wc -c < /config/tracker.log)" -le 1048576 ] || (tail -n 500 /config/tracker.log > /config/tracker.log.tmp && mv /config/tracker.log.tmp /config/tracker.log)); /config/script/tracker.sh /config/aria2.conf RPC >> /config/tracker.log 2>&1' \
    '0 3 * * * ([ ! -f /config/backup.log ] || [ "$(wc -c < /config/backup.log)" -le 1048576 ] || (tail -n 500 /config/backup.log > /config/backup.log.tmp && mv /config/backup.log.tmp /config/backup.log)); /config/script/backup.sh >> /config/backup.log 2>&1' \
    > /etc/crontabs/root
# Start crond as an s6 service so it runs alongside aria2c
RUN mkdir -p /etc/services.d/crond && \
    printf '#!/usr/bin/with-contenv sh\nexec crond -f\n' > /etc/services.d/crond/run && \
    chmod +x /etc/services.d/crond/run
```

</details>

#### Volume Mounts

| Host Path | Container Path | Mode |
|:---|:---|:---|
| `./aria2` | `/config` | `rw` |
| `./script` | `/config/script` | `rw` |
| `./downloads` | `/downloads` | `rw` |
| `./cloud-destinations.json` | `/config/cloud-destinations.json` | `ro` |

---

### 8.2 Nginx — Reverse Proxy

| Property | Value |
|:---|:---|
| **Image** | `nginx:alpine` |
| **Container** | `nginx-proxy` |
| **Ports** | `80:80`, `443:443` |
| **Config** | `${NGINX_CONF:-./aria2-nginx.conf}` (mounted `:ro`: `aria2-nginx.local.conf` for local HTTP, git-ignored `aria2-nginx.active.conf` for `--cloudflare`/`--direct`, or legacy `aria2-nginx.conf`) |
| **Dependencies** | Waits for `aria2-pro`, `rclone`, `filebrowser`, and `dashboard` to report `service_healthy` |

#### Routing Table (`aria2-nginx.conf`)

| Location | Behavior / Upstream | Auth Model |
|:---|:---|:---|
| `HTTP :80 /` | `301 https://$host$request_uri` (covers `nexly.dpdns.org` & `rclone.nexly.dpdns.org`) | Redirect |
| `/` | AriaNg static files (`/usr/share/nginx/html`) | Cloudflare Access + AOP mTLS |
| `~* ^/(js\|css\|fonts)/.*\.(js\|css\|woff2?\|ttf\|svg\|png\|ico)$` | AriaNg static cache (`30d`, `immutable`) — scoped so subpath apps are never hijacked | Cloudflare Access + AOP mTLS |
| `/jsonrpc` | `http://aria2-pro:6800/jsonrpc` (WebSocket enabled) | Access Bypass + Aria2 `RPC_SECRET` |
| `= /download` → `/download/` | `http://filebrowser:80` (unbuffered streaming uploads) | Cloudflare Access + AOP mTLS |
| `= /portainer` → `/portainer/` | `http://portainer:9000/` (WebSocket enabled) | Cloudflare Access + AOP mTLS |
| `/locales/` | `http://portainer:9000/locales/` (Portainer i18next root fallback) | Cloudflare Access + AOP mTLS |
| `= /rclone` / `^~ /rclone/` | `301 https://rclone.nexly.dpdns.org/login?url=https%3A%2F%2Frclone.nexly.dpdns.org%2Frclone-api` | Redirect |
| `= /live` → `/live/` | `http://nexly-dashboard:3000/` (WebSocket enabled) | Cloudflare Access + AOP mTLS |
| `/socket.io/` | `http://nexly-dashboard:3000/socket.io/` (WebSocket upgrade) | Cloudflare Access + AOP mTLS |
| `rclone.nexly.dpdns.org` `= /` | `302 /login?url=https%3A%2F%2Frclone.nexly.dpdns.org%2Frclone-api` | Cloudflare Access + AOP mTLS |
| `rclone.nexly.dpdns.org` `= /login` | `http://rclone:5580` (redirects to add `?url=` if omitted) | Cloudflare Access + AOP mTLS |
| `rclone.nexly.dpdns.org` `^~ /rclone-api/` | `http://rclone:5572/` (WebSocket enabled) | Cloudflare Access + AOP mTLS + Rclone RC |
| `rclone.nexly.dpdns.org` `/` | `http://rclone:5580` (GUI SPA, root path required by `createBrowserRouter`) | Cloudflare Access + AOP mTLS |

#### Global Nginx Features

- **TLS**: `TLSv1.2 TLSv1.3`, Origin CA cert + `ssl_verify_client on` (AOP mTLS)
- **Security Headers**: `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`, `Referrer-Policy: strict-origin-when-cross-origin` (repeated inside AriaNg static cache block so Nginx does not drop them; proxy blocks forward `X-Forwarded-Proto $scheme`)
- **Large Uploads**: `client_max_body_size 10G`, `proxy_send_timeout 3600s`, `proxy_read_timeout 3600s`
- **Compression**: `gzip on` (`min_length 1024`)

---

### 8.3 Rclone — Cloud Sync

| Property | Value |
|:---|:---|
| **Image** | `rclone/rclone:1.76.1` *(uses `rclone gui` v1.2.3, which superseded removed `--rc-web-gui`)* |
| **Container** | `rclone` |
| **User** | `${PUID:-1000}:${PGID:-1000}` (`HOME=/tmp`) |
| **Internal Ports** | `5580` (Web GUI SPA), `5572` (RC API) |
| **Memory Limit** | `640m` |
| **Auth** | `RCLONE_RC_USER` / `RCLONE_RC_PASS` from `.env` |

#### Command Flags (tuned for low-RAM VPS, overridable via `.env`)

- `gui --config /config/rclone/rclone.conf --no-open-browser --addr :5580 --api-addr :5572 --rc-serve`
- `--timeout 10m --contimeout 10m --low-level-retries 10`
- `--drive-chunk-size ${RCLONE_DRIVE_CHUNK_SIZE:-32M}`
- `--drive-upload-cutoff ${RCLONE_DRIVE_UPLOAD_CUTOFF:-1000T}`
- `--transfers ${RCLONE_TRANSFERS:-2}`
- `--buffer-size ${RCLONE_BUFFER_SIZE:-16M}`
- `--checkers ${RCLONE_CHECKERS:-4}`

#### Volume Mounts

| Host Path | Container Path | Mode |
|:---|:---|:---|
| `./rclone` | `/config/rclone` | `rw` |
| `./downloads` | `/downloads` | `rw` |

---

### 8.4 FileBrowser Quantum — File Manager

| Property | Value |
|:---|:---|
| **Image** | `ghcr.io/gtsteffaniak/filebrowser:2.1.1-stable-slim` |
| **Container** | `filebrowser` |
| **User** | `${PUID:-1000}:${PGID:-1000}` |
| **Config Env** | `FILEBROWSER_CONFIG=/home/filebrowser/data/config.yaml` |
| **Base URL** | `/download` (configured in `config.yaml`) |
| **Memory Limit** | `128m` |
| **Healthcheck** | `curl -fsS http://localhost:80/download/health >/dev/null \|\| exit 1` (`30s`, `start_period: 15s`) |

<details>
<summary><strong><code>filebrowser-config.yaml.example</code> (seeded to <code>filebrowser-data/config.yaml</code> by <code>setup.sh</code>)</strong></summary>

```yaml
http:
  port: 80
  baseURL: "/download"
  trustProxyHeaders: true
  trustedProxies:
    - "172.16.0.0/12"
    - "10.0.0.0/8"
    - "192.168.0.0/16"

server:
  cacheDir: "/home/filebrowser/data/tmp"
  database:
    path: "/home/filebrowser/data/filebrowser.sqlite"
  sources:
    - path: "/srv"
      name: "Downloads"
      config:
        defaultEnabled: true

auth:
  methods:
    password:
      enabled: true
      adminUsername: "admin"
      minLength: 10
      signup: false
```

</details>

*(Legacy `settings.json` and `filebrowser.db` have been removed/deprecated; `settings.json` was deleted in `ed68bd9`.)*

#### Volume Mounts

| Host Path | Container Path | Mode |
|:---|:---|:---|
| `./filebrowser-data` | `/home/filebrowser/data` | `rw` |
| `./downloads` | `/srv` | `rw` |

---

### 8.5 Portainer — Docker Management

| Property | Value |
|:---|:---|
| **Image** | `portainer/portainer-ce:lts` |
| **Container** | `portainer` |
| **Command** | `-H unix:///var/run/docker.sock -b /portainer/` |
| **Memory Limit** | `192m` |
| **i18n Note** | Nginx proxies `/locales/` → `portainer:9000/locales/` because Portainer's i18next omits `loadPath` |

#### Volume Mounts

| Host Path | Container Path |
|:---|:---|
| `/var/run/docker.sock` | `/var/run/docker.sock` |
| `portainer_data` (volume) | `/data` |

---

### 8.6 Nexly Dashboard — Real-Time Monitor (`/live/`)

| Property | Value |
|:---|:---|
| **Image** | `baba2580/nexly-dashboard:latest` (`node:22-alpine`, non-root `USER node`) |
| **Container** | `nexly-dashboard` |
| **User** | `${PUID:-1000}:${PGID:-1000}` |
| **Internal Port** | `3000` |
| **Memory Limit** | `256m` |
| **Frontend** | Single-file `dashboard/public/index.html` (**Precision Obsidian** UI + **Ops Suite**, `v1.4.1`) |
| **Backend** | `dashboard/server.js` (Express + Socket.IO + Axios) + modular `dashboard/lib/{state,ops,backup}.js` |

#### Dependencies (`dashboard/package.json`)

- `express ^4.18.2`
- `socket.io ^4.7.2`
- `axios ^1.6.0`
- `cors ^2.8.5`

#### Frontend Features (Unified Control-Plane Shell — Option B)

- **Visual System**: `#09090b` canvas, `#111114` elevated panels, `1px` hairline borders, `Inter` + `JetBrains Mono` with `tabular-nums`, WCAG AA contrast (`--text-dim: #90909a`), skeleton loading states, natural vertical scroll, responsive layout (`320px`–`1920px+`, ≤2 compact header rows on `≤640px`, `pointer: coarse` touch sizing), `prefers-reduced-motion`.
- **2-Zone Header & Themes**: External service status pills (`Aria2`, `Rclone`, `FileBrowser`, `Portainer` with `↗`), single **`Control Center`** trigger (`Control` on narrow mobile, with live `#queueCountBadge` & `#quotaWarnBadge`), keyboard-navigable **Theme** menu (`localStorage['nexly-theme']`: *Obsidian Sky* / `cyan-pink`, *Violet Rose* / `purple-magenta`, *Emerald Cyan* / `matrix-green`, *Indigo Sky* / `tron-blue`), and live connection badge (`Live · 2s` / `Reconnecting…` / `Offline`).
- **Stale Connection & Disk Space Guard Banners**: `#staleBanner` shows `Last update` and dims stale metrics (`.stale-dim`) when offline; `#diskGuardBanner` auto-pauses Aria2 below `DISK_GUARD_MIN_FREE_GB` (default `2`) with **Resume Anyway** and `+0.5 GB` hysteresis auto-resume when `DISK_GUARD_AUTO_RESUME=true`.
- **Vitals Strip**: Auto-scaled `RX / TX` throughput (`KB/s`/`MB/s`), **Host** card with real service health summary (`All 4 services up` / `N offline` — static bar removed), CPU/Memory `progressbar` meters, and keyboard-accessible **Disk** card (`Queue →` shortcut).
- **Dual-Series SVG Traffic Chart**: Separate `↓ Peak` and `↑ Peak` (plus `Avg`), `KB/s`/`MB/s` auto-formatted Y-axis, clickable `Down`/`Up` legend toggles, `Area` / `Bars` toggle, `60s` / `120s` history window, hover/touch crosshair + clamped tooltip.
- **Active Operations & Consolidated `Trackers & Maintenance` Footer**: Grouped *Downloads · Aria2* and *Uploads · Rclone* with inline **`+ Add URL`**, per-task **Pause/Remove** (`gid`), indeterminate animated bar (`progress === -1`) in both **Active Operations** and **Tasks**, plus a consolidated footer showing loaded-vs-NewTrackon counts, Backup & Trackers status pills with relative timestamps, and **`Enhance All`**, **`Cleanup Dead`**, **`Refresh Trackers`**, and **`Run Backup`**.
- **Upload Log Stream**: ANSI stripping, level classification, **5 filter chips** (`All`/`Info`/`Sync`/`Warn`/`Error`), **text search** (`#logSearchInput`), incremental single-line DOM appends, `Pause`/`Resume (+N)`, `Copy`, inline-confirmed `Clear`, 200-line ring buffer, reconnect-safe `logs:init`.
- **Unified Control Center Slide-Over Drawer (`#controlDrawer`)**: Single `role="dialog"` (`aria-modal="true"`, focus trap, background `inert`, focus restore on close, `Escape` handling, ARIA `tablist` arrow-key navigation) with **5 tabs**:
  - `Tasks`: Enter-key `<form>` add URL/magnet, `Active`/`Waiting`/`Stopped`, indeterminate progress, Pause/Resume/Remove (inline confirm), `Pause All`/`Resume All`.
  - `Queue`: Failed uploads + stranded `/data` files, `Refresh`, retry all / single remote, inline-confirmed `Delete`.
  - `History`: `Last 24h`/`Last 7d`/`All Time` KPIs, per-remote success rate, status/remote filters, inline-confirmed `Clear`.
  - `Cloud`: **Cloud Quotas** summary (`>= 90%` warning) *above* **Destinations** (ON/OFF toggle, `Test`, inline `Delete`) and **`Add Destination`** `<form>`.
  - `rclone.conf`: Live editor with dirty-state dot (`#tabConfigDirtyDot`), unsaved-changes guard (`Keep Editing` / `Discard`), `[remote]` validation, `.bak` backup, and atomic `0600` write.
- **Resilience & Security**: Zero `alert()`/`confirm()`/`prompt()` dialogs (`armInlineConfirm()`), `try/finally` busy/disabled button guards, inline error states with Retry, dismissible 8s error toasts, safe `readJsonSafe()`, XSS escaping via `escapeHtml()` / `textContent`, relative `./api/*` paths for `/live/` subpath safety.

<details>
<summary><strong>Backend API Endpoints (<code>dashboard/server.js</code> — 29 routes)</strong></summary>

| Method | Endpoint | Description |
|:---|:---|:---|
| `GET` | `/api/health` | Docker healthcheck (`{ status: 'ok', uptime }`, exempt from Basic Auth) |
| `GET` | `/api/logs` | Last 50 sanitized lines from `upload.log` |
| `DELETE` | `/api/logs` | Truncates `upload.log`, resets watcher offset, emits `logs:cleared` |
| `GET` | `/api/top-trackers` | Top 15 recommended trackers from NewTrackon |
| `POST` | `/api/add-trackers` | Add tracker URLs to a download (`gid` optional) |
| `POST` | `/api/enhance-all` | Inject top 10 stable trackers into all active Aria2 downloads |
| `POST` | `/api/tracker-cleanup` | Remove dead trackers from active downloads |
| `GET` | `/api/tracker-health` | Diffs Aria2 loaded `bt-tracker` list against NewTrackon (`?refresh=true` bypasses 5-min cache) |
| `GET` | `/api/cloud/quota` | Cloud storage usage across enabled remotes via `operations/about` (10 min cache; `?refresh=true`) |
| `GET` | `/api/disk-guard` | Disk space guard status and auto-pause state |
| `GET` | `/api/uploads/queue` | List failed queued uploads and stranded `/downloads` files |
| `POST` | `/api/uploads/retry` | Retry a queued/stranded item via Rclone RC (`relPath`, optional `destinationId`) |
| `DELETE` | `/api/uploads/stranded` | Safely remove a stranded file/dir & queue entry (path traversal + symlink protected) |
| `GET` | `/api/history` | Transfer history ledger with 24h/7d/all-time totals and per-remote stats |
| `DELETE` | `/api/history` | Clear transfer history ledger (`history.jsonl`) |
| `GET` | `/api/tasks` | List Aria2 `active`, `waiting`, and `stopped` tasks |
| `POST` | `/api/tasks/add` | Add an HTTP(S)/FTP/magnet URI to Aria2 |
| `POST` | `/api/tasks/:action` | `pause`, `unpause`, `remove`, `remove-result`, `pause-all`, `unpause-all` |
| `GET` | `/api/maintenance/status` | Last-run backup & tracker log status and `backupKeepDays` |
| `POST` | `/api/maintenance/backup` | Trigger sanitized config backup via Rclone RC + snapshot pruning |
| `POST` | `/api/maintenance/trackers` | Fetch NewTrackon stable trackers and update Aria2 live |
| `GET` | `/api/cloud/destinations` | List destinations from `cloud-destinations.json` |
| `POST` | `/api/cloud/destinations` | Add destination (`name`, `remote`, optional `path`, `icon`) |
| `PUT` | `/api/cloud/destinations/:id` | Update whitelisted fields (`name`, `remote`, `path`, `enabled`, `icon`) |
| `DELETE` | `/api/cloud/destinations/:id` | Delete destination |
| `GET` | `/api/cloud/remotes` | Merge remotes parsed from `rclone.conf` and `config/listremotes` |
| `POST` | `/api/cloud/test` | Test remote path via `operations/list` |
| `GET` | `/api/cloud/rclone-config` | Read raw `rclone.conf` |
| `POST` | `/api/cloud/rclone-config` | Validate INI header, create `.bak`, write mode `0600` temp file, atomic rename |

</details>

#### Socket.IO Events

| Event | Direction | Description |
|:---|:---|:---|
| `update` | Server → Client | Emitted every 2s (skipped when no clients connected, guarded against overlap; includes `diskGuard`) |
| `logs:init` | Server → Client | Initial last 50 lines sent on connection |
| `log` | Server → Client | Live tailed line via `fs.watchFile` (1s interval) |
| `logs:cleared` | Server → Client | Broadcast after `DELETE /api/logs` |

#### Volume Mounts

| Host Path | Container Path | Mode |
|:---|:---|:---|
| `/proc` | `/host/proc` | `ro` |
| `/etc/os-release` | `/host/etc/os-release` | `ro` |
| `/etc/hostname` | `/host/etc/hostname` | `ro` |
| `./aria2/upload.log` | `/logs/upload.log` | `rw` |
| `./aria2` | `/aria2-state` | `rw` |
| `./downloads` | `/data` | `rw` |
| `./cloud-destinations.json` | `/config/cloud-destinations.json` | `rw` |
| `./rclone` | `/config/rclone` | `rw` |

#### Environment Variables

`ARIA2_URL`, `ARIA2_SECRET` *(required)*, `RCLONE_URL`, `RCLONE_USER` *(required)*, `RCLONE_PASS` *(required)*, `FILEBROWSER_URL`, `PORTAINER_URL`, `DASHBOARD_USER` / `DASHBOARD_PASS` *(optional Basic Auth)*, `CORS_ORIGIN` *(optional, defaults to `false`)*, `LOG_FILE`, `CLOUD_DEST_FILE`, `RCLONE_CONF_FILE`, `DISK_PATH`, `RCLONE_DOWNLOADS_ROOT`, `ARIA2_STATE_DIR`, `UPLOAD_QUEUE_FILE`, `HISTORY_FILE`, `BACKUP_LOG_FILE`, `TRACKER_LOG_FILE`, `DISK_GUARD_MIN_FREE_GB` *(default `2`)*, `DISK_GUARD_AUTO_RESUME` *(default `true`)*, `BACKUP_DEST`, `BACKUP_KEEP_DAYS` *(default `14`)*, `NEWTRACKON_URL`. Server exits immediately on startup if required secrets are missing.

---

## 9. Automation & Scripts

| Script | Purpose |
|:---|:---|
| `deploy.sh` | Turnkey fresh VPS setup: packages (`git`, `curl`, `jq`, `apache2-utils`, `iptables-persistent`), iptables 80/443, Docker install, repo clone/pull, mode-aware `setup.sh` (`--local` when `DOMAIN=localhost`, `--mode ${SETUP_MODE:-cloudflare} --domain "$DOMAIN"` otherwise), `docker compose -f docker-compose.yml pull && up -d --remove-orphans` |
| `setup.sh` | Mode-aware pre-flight init (`--local`, `--cloudflare`, `--direct`, `--domain`, or interactive prompt defaulting to `local`): creates dirs & bind-mount files, generates strong random `.env` secrets (`openssl rand -hex 16`), configures `NGINX_CONF` (`aria2-nginx.local.conf` for zero-TLS `http://localhost` + `http://rclone.localhost`, or git-ignored `aria2-nginx.active.conf` leaving `aria2-nginx.conf` untouched), preserves legacy production `.env` on re-run, seeds `aria2/aria2.conf` (and warns if `.env` `RPC_SECRET` drifts), conditionally generates `.htpasswd`, creates SAN self-signed cert only for TLS modes, auto-fetches Cloudflare AOP CA only when enabled, seeds `filebrowser-data/config.yaml`, uses non-blocking `sudo -n` when non-interactive, and prints ready-to-open URLs |
| `check.sh` | CLI health dashboard (parses `.env` safely without `source`, uses `df -Ph`, passes Rclone creds via `docker exec -e`) checking 7 sections: BT trackers, disk usage (`downloads/`), all 6 expected containers, Rclone transfer queue (`core/stats`), first enabled cloud remote capacity (`rclone about --json`), active Nginx mode / localhost route reachability (warns if `DOMAIN=localhost` still points at HTTPS/mTLS or `nexly.dpdns.org`), and last 3 lines of `upload.log` |
| `script/upload.sh` | Aria2 `on-download-complete` hook: copytruncate 1 MB log rotation (`.1`/`.2`/`.3`), `flock` mutex (`7200s` max wait), `*.aria2` control-file check, resolves target subfolders via Aria2 RPC `.result.dir` (refusing to delete multi-file folders if unavailable) and `.torrent` metadata via JSON-RPC (`resolve_torrent_file`, honoring `delete-dot-torrent` in `script.conf`), reads enabled destinations from `cloud-destinations.json`, uses **`operations/copyfile`** (single file) or **`sync/copy`** (directory) via Rclone RC API (`_async: true`) with `curl` timeouts (`10s`/`60s`/`30s`), start retries `5` (`5s→120s`), poll every `2s` (max `4h`, abort after `5` consecutive failures), upload retries `3` (`attempt * 60s`). Records failed uploads in `aria2/upload-queue.json` (clearing on success) and appends JSONL stats to `aria2/history.jsonl` (rotated at 1 MB). Removes local files (and `.torrent` metadata) **only** if `ALL_SUCCESS=true` across every destination |
| `script/backup.sh` | Daily 03:00 config backup via Rclone RC API `/sync/copy` to `BACKUP_DEST` or first enabled remote `:Aria2Backups/<YYYYMMDD>`. Redacts `rpc-secret=` and strips `bt-tracker=`, `chown`s staging dir to `PUID:PGID` for non-root `rclone`, verifies uploaded files via `operations/list`, and prunes `YYYYMMDD` snapshots older than `BACKUP_KEEP_DAYS` (default `14`) via `operations/purge` |
| `script/restore.sh` | CLI snapshot restore tool (`--list`, `<YYYYMMDD>`, `--dry-run`, `--yes`): pulls snapshots via Rclone RC API, prints unified diffs, backs up overwritten files to `*.bak`, restores `script.conf`, `cloud-destinations.json`, and scripts with proper modes, and stages `aria2.conf.sanitized` for manual review |
| `script/tracker.sh` | v3.2 hardened tracker updater (`jq` RPC payload escaping, IPv6 filter when `disable-ipv6=true`), runs daily at 04:00 |
| `script/delete.sh` | Aria2 `on-download-stop` cleanup hook (`jq`-escaped RPC payload with fallback, `curl` timeouts `5s`/`10s`; reads `aria2/script.conf` via `script/core`) |
| `script/clean.sh` | Post-download cleanup helper (reads `aria2/script.conf` via `script/core`) |
| `script/core` | Shared bash utility library (RPC helpers with timeouts, `script.conf` loader, `find -print0` + `grep -Fqi` in `DELETE_TORRENT_FILES`) |
| `aria2/script.conf` | Trimmed to active settings only (`delete-on-removed`, `delete-on-error`, `delete-on-unknown`, `delete-dot-aria2`, `delete-dot-torrent`, `delete-empty-dir`). Destinations live in `cloud-destinations.json` |
| `test/scripts.test.sh` | Shell script smoke test suite (684 lines) executed in CI before image builds |

---

## 10. Data Flow & Pipeline

```text
1. Download submitted (AriaNg / JSON-RPC / magnet / torrent)
        ↓
2. Aria2 downloads to /downloads/
        ↓
3. on-download-complete → /config/script/upload.sh
   ├── Rotate upload.log (copytruncate at 1 MB)
   ├── Acquire flock on /config/upload.lock
   ├── Verify auth env vars, target existence, and torrent completion
   ├── Resolve target dir (.result.dir) & .torrent metadata via Aria2 JSON-RPC
   ├── Read enabled destinations from /config/cloud-destinations.json
   ├── Submit transfer jobs to Rclone RC API (http://rclone:5572) & poll with curl timeouts + retries
   └── Append transfer record to /config/history.jsonl; record failures in /config/upload-queue.json
        ↓
4. Live dashboard (/live/) streams progress via Socket.IO (2s) & upload.log (1s)
   └── Disk Space Guard monitors DISK_PATH; auto-pauses Aria2 below threshold (+0.5 GB hysteresis resume)
        ↓
5. On verified success across destinations, clear queue entry & cleanup local files/.torrent metadata (keep files on failure)
```

---

## 11. Authentication & Security

- **Edge Auth**: **Cloudflare Access** protects `nexly.dpdns.org` (`/`, `/download/`, `/portainer/`, `/live/`, `/socket.io/`) and `rclone.nexly.dpdns.org` (`/`, `/login`, `/rclone-api/`).
- **Origin Protection**: **Cloudflare Authenticated Origin Pulls (mTLS)** (`ssl_verify_client on;`) blocks direct-to-origin HTTP/HTTPS bypass attempts. Security headers are repeated in AriaNg's static cache block, and proxy blocks forward `X-Forwarded-Proto $scheme`.
- **RPC Endpoint**: `/jsonrpc` uses a Cloudflare Access Bypass rule and enforces Aria2 `RPC_SECRET`.
- **Least Privilege**:
  - `rclone`, `filebrowser`, and `dashboard` run as non-root `${PUID}:${PGID}` (`dashboard` image uses `USER node`, fail-fast secret validation, `CORS_ORIGIN` default `false`, `express.json({ limit: '1mb' })`, atomic `0600` writes to `rclone.conf`, strict path traversal & symlink checks in `DELETE /api/uploads/stranded`).
  - Optional app-level HTTP Basic Auth on `dashboard` (`DASHBOARD_USER`/`DASHBOARD_PASS`) uses `crypto.timingSafeEqual` for HTTP and Socket.IO handshakes (exempting `/api/health`).
  - `aria2-pro` no longer mounts `/var/run/docker.sock`.
  - `script/backup.sh` sanitizes `rpc-secret` and strips `bt-tracker=` before cloud upload.
  - `setup.sh` generates unique 32-hex-char secrets via `openssl rand -hex 16` on fresh installs and rejects `changeme` defaults.
  - `dashboard/public/index.html` escapes all untrusted strings (`escapeHtml` / `textContent`).
- **Credentials Reference** *(never store literal secrets in docs or VCS)*:
  - `RPC_SECRET`, `RCLONE_USER`, `RCLONE_PASS`, `FB_USER`, `FB_PASS` → `.env` (mode `600`, git-ignored)
  - Cloud OAuth tokens → `rclone/rclone.conf` (git-ignored)
  - TLS certs & AOP CA → `certs/` (git-ignored)

---

## 12. Monitoring & Health Checks

- **Docker Healthchecks**: `aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, and `nexly-dashboard` (30s–60s intervals).
- **Dashboard Polling (`dashboard/server.js`)**:
  - `fetchStats()` runs every **2s** only when at least one Socket.IO client is connected, guarded against overlap (`isPolling`).
  - **Disk Space Guard**: Monitors `DISK_PATH` via `fs.promises.statfs` every **10s**; auto-pauses Aria2 (`aria2.pauseAll`) below `DISK_GUARD_MIN_FREE_GB` (default `2`) and auto-resumes with `+0.5 GB` hysteresis when `DISK_GUARD_AUTO_RESUME=true` (only if the guard paused Aria2).
  - Service health (`aria2`, `rclone`, `filebrowser`, `portainer`) checked every **10s** (`1500ms` timeout).
  - Cloud storage quotas (`GET /api/cloud/quota`) cached **10 min** (`?refresh=true` bypasses cache; `>= 90%` warning).
  - Aria2 loaded tracker count cached **60s**; NewTrackon stable tracker list cached **5 min** (diffed against loaded `bt-tracker` list).
  - CPU load calculated from `/host/proc/loadavg` 1-min value divided by core count, capped at `100%`.
- **CLI Health Check**: `cd ~/Aria-Ariang-Server && ./check.sh`

---

## 13. Backup & Disaster Recovery

- **Automated Daily Backup**: `0 3 * * *` (inside `aria2-pro` s6 `crond`, log capped at 1 MB / last 500 lines) runs `/config/script/backup.sh`. Staging dir is `chown`ed to `PUID:PGID`, uploaded files are verified via `operations/list`, and `YYYYMMDD` snapshots older than `BACKUP_KEEP_DAYS` (default `14`) are pruned via `operations/purge`.
- **Contents Backed Up**: Sanitized `aria2.conf.sanitized`, `script.conf` (if present), `cloud-destinations.json`, and `script/{upload,delete,clean,tracker,backup}.sh` + `core`.
- **Excluded / Secrets**: `.env`, `certs/`, `rclone/rclone.conf`, `filebrowser-data/`, and `rpc-secret` are intentionally excluded from automated backups — keep offline secure copies.
- **Snapshot Restore (`script/restore.sh`)**: Run `docker exec aria2-pro /config/script/restore.sh --list` to inspect snapshots, or `<YYYYMMDD> [--dry-run] [--yes]` to diff and restore (backs up existing files to `*.bak`; stages `aria2.conf.sanitized` for manual review).
- **Full Disaster Recovery**: Fresh VPS → run `deploy.sh` → restore `.env`, `certs/` (wildcard Origin CA + AOP CA), `rclone/rclone.conf`, and `filebrowser-data/` → restore snapshot via `script/restore.sh` → `docker compose -f docker-compose.yml up -d`.

---

## 14. Cron Jobs & Scheduled Tasks

Inside `aria2-pro` (`/etc/crontabs/root`, executed by s6 `crond`):

| Schedule | Command | Log (capped at 1 MB / 500 lines) |
|:---|:---|:---|
| `0 3 * * *` | `/config/script/backup.sh` | `/config/backup.log` |
| `0 4 * * *` | `/config/script/tracker.sh /config/aria2.conf RPC` | `/config/tracker.log` |

---

## 15. Configuration Files Inventory

<details>
<summary><strong>Full repository &amp; runtime directory tree</strong></summary>

```text
Aria-Ariang-Server/
├── .env.example                                   # Environment variable template
├── .gitignore                                     # Excludes secrets, certs, runtime files, .superpowers/
├── .github/workflows/docker-publish.yml           # Test gate, multi-arch Docker Hub CI & auto GitHub Release
├── Dockerfile.aria2                               # Aria2 Pro + s6 crond (1 MB log capping)
├── aria2-nginx.conf                               # Production Cloudflare HTTPS + mTLS template (legacy default)
├── aria2-nginx.local.conf                         # Local HTTP config (localhost + rclone.localhost)
├── cloud-destinations.example.json                # Empty template for cloud-destinations.json
├── docker-compose.yml                             # Production 6-service stack (Docker Hub images)
├── docker-compose.override.yml                    # Dev-only local builds (git-ignored)
├── deploy.sh                                      # Automated fresh VPS deployment script
├── filebrowser-config.yaml.example                # FileBrowser Quantum YAML config template
├── setup.sh                                       # Pre-flight init, AOP CA fetch & secret generator
├── check.sh                                       # CLI health check dashboard
├── aria2/
│   ├── LICENSE
│   ├── aria2.conf.example                         # Template Aria2 configuration (rpc-max-request-size=50M)
│   ├── script.conf                                # Active cleanup settings for hooks
│   └── README.md                                  # Docker Hub overview for aria2-pro
├── ariang/                                        # AriaNg static UI
├── assets/
│   ├── banner.png                                 # Repository telemetry hero banner
│   └── banner-cube.png                            # Isometric server & cloud sync banner
├── dashboard/
│   ├── .dockerignore
│   ├── Dockerfile                                 # node:22-alpine, non-root USER node (copies lib/)
│   ├── package.json / package-lock.json
│   ├── README.md                                  # Docker Hub overview for nexly-dashboard
│   ├── server.js                                  # Express + Socket.IO backend (1,349 lines)
│   ├── lib/
│   │   ├── backup.js                              # Maintenance backup trigger & status helpers
│   │   ├── ops.js                                 # Queue, stranded scan, quota & history helpers
│   │   └── state.js                               # Atomic state file & JSONL ledger utilities
│   ├── test/
│   │   ├── ops.test.js                            # Ops Suite unit tests (node --test)
│   │   └── server.test.js                         # Backend unit tests (node --test)
│   └── public/
│       └── index.html                             # Single-file Precision Obsidian UI & Ops Suite (v1.4.1)
├── docs/superpowers/
│   ├── specs/2026-12-21-live-precision-obsidian-design.md
│   ├── specs/2026-12-21-live-responsive-mobile-design.md
│   ├── specs/2026-12-22-dashboard-responsive-polish-design.md
│   ├── specs/2026-12-22-nexly-ops-suite-design.md
│   ├── plans/2026-12-21-live-precision-obsidian.md
│   ├── plans/2026-12-21-live-responsive-mobile.md
│   ├── plans/2026-12-22-dashboard-responsive-polish.md
│   └── plans/2026-12-22-nexly-ops-suite.md
├── LICENSE                                        # MIT License
├── CHANGELOG.md                                   # Release changelog & upgrade notes
├── README.md                                      # Project README
├── DEPLOYMENT.md                                  # Detailed deployment guide
├── MAINTENANCE_CHEAT_SHEET.md                     # Quick CLI operations
├── script/
│   ├── backup.sh
│   ├── clean.sh
│   ├── core
│   ├── delete.sh
│   ├── restore.sh
│   ├── tracker.sh
│   └── upload.sh
└── test/
    └── scripts.test.sh                            # Shell script smoke tests (684 lines)
```

</details>

*(Git-ignored runtime files on server: `.env`, `.htpasswd`, `certs/*`, `aria2/aria2.conf`, `aria2/*.log`, `aria2/dht*.dat`, `aria2/aria2.session`, `aria2/upload.lock`, `aria2/history.jsonl`, `aria2/upload-queue.json`, `rclone/rclone.conf`, `cloud-destinations.json`, `filebrowser-data/` (`config.yaml`, `filebrowser.sqlite`, `tmp/`), legacy `filebrowser.db`, `downloads/`.)*

---

## 16. Environment Variables

See `.env.example` for the full template:

| Variable | Default / Example | Required | Used By |
|:---|:---|:---:|:---|
| `RPC_SECRET` | generated hex | Yes | `aria2-pro`, `dashboard` |
| `RCLONE_USER` | `admin` | Yes | `rclone`, `aria2-pro` scripts, `dashboard` |
| `RCLONE_PASS` | generated hex | Yes | `rclone`, `aria2-pro` scripts, `dashboard` |
| `FB_USER` / `FB_PASS` | `admin` / generated hex | Setup | `setup.sh` (seeded into `filebrowser-data/config.yaml`) |
| `PUID` / `PGID` | `1000` (`1001` in `.env.example`) | No | `aria2-pro`, `filebrowser`, `dashboard` |
| `TZ` | `UTC` (`Asia/Kolkata` in `.env.example`) | No | `aria2-pro` |
| `DOMAIN` | `nexly.dpdns.org` | No | `setup.sh` |
| `RCLONE_DRIVE_CHUNK_SIZE` | `32M` | No | `rclone` |
| `RCLONE_DRIVE_UPLOAD_CUTOFF` | `1000T` *(Compose default)* | No | `rclone` |
| `RCLONE_TRANSFERS` | `2` | No | `rclone` |
| `RCLONE_BUFFER_SIZE` | `16M` | No | `rclone` |
| `RCLONE_CHECKERS` | `4` | No | `rclone` |
| `BACKUP_DEST` | first enabled remote `:Aria2Backups` | No | `script/backup.sh`, `script/restore.sh`, `dashboard` |
| `BACKUP_KEEP_DAYS` | `14` | No | `script/backup.sh`, `dashboard` |
| `DASHBOARD_USER` / `DASHBOARD_PASS` | *(empty)* | No | `dashboard` (optional Basic Auth) |
| `DISK_GUARD_MIN_FREE_GB` | `2` | No | `dashboard` |
| `DISK_GUARD_AUTO_RESUME` | `true` | No | `dashboard` |
| `CORS_ORIGIN` | `false` | No | `dashboard` |

---

## 17. Port Mapping

| Host Port | Container | Container Port | Notes |
|:---:|:---|:---:|:---|
| `80` | `nginx-proxy` | `80` | Redirects to HTTPS |
| `443` | `nginx-proxy` | `443` | TLS + AOP mTLS |

Internal-only ports on `aria2-net`: `aria2-pro:6800`, `rclone:5572` (RC API), `rclone:5580` (GUI), `filebrowser:80`, `portainer:9000`, `nexly-dashboard:3000`.

---

## 18. Volume Mounts & Data Persistence

| Data | Host Path | Persists Across Recreate? |
|:---|:---|:---:|
| Downloads | `./downloads/` | Yes |
| Aria2 config/session/logs/state | `./aria2/` (incl. `history.jsonl`, `upload-queue.json`) | Yes |
| Scripts | `./script/` | Yes |
| Rclone remotes & OAuth tokens | `./rclone/rclone.conf` | Yes |
| Cloud destinations | `./cloud-destinations.json` | Yes |
| FileBrowser Quantum config & DB | `./filebrowser-data/` | Yes |
| Portainer state | `portainer_data` (named volume) | Yes |
| TLS & AOP certs | `./certs/` | Yes |

---

## 19. Performance Tuning & Memory Limits

| Container | `mem_limit` | Key Tuning |
|:---|:---:|:---|
| `rclone` | `640m` | `32M` chunk, `1000T` upload cutoff, `2` transfers, `16M` buffer, `4` checkers |
| `aria2-pro` | `512m` | `upload.sh` copytruncate log & `history.jsonl` rotation at 1 MB, cron log cap 1 MB / 500 lines, `rpc-max-request-size=50M` |
| `nexly-dashboard` | `256m` | Idle-skipped 2s polling, native `statfs` + Disk Guard, 10 min quota cache, 200-line client log cap |
| `portainer` | `192m` | Distroless LTS |
| `nginx-proxy` | `128m` | Gzip, 30d immutable AriaNg static cache, unbuffered `/download/` |
| `filebrowser` | `128m` | FileBrowser Quantum (`2.1.1-stable-slim`, YAML + SQLite) |

---

## 20. Known Issues & Limitations

### Open Notes

- `setup.sh` creates a temporary 365-day self-signed cert when `certs/aria2.{key,pem}` are absent — replace with Cloudflare Origin CA on production.
- `portainer:lts` is distroless (no `/bin/sh`), so no Docker healthcheck is configured.
- In `/live/`, `#up-list-speed` under *Uploads · Rclone* reflects combined Aria2 + Rclone `data.network.up`.
- Pre-filling 60 zero samples in the `/live/` traffic buffer deflates `Avg` during the first minute after page load.
- Legacy `~/aria2-config/` path vs `~/Aria-Ariang-Server` if migrating an older VPS checkout.
- `aria2-nginx.conf` defines server blocks for `nexly.dpdns.org` and `rclone.nexly.dpdns.org` with `ssl_verify_client on`; there is no direct-IP HTTP fallback.

<details>
<summary><strong>Resolved Since v2.0.0</strong></summary>

- Global HTTP Basic Auth popups → replaced by Cloudflare Access + AOP mTLS (`6cf9bae`).
- `docker.sock` mounted in `aria2-pro` → removed (`f2af1c4`).
- Hardcoded secrets & `changeme` defaults → generated in `.env` by `setup.sh` (`f2af1c4`).
- Nginx static regex hijacking subpath apps → scoped to `^/(js|css|fonts)/` (`826d4a2`).
- Portainer missing i18next translations → added `/locales/` proxy (`a86b5fe`).
- Outdated neon dashboard UI → rebuilt as **Precision Obsidian** (`v1.2.0`, `35ee83c`).
- `/live/` mobile/tablet responsiveness gaps → hardened multi-resolution layout (`320px`–`1920px+`), safe areas, touch chart inspect & clamped tooltip, drawer scroll lock (`v1.2.1`, `d7a8aef`).
- `dashboard/README.md` outdated neon UI description → updated for Precision Obsidian (`8de3e72`).
- `dashboard/server.js` validation, atomicity & cleanup fixes → `formatSizeMb` NaN guard, reject empty `rclone.conf`, atomic `cloud-destinations.json` writes, input validation on `/api/cloud/*`, `POST /api/tracker-cleanup` (single RPC pass), and `node --test` suite (`dashboard/test/server.test.js`).
- `check.sh` now exits non-zero when Docker, Rclone, or cloud checks fail; `deploy.sh` installs `jq`.
- `/live/` `.theme-popover` & chart polish → wrapped-header rule widened to `960px`, landscape safe-area insets on `≤768px`, drawer closes theme popover, `minmax(46px, max-content)` mobile Y-axis, and resize tooltip re-clamp.
- `cloud-destinations.json` writes failing on single-file bind mounts → fixed in `dashboard/server.js` with tests (`v1.2.3`, `3ad0923`).
- Google Drive resumable upload cutoff too low → default `--drive-upload-cutoff 1000T` added (`v1.2.3`, `bddeb6a`).
- Stale `.torrent` metadata files, unbounded `curl` hangs, and `10M` RPC limit → `resolve_torrent_file` cleanup & `curl` timeouts in `script/upload.sh`, `rpc-max-request-size=50M` (`v1.3.0`, `28419e3`).
- Rclone `1.73` pin blocking upgrades → upgraded to `rclone/rclone:1.76.1` using `rclone gui` on dedicated subdomain `rclone.nexly.dpdns.org` with `/rclone-api/` proxy and `/login?url=` auto-fill (`v1.3.0`, `52a7d69`).
- Legacy `filebrowser/filebrowser` → migrated to **FileBrowser Quantum** (`ghcr.io/gtsteffaniak/filebrowser:stable-slim`) with YAML config & SQLite (`v1.3.0`, `dcaddf7`).
- Deleted obsolete `settings.json`, added `test/scripts.test.sh` & CI test gate, optional `DASHBOARD_USER`/`DASHBOARD_PASS` Basic Auth, `rclone` non-root `${PUID}:${PGID}`, `aria2-pro`/`rclone` `service_healthy` gates for `nginx-proxy`, repeated static-cache security headers, and `script.conf` cleanup (`v1.3.1`, `617861d`).
- **Nexly Ops Suite** (`v1.4.0`, `6681ebd`, `89c2998`, `f6ce030`): failed upload queue & stranded retry manager, JSONL transfer history ledger, live cloud quotas, disk space guard & auto-pause, interactive task controls, backup staging chown + verification + `BACKUP_KEEP_DAYS` pruning, `script/restore.sh`, real `/api/tracker-health` diff, subfolder targeting in `script/upload.sh`, and modular `dashboard/lib/{state,ops,backup}.js`.
- **Dashboard responsive polish** (`v1.4.1`, `645a4cf`): 6-column mobile header grid, responsive Ops Suite drawer controls, `pointer: coarse` touch sizing, and unified `syncDrawerScrollLock()` / `Escape` handling across `#cloudDrawer`, `#opsDrawer`, and `#themePanel`.
- **CI auto-release** (`380b9b4`): GitHub Actions automatically publishes a GitHub Release from `CHANGELOG.md` on `v*` tags after `build-and-push` succeeds.
- **Unified Control-Plane Shell (Option B)** (`5c1fd52`, `1c5f790`, `459f764`): Merged `#cloudDrawer`, `#opsDrawer`, and maintenance strip into single accessible `#controlDrawer` (`5` ARIA tabs, focus trap, `inert`, focus restore), added inline `gid`/Pause/Remove controls + indeterminate progress in Active Operations & Tasks, separate `↓`/`↑` Peak + `KB/s`/`MB/s` formatting + legend toggles, `Sync` log filter + text search, `rclone.conf` dirty guard, `armInlineConfirm()` everywhere, WCAG AA contrast (`#90909a`), and consolidated `Trackers & Maintenance` footer.

</details>

---

## 21. Maintenance Procedures

```bash
# Health check
cd ~/Aria-Ariang-Server && ./check.sh

# Validate & reload Nginx config
docker exec nginx-proxy nginx -t && docker exec nginx-proxy nginx -s reload
# Example output:
# nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
# nginx: configuration file /etc/nginx/nginx.conf test is successful
# signal process started

# View logs (Compose service name is `dashboard`, container name is `nexly-dashboard`)
docker compose -f docker-compose.yml logs -f dashboard
tail -n 50 ~/Aria-Ariang-Server/aria2/upload.log

# Manual tracker update / config backup
docker exec aria2-pro /config/script/tracker.sh /config/aria2.conf RPC
docker exec aria2-pro /config/script/backup.sh

# Prune old images
docker image prune -f
```

---

## 22. CI/CD & Deployment Guide

### Automated Docker Hub CI (`.github/workflows/docker-publish.yml`)

- Runs **`test`** job first (`npm --prefix dashboard ci`, `npm --prefix dashboard test`, `bash -n`, and `bash test/scripts.test.sh`).
- Builds & pushes multi-arch (`linux/amd64`, `linux/arm64`) images for `baba2580/aria2-pro` and `baba2580/nexly-dashboard` (`build-and-push`, `needs: test`).
- Publishes a **GitHub Release** automatically from `CHANGELOG.md` (`github-release`, `needs: build-and-push`, runs on `v*` tag pushes).
- Triggers **only** on **`v*` tag pushes** or manual **`workflow_dispatch`** — pushing to `main` alone does **not** rebuild `:latest`.

### Fresh VPS Install

```bash
# Replace example.com with your domain
curl -fsSL https://raw.githubusercontent.com/Akai-Abd/Aria-Ariang-Server/main/deploy.sh | DOMAIN=example.com bash
```

### Updating Production on Oracle Cloud

**Option A — Standard CI/CD release (Recommended):**

1. On **local machine**, tag and push:
   ```bash
   git tag v1.4.1 && git push origin v1.4.1
   ```
2. Wait for **Build and Push Docker Images** (tests → multi-arch build → GitHub Release) to finish green in GitHub Actions.
3. On **Oracle Cloud VPS**, pull & recreate (running `./setup.sh` ensures `aria2/{history.jsonl,upload-queue.json,backup.log,tracker.log}` and `filebrowser-data/config.yaml` exist with proper modes):
   ```bash
   cd ~/Aria-Ariang-Server
   git pull
   ./setup.sh
   docker compose -f docker-compose.yml pull
   docker compose -f docker-compose.yml up -d --remove-orphans
   docker exec nginx-proxy nginx -t && docker exec nginx-proxy nginx -s reload
   ```

**Option B — Direct VPS build (skip waiting for Docker Hub):**

```bash
cd ~/Aria-Ariang-Server
git pull
docker build -t baba2580/nexly-dashboard:latest ./dashboard
docker compose up -d --no-deps --force-recreate dashboard
```

---

## 23. Troubleshooting Runbook

| Symptom | Check |
|:---|:---|
| Portainer asks for a "setup token" | Check `docker logs portainer 2>&1 \| grep setup_token` (Docker Desktop: **Containers → `portainer` → Logs**). Regenerates on restart; see [DEPLOYMENT.md#portainer-setup-token](DEPLOYMENT.md#portainer-setup-token). |
| Portainer has no healthcheck / `docker exec sh` fails | Expected — `portainer:lts` is distroless (no `/bin/sh`). |
| Direct IP returns `400 No required SSL certificate` | Expected — Cloudflare AOP mTLS is active. Access via `https://nexly.dpdns.org/` (or run `./setup.sh --local` for local HTTP). |
| Pages don't open on `localhost` | Run `./setup.sh --local && docker compose -f docker-compose.yml up -d --force-recreate nginx-proxy`, clear cached `301` redirects, and verify with `bash check.sh`. Note `/portainer/` spelling. |
| Nginx fails reload after pulling `6cf9bae` | Confirm `certs/authenticated_origin_pull_ca.pem` exists locally on VPS (chmod `644`). |
| `/live/` still shows old UI after `docker compose pull` | GitHub Actions `v*` build hadn't finished yet, or browser cache — check Actions & verify `grep -q "trafficChartSvg" /app/public/index.html`. |
| `rclone` UI broken / "URL is not configured" | Confirm `rclone.nexly.dpdns.org` DNS + Cloudflare Access exist, wildcard cert covers `*.nexly.dpdns.org`, and Nginx routes `/` → `302 /login?url=...`, `/login` → `rclone:5580`, `/rclone-api/` → `rclone:5572`. |
| FileBrowser Quantum fails healthcheck / login | Run `./setup.sh` to seed `filebrowser-data/config.yaml` and permissions (`750`/`600`); inspect `docker logs filebrowser`. |
| Upload stuck / stranded files remain | Check `tail -50 ~/Aria-Ariang-Server/aria2/upload.log`, `docker logs rclone`, and the **Queue** tab in `/live/` (`aria2/upload-queue.json`). |
| Aria2 auto-paused unexpectedly | Check the **Disk Space Guard** banner in `/live/` (`GET /api/disk-guard`) and `DISK_GUARD_MIN_FREE_GB` in `.env`. |
| Restore old config snapshot | Run `docker exec aria2-pro /config/script/restore.sh --list` then `<YYYYMMDD> --dry-run`. |
| High memory / OOM | Check `free -h`, `swapon --show`, `docker stats --no-stream`. |
| Dashboard unhealthy | `docker logs nexly-dashboard` (verify `ARIA2_SECRET`, `RCLONE_USER`, `RCLONE_PASS` are set). |

### Quick Troubleshooting Examples

```bash
# 1. Portainer first-time setup token (Linux / macOS / WSL2)
docker logs portainer 2>&1 | grep setup_token
# Example output: ... setup_token=EXAMPLE_TOKEN_VALUE_NOT_REAL
# Paste ONLY the value after `setup_token=` into the Portainer UI.

# 2. Switch back to local HTTP mode & verify all 5 routes
./setup.sh --local && docker compose -f docker-compose.yml up -d --force-recreate nginx-proxy && bash check.sh

# 3. Inspect stuck cloud uploads & retry logs
tail -n 30 aria2/upload.log
docker compose -f docker-compose.yml logs --tail=50 rclone

# 4. Validate & reload Nginx after editing aria2-nginx.active.conf
docker exec nginx-proxy nginx -t && docker exec nginx-proxy nginx -s reload
```

> For the full canonical troubleshooting guide (with Docker Desktop, PowerShell, Podman, and Kubernetes examples), see [DEPLOYMENT.md#part-e-troubleshooting](DEPLOYMENT.md#part-e-troubleshooting).

---

## 24. Future Roadmap

- Telegram / Discord notifications on upload completion & failure
- Priority-based download queue & bandwidth scheduling
- Optional dedicated Rclone-only upload speed metric in `/live/` (`data.network.rcloneUp`)

---

## 25. Appendix

### Service URLs

| Service | URL |
|:---|:---|
| AriaNg (Download UI) | `https://nexly.dpdns.org/` |
| FileBrowser Quantum | `https://nexly.dpdns.org/download/` |
| Portainer | `https://nexly.dpdns.org/portainer/` |
| Rclone Web GUI | `https://rclone.nexly.dpdns.org/` (`/rclone/` redirects here; RC API at `/rclone-api/`) |
| Nexly Live Dashboard | `https://nexly.dpdns.org/live/` |
| Aria2 JSON-RPC | `https://nexly.dpdns.org/jsonrpc` |

### Documentation

| Document | Contents |
| :--- | :--- |
| [`README.md`](README.md) | Project overview, quick start, Nexly Live UI, REST API & architecture |
| [`DEPLOYMENT.md`](DEPLOYMENT.md) | Step-by-step local & VPS setup, Cloudflare Origin CA + mTLS, concrete examples, canonical troubleshooting |
| [`MAINTENANCE_CHEAT_SHEET.md`](MAINTENANCE_CHEAT_SHEET.md) | Git sync workflows, Docker ops, container commands with example outputs, host maintenance |
| [`CHANGELOG.md`](CHANGELOG.md) | Release history, breaking changes, and upgrade notes |
| [`dashboard/README.md`](dashboard/README.md) | Standalone `baba2580/nexly-dashboard` deployment, verification & environment variables |
| [`aria2/README.md`](aria2/README.md) | Standalone `baba2580/aria2-pro` deployment, s6 `crond`, verification & environment variables |

<details>
<summary><strong>Design Specs &amp; Implementation Plans (<code>docs/superpowers/</code>)</strong></summary>

- [docs/superpowers/specs/2026-12-21-live-precision-obsidian-design.md](docs/superpowers/specs/2026-12-21-live-precision-obsidian-design.md) — `/live/` redesign spec
- [docs/superpowers/plans/2026-12-21-live-precision-obsidian.md](docs/superpowers/plans/2026-12-21-live-precision-obsidian.md) — `/live/` implementation plan
- [docs/superpowers/specs/2026-12-21-live-responsive-mobile-design.md](docs/superpowers/specs/2026-12-21-live-responsive-mobile-design.md) — `/live/` responsive mobile spec (`v1.2.1`)
- [docs/superpowers/plans/2026-12-21-live-responsive-mobile.md](docs/superpowers/plans/2026-12-21-live-responsive-mobile.md) — `/live/` responsive mobile plan (`v1.2.1`)
- [docs/superpowers/specs/2026-12-22-nexly-ops-suite-design.md](docs/superpowers/specs/2026-12-22-nexly-ops-suite-design.md) — Nexly Ops Suite spec (`v1.4.0`)
- [docs/superpowers/plans/2026-12-22-nexly-ops-suite.md](docs/superpowers/plans/2026-12-22-nexly-ops-suite.md) — Nexly Ops Suite plan (`v1.4.0`)
- [docs/superpowers/specs/2026-12-22-dashboard-responsive-polish-design.md](docs/superpowers/specs/2026-12-22-dashboard-responsive-polish-design.md) — Dashboard responsive polish spec (`v1.4.1`)
- [docs/superpowers/plans/2026-12-22-dashboard-responsive-polish.md](docs/superpowers/plans/2026-12-22-dashboard-responsive-polish.md) — Dashboard responsive polish plan (`v1.4.1`)

</details>

---

## License

Distributed under the **MIT License**. See [LICENSE](LICENSE) for details.

```text
MIT License • Copyright (c) 2015-2026 ABDURRAHMAN
```

<p align="center">
  <strong>Built by <a href="https://github.com/Akai-Abd">ABDURRAHMAN</a></strong> · <sub>Last updated: 2026-12-25 (<code>v1.4.1</code>)</sub>
</p>
