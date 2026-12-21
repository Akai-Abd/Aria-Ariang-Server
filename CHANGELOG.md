# Changelog

All notable changes to this project are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses [Semantic Versioning](https://semver.org/).

## [1.4.1] - 2026-12-22

### Fixed
- **Mobile & multi-resolution responsive layout in Nexly Live** (`645a4cf`): Moved `OPS SUITE ADDITIONS` base rules above the `@media` breakpoints, removed duplicate vertical margins on `.disk-guard-banner` and `.maint-strip`, and switched the `≤640px` mobile header to a 6-column CSS Grid so all 5 action buttons (`Tasks`, `Queue`, `History`, `Cloud`, `Theme`) and badges remain visible down to `320px` without overflow.
- **Ops Suite drawer responsive internals** (`645a4cf`): Replaced inline `style="width:auto;"` selects with reusable responsive classes (`.ops-add-row`, `.ops-toolbar`, `.ops-toolbar-actions`, `.ops-filter-row`, `.ops-filter-group`, `.ops-select`), protected `.ops-item-hdr` badges with `flex-shrink: 0`, collapsed History KPIs cleanly on narrow phones (`≤380px` / `≤340px`), tightened short-landscape (`max-height: 520px`) drawer padding, and added `min-height: 40px` touch sizing for inputs/selects under `pointer: coarse`.
- **Unified drawer scroll lock & `Escape` handling** (`645a4cf`): Added `syncDrawerScrollLock()` and `closeThemePanel()` so `#cloudDrawer` and `#opsDrawer` share `drawer-open` background scroll locking, close each other and `#themePanel` when opened, and both close on `Escape`.

## [1.4.0] - 2026-12-22

### Added
- **Failed upload queue & stranded retry manager** (`6681ebd`): `script/upload.sh` records failed uploads in `aria2/upload-queue.json` and clears them on full success; Nexly Live scans `/downloads` for stranded items and exposes `GET /api/uploads/queue`, `POST /api/uploads/retry` (all destinations or single remote), and `DELETE /api/uploads/stranded` with strict path traversal and symlink protection.
- **Transfer history & analytics ledger** (`6681ebd`): `script/upload.sh` appends JSONL records (auto-rotated at 1 MB) to `aria2/history.jsonl` with bytes, duration, average speed, destination, status, and error; dashboard adds `GET/DELETE /api/history` and a filterable **History** tab (24h / 7d / all-time totals and per-remote success rate).
- **Cloud storage quotas** (`6681ebd`): `GET /api/cloud/quota` queries Rclone RC `operations/about` across every enabled destination (10 min cache, `?refresh=true`), displays usage bars in the Cloud drawer, flags remotes at `>= 90%`, and gracefully marks unsupported remotes.
- **Disk space guard & auto-pause** (`6681ebd`): Monitors `DISK_PATH` via `statfs`; pauses Aria2 (`aria2.pauseAll`) below `DISK_GUARD_MIN_FREE_GB` (default `2`) and auto-resumes with `+0.5 GB` hysteresis when `DISK_GUARD_AUTO_RESUME=true` (only if the guard paused Aria2). Exposes `GET /api/disk-guard` and `stats.diskGuard`.
- **Interactive task controls** (`6681ebd`): Added **Tasks** tab in Nexly Live (`GET /api/tasks`, `POST /api/tasks/add`, `POST /api/tasks/:action` for `pause`, `unpause`, `remove`, `remove-result`, `pause-all`, `unpause-all`) with Active / Waiting / Stopped views.
- **Backup retention, restore script & maintenance strip** (`6681ebd`): `script/backup.sh` prunes `YYYYMMDD` snapshots older than `BACKUP_KEEP_DAYS` (default `14`); added `script/restore.sh` (`--list`, `<YYYYMMDD>`, `--dry-run`, `--yes`); dashboard adds `GET /api/maintenance/status`, `POST /api/maintenance/backup`, and `POST /api/maintenance/trackers`.
- **Modular dashboard backend** (`6681ebd`): Extracted `dashboard/lib/{state,ops,backup}.js` with zero new npm dependencies and unit tests in `dashboard/test/ops.test.js`.

### Fixed
- **Subfolder targeting bug in `script/upload.sh`** (`89c2998`): Resolves target paths from Aria2 RPC `.result.dir` (or `$DOWNLOAD_PATH` directly for single-file tasks), preserves relative subfolder paths on cloud remotes, and refuses to delete multi-file folders when RPC dir is unavailable.
- **Real tracker health diff in `/api/tracker-health`** (`89c2998`): Diffs Aria2's loaded `bt-tracker` list against NewTrackon instead of returning hardcoded `dead: 0`; classifies loaded trackers as `unknown` when NewTrackon is unreachable.
- **Backup staging ownership & verification** (`f6ce030`): `script/backup.sh` chowns its staging dir to `PUID:PGID` for non-root `rclone` and verifies uploaded files via `operations/list`.

### Changed
- Mounted `./aria2:/aria2-state:rw` and changed `./downloads:/data:rw` on `nexly-dashboard` in `docker-compose.yml`; updated `dashboard/Dockerfile` to copy `lib/`.
- Added `BACKUP_KEEP_DAYS`, `DISK_GUARD_MIN_FREE_GB`, and `DISK_GUARD_AUTO_RESUME` optional variables to `.env.example` and seeded state files in `setup.sh`.
- Untracked runtime data files `aria2/history.jsonl` and `aria2/upload-queue.json` in `.gitignore` so VPS `git pull` stays clean.

### Upgrade Notes (from v1.3.1)
1. Pull changes and run `./setup.sh` to ensure `aria2/{history.jsonl,upload-queue.json,backup.log,tracker.log}` exist with mode `600`.
2. Pull and recreate containers:
   ```bash
   docker compose -f docker-compose.yml pull
   docker compose -f docker-compose.yml up -d --remove-orphans
   ```
3. Optional: add `BACKUP_KEEP_DAYS`, `DISK_GUARD_MIN_FREE_GB`, and `DISK_GUARD_AUTO_RESUME` to `.env` if you want to override defaults.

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
