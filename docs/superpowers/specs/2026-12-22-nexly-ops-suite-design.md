# Nexly Ops Suite Design

**Date:** 2026-12-22
**Status:** Approved

## Intent & Why
Turn Nexly Live and its shell automation from a read-only monitor into a resilient, self-healing download/upload control plane tailored for low-RAM (1–2 GB) VPS instances — without adding new npm dependencies or mounting the Docker socket.

## Goals
1. **Shared State & Compose:** Mount `./aria2:/aria2-state:rw` and `./downloads:/data:rw` on `nexly-dashboard`; document new env vars in `.env.example` and ensure `setup.sh` pre-creates state files safely.
2. **Failed Upload Queue & Retry Manager:** Persist failed uploads from `script/upload.sh` into `upload-queue.json`, detect stranded completed items in `/data`, and let the dashboard retry (all or single remote) or delete them safely via Rclone RC.
3. **Cloud Storage Quota & Multi-Remote Health:** Query Rclone RC `operations/about` across every enabled destination (cached 10 min, manual refresh), displaying Total/Used/Free bars and a >90% warning badge.
4. **Disk Space Guard & Auto-Pause:** Monitor `DISK_PATH` via native `statfs`; pause Aria2 (`aria2.pauseAll`) below `DISK_GUARD_MIN_FREE_GB` (default `2`), auto-resume with +0.5 GB hysteresis when `DISK_GUARD_AUTO_RESUME=true` (only if the guard paused it).
5. **Transfer History & Analytics Ledger:** Append structured JSON lines (`history.jsonl`, rotated at 1 MB) for each upload attempt outcome; expose summary totals (24h/7d/all-time bytes, per-remote success rate) and a filterable History view.
6. **Interactive Task Controls:** Add URI/Magnet submission (`aria2.addUri`), Waiting/Stopped queue tabs (`tellWaiting`, `tellStopped`), and per-task Pause/Resume/Remove controls directly in Nexly Live.
7. **Backup Retention, Restore Script & Maintenance Controls:** Prune snapshots older than `BACKUP_KEEP_DAYS` (default `14`) in `script/backup.sh`, add `script/restore.sh` (list, pull, preview diff, `.bak` backup, restore with `chmod 600`), expose `backup.log`/`tracker.log` last-run status in the dashboard, and add **Run Backup Now** + **Refresh Trackers Now** actions (via Rclone RC and Aria2 JSON-RPC).

## Non-Goals / Anti-Goals
- No Docker socket mounted in `nexly-dashboard`.
- No new npm dependencies (use Node 22 built-ins + existing `axios`, `express`, `socket.io`).
- No breaking changes to existing API response shapes or non-secret backup sanitization (`BACKUP_ENCRYPT_PASS` omitted for this release — keeping sanitized configs only per current behavior).
- No webhook/notification engine or per-destination routing rules in this batch.

## Approaches Considered
- **Monolith inside `dashboard/server.js`:** Fast to write, but `server.js` is already ~940 lines; adding 6 subsystems would exceed 1,600+ lines and complicate isolated testing.
- **Modular `dashboard/lib/` + minimal `server.js` wiring (Chosen):** Small, pure, dependency-injected modules (`dashboard/lib/ops.js`, `dashboard/lib/backup.js`, `dashboard/lib/state.js`) keep `server.js` clean, testable with `node --test`, and zero-dependency. Update `dashboard/Dockerfile` to copy `lib/`.

## Key Design Decisions & Defaults
- **Backup secrets call:** Stay non-secret/sanitized (`rpc-secret` redacted, `bt-tracker` stripped), matching existing `script/backup.sh`.
- **Single-writer safety:** `upload.sh` appends to `history.jsonl` and updates `upload-queue.json` **inside its existing `flock`**. Dashboard updates `upload-queue.json` atomically (`atomicWriteFile`) and guards manual retries per path so concurrent retries don't collide.
- **Path safety:** Every retry/delete path under `/data` is normalized with `path.resolve` and verified strictly inside `DISK_PATH` (rejecting traversal, symlinks outside root, `.` / `..`, and dotfiles like `.aria2-backup-*`).
- **Low-RAM safety:** Quota cache TTL 10 min; disk guard runs on existing 10s throttle; `history.jsonl` capped at 1 MB; UI polls lazily for inactive tabs.
- **Env defaults:** `DISK_GUARD_MIN_FREE_GB=2`, `DISK_GUARD_AUTO_RESUME=true`, `BACKUP_KEEP_DAYS=14`, `BACKUP_DEST=""` (falls back to first enabled remote + `:Aria2Backups`).
