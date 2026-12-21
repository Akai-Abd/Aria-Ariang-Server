# Changelog

All notable changes to this project are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses [Semantic Versioning](https://semver.org/).

## [1.3.0] - 2026-12-21

### Breaking Changes
- **FileBrowser migrated to FileBrowser Quantum** (`dcaddf7`): Replaced `filebrowser/filebrowser` (`filebrowser.db` + `settings.json`) with `ghcr.io/gtsteffaniak/filebrowser:stable-slim` configured via `filebrowser-data/config.yaml` and SQLite at `filebrowser-data/filebrowser.sqlite`. Existing deployments must initialize `filebrowser-data/config.yaml` (via `./setup.sh` or `filebrowser-config.yaml.example`) and recreate users/settings.
- **Rclone Web UI moved to dedicated subdomain** (`52a7d69`): Upgraded `rclone/rclone` from `1.73` to `1.76.1` and switched from removed `--rc-web-gui` to `rclone gui` (GUI on `:5580`, RC API on `:5572`). Nginx now serves it at `https://rclone.nexly.dpdns.org/` with `/rclone-api/` proxied to `:5572` and redirects `/rclone/` there. Requires DNS for `rclone.<domain>`, a wildcard TLS certificate, and an Nginx reload.

### Added
- `filebrowser-config.yaml.example` template for FileBrowser Quantum (`baseURL: "/download"`, `minLength: 10`, `signup: false`, trusted Docker proxy CIDRs) (`dcaddf7`).
- Post-upload `.torrent` metadata cleanup via Aria2 JSON-RPC (`resolve_torrent_file` in `script/upload.sh`), respecting `delete-dot-torrent` in `script.conf` (`28419e3`).
- Configurable `curl` connect and max-time timeouts (`CURL_CONNECT_TIMEOUT=10`, `CURL_START_MAX_TIME=60`, `CURL_STATUS_MAX_TIME=30`) in `script/upload.sh` to prevent hung uploads (`28419e3`).
- `start_period: 15s` and `/download/health` curl healthcheck for the `filebrowser` container (`dcaddf7`).

### Changed
- Upgraded `rclone/rclone` to `1.76.1` and updated `aria2-nginx.conf` to host `rclone gui` on `rclone.nexly.dpdns.org` with pre-populated `?url=` on `/login` (`52a7d69`).
- Updated `setup.sh`, `.gitignore`, `docker-compose.yml`, `README.md`, and `DEPLOYMENT.md` for `filebrowser-data/` and `filebrowser-config.yaml.example` (`dcaddf7`).
- Increased Aria2 `rpc-max-request-size` from `10M` to `50M` in `aria2/aria2.conf.example` (`28419e3`).

### Upgrade Notes (from v1.2.3)
1. Add a DNS record for `rclone.<domain>` (proxied) and ensure `certs/aria2.pem` covers `*.<domain>`.
2. Pull changes and run `./setup.sh` to seed `filebrowser-data/config.yaml` and apply permissions (`750` on `filebrowser-data`, `600` on config/DB).
3. Update `aria2/aria2.conf` if you want `rpc-max-request-size=50M`.
4. Recreate the stack and reload Nginx:
   ```bash
   docker compose -f docker-compose.yml pull
   docker compose -f docker-compose.yml up -d --remove-orphans
   ```
5. Recreate any custom FileBrowser users/permissions in FileBrowser Quantum. Note that `baba2580/aria2-pro` and `baba2580/nexly-dashboard` container source code did not change in this release.

## [1.2.3] - 2026-12-21

### Fixed
- Fixed `cloud-destinations.json` writes on single-file bind mounts (`3ad0923`).

### Changed
- Set default rclone Google Drive upload cutoff to `1000T` (`bddeb6a`).
- Updated documented public IP address (`eba3806`).
- Bumped release references to `v1.2.3` (`fb5ad22`).
