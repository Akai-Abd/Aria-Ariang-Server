# Nexly Live Monitoring Dashboard (`baba2580/nexly-dashboard`)

A lightweight, **Precision Obsidian** real-time monitoring dashboard and management interface for **Aria2** and **Rclone**, built with Node.js, Express, and Socket.IO (single self-contained `public/index.html`, zero frontend build step).

Part of the [Aria-AriaNg Server](https://github.com/Akai-Abd/Aria-Ariang-Server) stack (`v1.4.1`).

---

## Features

- **2-Zone Unified Control-Plane Header**: External service pills (`Aria2`, `Rclone`, `FileBrowser`, `Portainer` with `↗`), single **`Control Center`** trigger (live queue count & quota warning badges), **`Theme`** menu popover (4 Obsidian presets persisted in `localStorage` under `nexly-theme`), and live connection badge (`Live · 2s` / `Reconnecting…` / `Offline`).
- **Real-Time Traffic Chart**: Dual-series SVG throughput chart with separate `↓ Peak` and `↑ Peak` (plus `Avg`), auto-formatted `KB/s`/`MB/s` Y-axis, clickable `Down`/`Up` legend toggles, `Area`/`Bars` mode, `60s`/`120s` history window, and hover/touch tooltip.
- **Vitals Strip & Banners**: Auto-scaled Network Load (`RX / TX`), Host card with real service health summary (`All 4 services up` / `N offline`), CPU & Memory `progressbar` meters, clickable Disk card (`Queue →` shortcut), stale-connection dimming banner (`Last update`), and **Disk Space Guard** auto-pause banner (`Resume Anyway`).
- **Active Operations & Consolidated `Trackers & Maintenance` Footer**: Grouped Aria2 downloads & Rclone uploads with inline **`+ Add URL`**, per-task **Pause/Remove** (`gid`), indeterminate progress (`progress === -1`), loaded-vs-NewTrackon counts, live Backup & Trackers status pills with relative timestamps, and `Enhance All`, `Cleanup Dead`, `Refresh Trackers`, and `Run Backup` controls.
- **Searchable Upload Log Stream**: Live Socket.IO tail with 5 filter chips (`All`, `Info`, `Sync`, `Warn`, `Error`), text search input, incremental appends, `Pause` auto-scroll, `Copy` visible logs, and inline-confirmed `Clear`.
- **Unified Control Center Slide-Over Drawer (`#controlDrawer`)**: Single accessible dialog (`role="dialog"`, focus trap, background `inert`, focus restore, arrow-key `tablist`) with **5 tabs**: **`Tasks`**, **`Queue`**, **`History`**, **`Cloud`** (Quotas above Destinations + `Add Destination` form), and **`rclone.conf`** (dirty-state dot & unsaved-changes guard).
- **Non-Blocking UX & Safety**: Zero `alert()`/`confirm()`/`prompt()` dialogs (`armInlineConfirm()`), `try/finally` button busy states, dismissible 8s error toasts, WCAG AA contrast (`--text-dim: #90909a`), responsive layout (`320px`–`1920px+`, `pointer: coarse` touch targets), `prefers-reduced-motion`, and HTML escaping.

---

## Quick Start

### Docker Compose (Recommended)

```yaml
services:
  dashboard:
    image: baba2580/nexly-dashboard:latest
    container_name: nexly-dashboard
    user: "1000:1000"
    restart: unless-stopped
    ports:
      - "3000:3000"
    environment:
      - ARIA2_URL=http://aria2-pro:6800/jsonrpc
      - ARIA2_SECRET=your_rpc_secret
      - RCLONE_URL=http://rclone:5572
      - RCLONE_USER=admin
      - RCLONE_PASS=your_password
      - FILEBROWSER_URL=http://filebrowser:80/download/
      - PORTAINER_URL=http://portainer:9000
    volumes:
      - /proc:/host/proc:ro
      - /etc/os-release:/host/etc/os-release:ro
      - /etc/hostname:/host/etc/hostname:ro
      - ./aria2/upload.log:/logs/upload.log:rw
      - ./downloads:/data:ro
      - ./cloud-destinations.json:/config/cloud-destinations.json:rw
      - ./rclone:/config/rclone:rw
    mem_limit: 256m
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://localhost:3000/api/health >/dev/null 2>&1 || exit 1"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 10s
```

### Docker CLI

```bash
docker run -d \
  --name nexly-dashboard \
  --user 1000:1000 \
  -p 3000:3000 \
  -e ARIA2_URL=http://aria2-pro:6800/jsonrpc \
  -e ARIA2_SECRET=your_rpc_secret \
  -e RCLONE_URL=http://rclone:5572 \
  -e RCLONE_USER=admin \
  -e RCLONE_PASS=your_password \
  -v /proc:/host/proc:ro \
  -v /etc/os-release:/host/etc/os-release:ro \
  -v /etc/hostname:/host/etc/hostname:ro \
  -v "$(pwd)/aria2/upload.log:/logs/upload.log:rw" \
  -v "$(pwd)/downloads:/data:ro" \
  -v "$(pwd)/cloud-destinations.json:/config/cloud-destinations.json:rw" \
  -v "$(pwd)/rclone:/config/rclone:rw" \
  baba2580/nexly-dashboard:latest
```

### Verify It Works

```bash
# 1. Check container status
docker ps --filter "name=nexly-dashboard" --format "table {{.Names}}\t{{.Status}}"
# Example output:
# NAMES             STATUS
# nexly-dashboard   Up 1 minute (healthy)

# 2. Check health endpoint
curl -fsS http://localhost:3000/api/health
# Example output:
# {"status":"ok","uptime":62.4}

# 3. Check logs if startup fails (missing ARIA2_SECRET / RCLONE_USER / RCLONE_PASS exits immediately)
docker logs --tail=30 nexly-dashboard

# 4. Run unit tests locally (from repository root)
npm --prefix dashboard test
```

---

## Environment Variables

`server.js` fails fast on startup if `ARIA2_SECRET`, `RCLONE_USER`, or `RCLONE_PASS` are missing.

| Variable | Default | Description |
| :--- | :--- | :--- |
| `ARIA2_URL` | `http://aria2-pro:6800/jsonrpc` | Aria2 JSON-RPC endpoint |
| `ARIA2_SECRET` | *(required)* | Aria2 RPC token / secret |
| `RCLONE_URL` | `http://rclone:5572` | Rclone RC API endpoint |
| `RCLONE_USER` | *(required)* | Rclone RC authentication username |
| `RCLONE_PASS` | *(required)* | Rclone RC authentication password |
| `FILEBROWSER_URL` | `http://filebrowser:80/download/` | FileBrowser healthcheck endpoint |
| `PORTAINER_URL` | `http://portainer:9000` | Portainer healthcheck endpoint |
| `DASHBOARD_USER` | `""` | Optional HTTP Basic Auth username (protects HTTP & Socket.IO; `/api/health` exempt) |
| `DASHBOARD_PASS` | `""` | Optional HTTP Basic Auth password |
| `CORS_ORIGIN` | `false` | Optional allowed CORS origin (disabled by default) |
| `LOG_FILE` | `/logs/upload.log` | Path to Aria2 upload log file (falls back to `./aria2/upload.log`) |
| `CLOUD_DEST_FILE` | `/config/cloud-destinations.json` | Path to cloud destinations JSON |
| `RCLONE_CONF_FILE` | `/config/rclone/rclone.conf` | Path to Rclone config file |
| `DISK_PATH` | `/data` | Path used for disk usage metrics (falls back to `/logs`) |
| `RCLONE_DOWNLOADS_ROOT` | `/downloads` | Root downloads directory seen by Rclone |
| `ARIA2_STATE_DIR` | `/aria2-state` | State directory for queue, history, backup & tracker logs |
| `UPLOAD_QUEUE_FILE` | `<ARIA2_STATE_DIR>/upload-queue.json` | Failed upload queue JSON path |
| `HISTORY_FILE` | `<ARIA2_STATE_DIR>/history.jsonl` | Transfer history JSONL ledger path |
| `BACKUP_LOG_FILE` | `<ARIA2_STATE_DIR>/backup.log` | Nightly backup log path |
| `TRACKER_LOG_FILE` | `<ARIA2_STATE_DIR>/tracker.log` | Daily tracker refresh log path |
| `DISK_GUARD_MIN_FREE_GB` | `2` | Free disk threshold (GB) that auto-pauses Aria2 |
| `DISK_GUARD_AUTO_RESUME` | `true` | Auto-resume Aria2 after `+0.5 GB` hysteresis recovery |
| `BACKUP_DEST` | `""` | Explicit backup destination (defaults to first enabled remote + `:Aria2Backups`) |
| `BACKUP_KEEP_DAYS` | `14` | Snapshot retention window in days |
| `NEWTRACKON_URL` | `https://newtrackon.com/api/stable` | Stable BitTorrent tracker API endpoint |

---

## Repository & Documentation

For full stack deployment, Nginx mTLS setup, and architecture details:
[https://github.com/Akai-Abd/Aria-Ariang-Server](https://github.com/Akai-Abd/Aria-Ariang-Server)
