# Nexly Ops Suite Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the 7 approved Nexly Live & script operational features (shared state mounts, failed upload queue & retry, cloud quota, disk guard, transfer history ledger, interactive Aria2 task controls, backup retention/restore & maintenance controls).

**Architecture:** Shell scripts (`script/upload.sh`, `script/backup.sh`, new `script/restore.sh`) share `./aria2/` state files (`upload-queue.json`, `history.jsonl`, `backup.log`, `tracker.log`) with `nexly-dashboard`. Dashboard backend logic is extracted into a clean `dashboard/lib/` module (`state.js`, `ops.js`, `backup.js`) wired into `dashboard/server.js`, with matching Precision Obsidian UI controls in `dashboard/public/index.html`.

**Tech Stack:** Bash + `jq` + `curl`, Node 22 (`express`, `socket.io`, `axios`, `node:test`), vanilla HTML/CSS/JS.

**Spec:** [2026-12-22-nexly-ops-suite-design.md](../specs/2026-12-22-nexly-ops-suite-design.md)

## Global Constraints
- Zero new npm dependencies; no Docker socket in `nexly-dashboard`.
- Keep backups sanitized (redact `rpc-secret`, omit `bt-tracker`, never back up `.env` or `rclone.conf`).
- Enforce strict path containment inside `/downloads` (scripts) and `DISK_PATH` (dashboard) for every retry/delete action.
- Preserve existing `server.js` exports, API shapes, and all existing tests.
- Follow Precision Obsidian theme tokens in `dashboard/public/index.html`.

## Review Focus
- Path traversal or symlink escape on `POST /api/uploads/retry` and `DELETE /api/uploads/stranded` → must reject with 400 and never delete outside `DISK_PATH`.
- `operations/about` returning unsupported/error on a remote (e.g. S3/B2/local) → must report `supported: false` cleanly without failing other remotes or breaking the response.
- Disk space guard oscillating near threshold → +0.5 GB hysteresis prevents rapid pause/unpause flapping, and guard never unpauses Aria2 if the user manually paused it.
- Corrupt or empty `upload-queue.json` / `history.jsonl` → dashboard and `upload.sh` degrade cleanly to empty state instead of crashing.
- `BACKUP_KEEP_DAYS` pruning in `script/backup.sh` → only prune `^[0-9]{8}$` snapshot directories older than cutoff, never non-snapshot siblings in `Aria2Backups/`.

---

### Task 1: Shared State Mounts, Env Config & Dockerfile
**Files:**
- Modify: `docker-compose.yml`
- Modify: `.env.example`
- Modify: `setup.sh`
- Modify: `dashboard/Dockerfile`
- [ ] Mount `./aria2:/aria2-state:rw` and `./downloads:/data:rw` on `nexly-dashboard`, pass `DISK_GUARD_MIN_FREE_GB`, `DISK_GUARD_AUTO_RESUME`, `BACKUP_KEEP_DAYS`, `BACKUP_DEST`, `ARIA2_STATE_DIR=/aria2-state`.
- [ ] Add `BACKUP_KEEP_DAYS=14`, `DISK_GUARD_MIN_FREE_GB=2`, `DISK_GUARD_AUTO_RESUME=true` (commented optional defaults) to `.env.example`.
- [ ] Pre-create `aria2/upload-queue.json` (`{"items":[]}`), `aria2/history.jsonl`, `aria2/backup.log`, `aria2/tracker.log` in `setup.sh` with `chmod 600` and `chown`.
- [ ] Add `COPY --chown=node:node lib ./lib` to `dashboard/Dockerfile`.

### Task 2: Upload Queue & History Ledger in `script/upload.sh`
**Files:**
- Modify: `script/upload.sh`
- Test: `test/scripts.test.sh`
- [ ] Write failing smoke tests: failed upload appends failed entry to `UPLOAD_QUEUE_FILE` and `HISTORY_FILE`; successful upload appends success entry to `HISTORY_FILE` and removes matching entry from `UPLOAD_QUEUE_FILE`; `HISTORY_FILE` rotates above 1 MB.
- [ ] Run `bash test/scripts.test.sh` (verify RED).
- [ ] Implement `record_history()` (JSONL via `jq -cn`, rotated at 1 MB) and `upsert_queue_failure()` / `remove_queue_entry()` (atomic tmp+mv via `jq`) in `script/upload.sh` inside its existing `flock`, tracking per-destination duration/bytes/avgBps/status/error.
- [ ] Run `bash test/scripts.test.sh` (verify GREEN).

