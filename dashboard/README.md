# Nexly Live Monitoring Dashboard (`baba2580/nexly-dashboard`)

A lightweight, **Precision Obsidian** real-time monitoring dashboard and management interface for **Aria2** and **Rclone**, built with Node.js, Express, and Socket.IO (single self-contained `public/index.html`, zero frontend build step).

Part of the [Aria-AriaNg Server](https://github.com/Akai-Abd/Aria-Ariang-Server) stack (`v1.4.1`).

---

## Features

- **Real-Time Traffic Chart**: Dual-series SVG throughput chart with `Area` / `Bars` toggle, `60s` / `120s` history window, Peak/Avg readout, auto-scaled Y-axis, and hover tooltip.
- **Vitals Strip**: Live network Down/Up speeds, Host OS & hostname, CPU load %, memory usage, and disk free/total with loading skeletons until the first Socket.IO payload arrives.
- **Active Operations**: Grouped Aria2 downloads and Rclone uploads with progress bars (including indeterminate state when `progress === -1`).
- **Upload Log Stream**: Live Socket.IO tail with `All` / `Info` / `Warn` / `Error` filter chips, Pause auto-scroll, Copy visible logs, and inline-confirmed Clear.
- **Tracker Health Engine**: Loaded vs. stable tracker counts, **Enhance All** (`POST ./api/enhance-all`), and **Cleanup Dead** (`POST ./api/tracker-cleanup`).
- **Tabbed Cloud Slide-Over Drawer**: Manage **Destinations** (toggle ON/OFF, Test, inline Delete), **Add** targets, and edit **`rclone.conf`** live.
- **4 Obsidian Accent Themes**: Persisted in `localStorage` under `nexly-theme` (Sky/Amber default, Violet/Rose, Emerald/Cyan, Indigo/Sky).
- **Non-Blocking UX & Safety**: Toast notifications and inline confirmations (no `alert()`/`confirm()`), multi-resolution responsive layout (`320px`–`1920px+`, touch chart inspect, safe-area insets, drawer scroll lock), `prefers-reduced-motion` support, and HTML escaping on dynamic content.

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
| `CORS_ORIGIN` | `false` | Optional allowed CORS origin (disabled by default) |
| `LOG_FILE` | `/logs/upload.log` | Path to Aria2 upload log file (falls back to `./aria2/upload.log`) |
| `CLOUD_DEST_FILE` | `/config/cloud-destinations.json` | Path to cloud destinations JSON |
| `DISK_PATH` | `/data` | Path used for disk usage metrics (falls back to `/logs`) |

---

## Repository & Documentation

For full stack deployment, Nginx mTLS setup, and architecture details:
[https://github.com/Akai-Abd/Aria-Ariang-Server](https://github.com/Akai-Abd/Aria-Ariang-Server)
