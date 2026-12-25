# Aria2 Pro (`baba2580/aria2-pro`)

A high-performance **Aria2** image (`p3terx/aria2-pro` base) with an integrated **s6 `crond` service** for automated daily BitTorrent tracker refreshes and secret-redacted config backups, plus multi-architecture support (`linux/amd64`, `linux/arm64`).

Part of the [Aria-AriaNg Server](https://github.com/Akai-Abd/Aria-Ariang-Server) stack (`v1.4.1`).

---

## Features

- **High-Speed Downloads**: Multi-connection segmented HTTP/HTTPS/FTP/SFTP/BitTorrent downloads.
- **Automated Multi-Cloud Uploads**: Hooks into `/config/script/upload.sh` to upload finished downloads via Rclone RC API (no Docker socket mount required).
- **Safe Cleanup & Retries**: Uses `flock` locking, stability wait, configurable `curl` timeouts, backoff retries, post-upload `.torrent` metadata cleanup (respecting `delete-dot-torrent` in `script.conf`), and deletes local files **only** when every enabled destination succeeds.
- **Built-in `crond` (s6 service)**:
  - `03:00` daily — `/config/script/backup.sh` (uploads sanitized config backup to cloud)
  - `04:00` daily — `/config/script/tracker.sh /config/aria2.conf RPC` (refreshes BT trackers via hardened `jq` JSON-RPC)
- **Secure JSON-RPC**: Token-protected RPC endpoint (`RPC_SECRET`).
- **Multi-Arch**: Native builds for `amd64` and `arm64` (Oracle Cloud Ampere A1, Raspberry Pi, AWS Graviton).

---

## Quick Start

### Docker Compose (Recommended)

```yaml
services:
  aria2-pro:
    image: baba2580/aria2-pro:latest
    container_name: aria2-pro
    restart: unless-stopped
    environment:
      - RPC_SECRET=your_secret_token
      - PUID=1000
      - PGID=1000
      - TZ=UTC
      - RCLONE_RC_URL=http://rclone:5572
      - RCLONE_USER=admin
      - RCLONE_PASS=your_rclone_password
      - BACKUP_DEST=
    volumes:
      - ./aria2:/config
      - ./script:/config/script
      - ./downloads:/downloads
      - ./cloud-destinations.json:/config/cloud-destinations.json:ro
    mem_limit: 512m
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://127.0.0.1:6800/jsonrpc --post-data='{\"jsonrpc\":\"2.0\",\"id\":\"hc\",\"method\":\"aria2.getVersion\",\"params\":[\"token:'\"$$RPC_SECRET\"'\"]}' | grep -q '\"version\"' || exit 1"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 15s
```

### Docker CLI

```bash
docker run -d \
  --name aria2-pro \
  -p 6800:6800 \
  -e RPC_SECRET=your_secret_token \
  -e PUID=1000 \
  -e PGID=1000 \
  -e TZ=UTC \
  -e RCLONE_RC_URL=http://rclone:5572 \
  -e RCLONE_USER=admin \
  -e RCLONE_PASS=your_rclone_password \
  -v "$(pwd)/aria2:/config" \
  -v "$(pwd)/script:/config/script" \
  -v "$(pwd)/downloads:/downloads" \
  -v "$(pwd)/cloud-destinations.json:/config/cloud-destinations.json:ro" \
  baba2580/aria2-pro:latest
```

### Verify It Works

```bash
# 1. Check container status
docker ps --filter "name=aria2-pro" --format "table {{.Names}}\t{{.Status}}"
# Example output:
# NAMES       STATUS
# aria2-pro   Up 1 minute (healthy)

# 2. Verify JSON-RPC responds with your RPC_SECRET
curl -fsS http://127.0.0.1:6800/jsonrpc \
  -d '{"jsonrpc":"2.0","id":"1","method":"aria2.getVersion","params":["token:your_secret_token"]}'
# Example output:
# {"id":"1","jsonrpc":"2.0","result":{"enabledFeatures":[...],"version":"1.37.0"}}

# 3. Manually test tracker refresh or backup scripts inside the container
docker exec aria2-pro /config/script/tracker.sh /config/aria2.conf RPC
docker exec aria2-pro /config/script/backup.sh
```

---

## Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `RPC_SECRET` | *(required)* | Secret authorization token for JSON-RPC connections |
| `PUID` | `1000` | User ID for file permissions |
| `PGID` | `1000` | Group ID for file permissions |
| `TZ` | `UTC` | Server timezone (e.g., `Asia/Kolkata`, `America/New_York`) |
| `RCLONE_RC_URL` | `http://rclone:5572` | Rclone RC API URL used by `upload.sh` and `backup.sh` |
| `RCLONE_USER` | *(required for uploads)* | Rclone RC username |
| `RCLONE_PASS` | *(required for uploads)* | Rclone RC password |
| `BACKUP_DEST` | *(optional)* | Explicit backup target (defaults to first enabled remote + `:Aria2Backups`) |

---

## Repository & Documentation

For complete server setup, Nginx mTLS configuration, and architecture details:
[https://github.com/Akai-Abd/Aria-Ariang-Server](https://github.com/Akai-Abd/Aria-Ariang-Server)
