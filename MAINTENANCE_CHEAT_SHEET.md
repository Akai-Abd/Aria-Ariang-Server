# Server & Local Maintenance Cheat Sheet (`Aria-Ariang-Server`)

Quick reference for Git sync, Docker operations, container management, and server administration (`v1.4.1`).

---

## Table of Contents
1. [Git Synchronization Workflows](#git-synchronization-workflows)
2. [Docker Stack Management](#docker-stack-management)
3. [Container-Specific Operational Commands](#container-specific-operational-commands)
4. [Maintenance Scripts & Automation](#maintenance-scripts--automation)
5. [Linux & Server Administration](#linux--server-administration)

---

## Git Synchronization Workflows

### Workflow 1: Local Edits → Deploy to Server
```bash
# === 1. LOCAL TERMINAL ===
cd "/media/akai/NFORCE/Aria-Ariang Server"
git status
git add -A
git commit -m "feat: description of changes"
git push

# === 2. SERVER TERMINAL (example IP: 203.0.113.10) ===
ssh ubuntu@203.0.113.10
cd ~/Aria-Ariang-Server
git pull
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
# Expected: all 6 containers recreate cleanly and reach `Up (healthy)` (`portainer`: `Up`)
```

### Workflow 2: Server Edits → Sync Back to Local
```bash
# === 1. SERVER TERMINAL ===
cd ~/Aria-Ariang-Server
git add -A
git commit -m "fix: changes made on server"

# === 2. LOCAL TERMINAL ===
cd "/media/akai/NFORCE/Aria-Ariang Server"
git fetch ubuntu@YOUR_SERVER_IP:~/Aria-Ariang-Server main
git merge FETCH_HEAD
git push

# === 3. SERVER TERMINAL ===
cd ~/Aria-Ariang-Server
git fetch origin
```

### Workflow 3: Conflict Resolution (Stash Method)
```bash
# On Server: Stash local edits
ssh ubuntu@YOUR_SERVER_IP 'cd ~/Aria-Ariang-Server && git stash'

# On Local: Push your changes
cd "/media/akai/NFORCE/Aria-Ariang Server" && git push

# On Server: Pull & pop stash
ssh ubuntu@YOUR_SERVER_IP 'cd ~/Aria-Ariang-Server && git pull && git stash pop'
```

---

## Docker Stack Management

Run from `~/Aria-Ariang-Server` on the **Server Terminal**. Always pass `-f docker-compose.yml` on production servers to avoid picking up a local `docker-compose.override.yml`.

| Task | Command |
| :--- | :--- |
| **Pull & Start Stack** | `docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans` |
| **Stop All Containers** | `docker compose -f docker-compose.yml down` |
| **Restart All Containers** | `docker compose -f docker-compose.yml restart` |
| **Rebuild Locally (dev only)** | `docker compose up -d --build` |
| **View Status & Healthchecks** | `docker compose ps` |
| **Live RAM / CPU Stats** | `docker stats` |
| **Tail Logs (All Services)** | `docker compose logs -f --tail=50` |
| **Tail Logs (Single Service)** | `docker compose logs -f --tail=50 <service_name>` |
| **Restart Single Service** | `docker compose -f docker-compose.yml restart <service_name>` |

> **Available Services:** `aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, `portainer`, `dashboard` *(container name: `nexly-dashboard`)*

---

## Container-Specific Operational Commands

### 1. Aria2 Download Engine (`aria2-pro`)
```bash
# Live Aria2 logs
docker compose logs -f --tail=50 aria2-pro

# Upload, tracker & backup logs
tail -f ~/Aria-Ariang-Server/aria2/upload.log
tail -n 30 ~/Aria-Ariang-Server/aria2/tracker.log
tail -n 30 ~/Aria-Ariang-Server/aria2/backup.log

# Manually trigger BT tracker refresh
docker exec aria2-pro /config/script/tracker.sh /config/aria2.conf RPC

# Manually trigger sanitized cloud config backup
docker exec aria2-pro /config/script/backup.sh

# Manually trigger upload for a specific download (<gid> <num_files> <path>)
docker exec aria2-pro /config/script/upload.sh "" 1 "/downloads/<file_or_folder>"
```

### 2. Rclone Cloud Sync (`rclone` — `1.76.1`, GUI `:5580` / RC API `:5572`)
```bash
# Live Rclone logs
docker compose logs -f --tail=50 rclone

# List configured remotes
docker exec rclone rclone listremotes --config="/config/rclone/rclone.conf"
# Example output:
# gdrive:
# onedrive:

# View active upload queue stats & speed via RC API
docker exec rclone sh -c 'rclone rc core/stats --rc-addr=http://127.0.0.1:5572 --rc-user="$RCLONE_RC_USER" --rc-pass="$RCLONE_RC_PASS"'
# Example output (idle):
# { "bytes": 0, "speed": 0, "transfers": 0 }

# Storage quota by provider
docker exec rclone rclone about gdrive: --config="/config/rclone/rclone.conf"
# Example output:
# Total:   15 GiB
# Used:    2.41 GiB
# Free:    12.59 GiB
docker exec rclone rclone about onedrive: --config="/config/rclone/rclone.conf"
docker exec rclone rclone about mega: --config="/config/rclone/rclone.conf"
docker exec rclone rclone about dropbox: --config="/config/rclone/rclone.conf"

# List remote folders
docker exec rclone rclone lsd gdrive: --config="/config/rclone/rclone.conf"
docker exec rclone rclone lsd onedrive: --config="/config/rclone/rclone.conf"

# Test manual transfer with progress (-P)
docker exec -it rclone rclone copy /downloads/test.txt gdrive:/Uploads -P --config="/config/rclone/rclone.conf"

# Interactive Rclone setup CLI
docker exec -it rclone rclone config --config="/config/rclone/rclone.conf"
```

### 3. Nginx Proxy & TLS (`nginx-proxy`)
```bash
# Validate Nginx configuration syntax
docker exec nginx-proxy nginx -t
# Example output:
# nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
# nginx: configuration file /etc/nginx/nginx.conf test is successful

# Reload Nginx without downtime
docker exec nginx-proxy nginx -s reload
# Example output:
# signal process started

# Check Cloudflare Origin CA certificate expiration dates
openssl x509 -in ~/Aria-Ariang-Server/certs/aria2.pem -noout -dates
# Example output:
# notBefore=Jan  4 00:00:00 2026 GMT
# notAfter=Dec 31 23:59:59 2040 GMT

# Check Authenticated Origin Pulls CA certificate expiration dates
openssl x509 -in ~/Aria-Ariang-Server/certs/authenticated_origin_pull_ca.pem -noout -dates
```

### 4. Nexly Live Dashboard (`nexly-dashboard` / service: `dashboard`)
```bash
# Backend logs (use service name `dashboard`, not container name `nexly-dashboard`)
docker compose -f docker-compose.yml logs -f --tail=50 dashboard

# Health endpoint check (from inside container)
docker exec nexly-dashboard wget -qO- http://localhost:3000/api/health
# Example output:
# {"status":"ok","uptime":142.3}

# Restart dashboard
docker compose -f docker-compose.yml restart dashboard
```

### 5. FileBrowser Quantum (`filebrowser`)
```bash
# Logs & healthcheck
docker compose -f docker-compose.yml logs -f --tail=50 filebrowser
docker exec filebrowser curl -fsS http://localhost:80/download/health
# Example output:
# {"status":"ok"}

# Repair config permissions & restart
chmod 750 ~/Aria-Ariang-Server/filebrowser-data
chmod 600 ~/Aria-Ariang-Server/filebrowser-data/config.yaml ~/Aria-Ariang-Server/filebrowser-data/filebrowser.sqlite 2>/dev/null || true
docker compose -f docker-compose.yml restart filebrowser
```

### 6. Portainer CE (`portainer` — distroless, no `/bin/sh`)
```bash
# Find container name if renamed
docker ps --format "table {{.Names}}\t{{.Image}}" | grep -i portainer
# Example output:
# portainer   portainer/portainer-ce:lts

# Get first-time setup token (regenerates on restart)
docker logs portainer 2>&1 | grep setup_token
# Example output:
# level=info msg="setup token generated" setup_token=EXAMPLE_TOKEN_VALUE_NOT_REAL
# PowerShell example:
# docker logs portainer 2>&1 | Select-String setup_token

# View live logs or restart
docker compose -f docker-compose.yml logs -f --tail=50 portainer
docker compose -f docker-compose.yml restart portainer
```
*(In Docker Desktop, open **Containers → `portainer` → Logs** and search `setup_token`. Paste only the value after `setup_token=`. See [DEPLOYMENT.md#portainer-setup-token](DEPLOYMENT.md#portainer-setup-token) for Podman/Kubernetes and `--no-setup-token` overrides.)*

---

## Maintenance Scripts & Automation

```bash
# Host-side system health dashboard (trackers, disk, containers, queue, capacity, Nginx mode / local routes, log tail)
bash ~/Aria-Ariang-Server/check.sh

# Pre-flight setup & permission repair (preserves existing mode on re-run)
bash ~/Aria-Ariang-Server/setup.sh

# Explicit mode selection (writes NGINX_CONF in .env without modifying tracked aria2-nginx.conf)
bash ~/Aria-Ariang-Server/setup.sh --local
bash ~/Aria-Ariang-Server/setup.sh --cloudflare --domain yourdomain.com
bash ~/Aria-Ariang-Server/setup.sh --direct --domain yourdomain.com

# Clean orphaned .aria2 / .torrent / empty folders (run inside aria2-pro with Aria2 args: <gid> <num_files> <path>)
docker exec aria2-pro /config/script/clean.sh "" 1 "/downloads/<file_or_folder>"

# Delete specific downloaded item safely (run inside aria2-pro)
docker exec aria2-pro /config/script/delete.sh "" 1 "/downloads/<file_or_folder>"
```

### Cron Schedule Inside `aria2-pro` (s6 `crond`)
- `03:00` daily — `/config/script/backup.sh >> /config/backup.log 2>&1`
- `04:00` daily — `/config/script/tracker.sh /config/aria2.conf RPC >> /config/tracker.log 2>&1`

---

## Linux & Server Administration

### Disk & Storage
```bash
# Overall disk usage
df -h /

# Size of downloads folder
du -sh ~/Aria-Ariang-Server/downloads/

# Prune unused Docker images & build cache (omits --volumes to protect portainer_data)
docker system prune -af
```

### CPU & Memory
```bash
htop
free -h
```

### Network & Ports
```bash
# Check listening ports (only 80 and 443 should be publicly exposed)
sudo ss -tulpn | grep -E '80|443|6800|5572|5580|3000'
# Example output:
# tcp   LISTEN 0  4096   0.0.0.0:80    0.0.0.0:*  users:(("docker-proxy",...))
# tcp   LISTEN 0  4096   0.0.0.0:443   0.0.0.0:*  users:(("docker-proxy",...))

# Check server public IP
curl -4 ifconfig.me
# Example output:
# 203.0.113.10
```