### Task 3: Backup Retention (`script/backup.sh`) & Restore Script (`script/restore.sh`)
**Files:**
- Modify: `script/backup.sh`
- Create: `script/restore.sh`
- Test: `test/scripts.test.sh`
- [ ] Write failing smoke tests: `backup.sh` prunes date-stamped (`YYYYMMDD`) folders older than `BACKUP_KEEP_DAYS` while keeping newer folders and ignoring non-date entries; `restore.sh --list` lists available snapshots; `restore.sh <YYYYMMDD> --yes` pulls snapshot, creates `.bak` files, and restores with `chmod 600`.
- [ ] Run `bash test/scripts.test.sh` (verify RED).
- [ ] Implement `prune_old_backups()` in `script/backup.sh` and create `script/restore.sh` (`--list`, `<YYYYMMDD>`, `--dry-run`, `--yes`).
- [ ] Run `bash -n script/*.sh && bash test/scripts.test.sh` (verify GREEN).

### Task 4: Dashboard Modular Backend (`dashboard/lib/`)
**Files:**
- Create: `dashboard/lib/state.js` (safe path resolution, JSONL read/append/rotate, queue read/write, history summary aggregation, log tail status parser)
- Create: `dashboard/lib/ops.js` (stranded `/data` scanner, disk guard state machine with hysteresis, cloud quota fetcher with 10 min cache)
- Create: `dashboard/lib/backup.js` (Node Rclone RC backup runner mirroring `backup.sh` + snapshot pruning)
- Test: `dashboard/test/ops.test.js`
- [ ] Write failing unit tests covering path traversal rejection, symlink escape rejection, corrupt JSON/JSONL handling, history aggregation (24h/7d/all-time & per-remote success rate), disk guard pause/hysteresis/manual-pause preservation, cloud quota unsupported remote handling, and backup snapshot pruning filter (`YYYYMMDD` only).
- [ ] Run `node --test dashboard/test/ops.test.js` (verify RED).
- [ ] Implement `dashboard/lib/state.js`, `dashboard/lib/ops.js`, `dashboard/lib/backup.js`.
- [ ] Run `node --test dashboard/test/ops.test.js` (verify GREEN).

### Task 5: Wire New API Routes into `dashboard/server.js`
**Files:**
- Modify: `dashboard/server.js`
- Test: `dashboard/test/server.test.js`
- [ ] Write failing integration tests for:
  - `GET /api/uploads/queue` & `POST /api/uploads/retry` & `DELETE /api/uploads/stranded`
  - `GET /api/cloud/quota`
  - `GET /api/history` & `DELETE /api/history`
  - `GET /api/tasks` & `POST /api/tasks/add` & `POST /api/tasks/:action` (`pause`/`unpause`/`remove`/`remove-result`)
  - `GET /api/maintenance/status`, `POST /api/maintenance/backup`, `POST /api/maintenance/trackers`
  - Disk guard status emitted inside `stats.diskGuard`
- [ ] Run `npm --prefix dashboard test` (verify RED).
- [ ] Wire routes & disk guard check into `dashboard/server.js` with strict input validation and atomic state updates.
- [ ] Run `npm --prefix dashboard test` (verify GREEN).

### Task 6: Dashboard UI in `dashboard/public/index.html`
**Files:**
- Modify: `dashboard/public/index.html`
- [ ] Add Disk Guard warning banner when paused by guard.
- [ ] Add **Tasks** panel upgrades: **Add URI / Magnet** modal, Active / Waiting / Stopped tabs, per-task Pause / Resume / Remove controls.
- [ ] Add **Stranded / Failed Uploads** panel with Retry All, per-item Retry (with destination selector), and Delete (with confirm).
- [ ] Add **Cloud Quota** progress bars + >90% warning inside Cloud drawer (`Destinations` tab) + refresh button.
- [ ] Add **History** drawer/tab with 24h / 7d / All-Time stats, per-remote success rate, destination/status filter, and Clear button.
- [ ] Add **Maintenance** strip (Backup & Tracker last-run status badges + **Run Backup Now** & **Refresh Trackers Now** buttons).

### Task 7: Full Verification & Summary
- [ ] Run `bash -n setup.sh deploy.sh check.sh script/upload.sh script/clean.sh script/delete.sh script/backup.sh script/restore.sh script/tracker.sh script/core test/scripts.test.sh`.
- [ ] Run `bash test/scripts.test.sh`.
- [ ] Run `npm --prefix dashboard test`.
- [ ] Check inline JS syntax in `dashboard/public/index.html`.
- [ ] Inspect `git status` and `git diff --stat`.
