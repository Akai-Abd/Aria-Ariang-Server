# Nexly Live — Unified Control-Plane Shell Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` to implement this plan task-by-task.

**Goal:** Implement the approved Option B (**Unified Control-Plane Shell**) across `dashboard/server.js` (minimal additive fix) and `dashboard/public/index.html` with full tests and headless Chromium visual verification.

**Architecture:** Single self-contained `dashboard/public/index.html` preserving Precision Obsidian design tokens, zero dependencies, and subpath-safe `./api/*` calls. Minor additive change in `dashboard/server.js` exposes `gid` on `activeTransfers.downloads` and returns `-1` for indeterminate progress when `totalLength === 0`.

**Global Constraints:**
- Preserve all existing Socket.IO event names (`connect`, `disconnect`, `reconnect_attempt`, `update`, `logs:init`, `log`, `logs:cleared`) and relative `./api/*` endpoints.
- Preserve `nexly-theme` localStorage keys (`cyan-pink`, `purple-magenta`, `matrix-green`, `tron-blue`).
- Zero native `alert()` or `confirm()` anywhere in `dashboard/public/index.html`.
- Keep zero horizontal overflow across `320px` to `1920px+` and `≤2` compact header rows on mobile (`≤640px`).
- Keep `--text-dim` at WCAG AA contrast (`#90909a` or brighter) on dark surfaces; no hardcoded low-contrast `#52525b` axis text.
- No edits to `ariang/`, Dockerfiles, Nginx configs, or `package.json`.

**Spec:** `docs/superpowers/specs/2026-12-25-nexly-unified-control-plane-design.md`

---

### Task 1: Expose `gid` and indeterminate progress (`-1`) on Aria2 tasks in `dashboard/server.js`
**Files:** `dashboard/server.js`, `dashboard/test/server.test.js`
- In `fetchStats()` (`activeTransfers.downloads`), add `gid: task.gid` and compute `progress: total > 0 ? Math.min(100, (completed / total) * 100) : -1` (handling `NaN`/missing safely).
- In `normalizeAria2Task()`, change `progress: total > 0 ? Math.min(100, (completed / total) * 100) : 0` to `: -1`.
- Keep all other response fields identical and backward-compatible.
- Add a focused test in `dashboard/test/server.test.js` verifying `totalLength: '0'` yields `progress: -1` and `gid` is present.
- Run `cd dashboard && npm test` and verify all tests pass. Commit changes.

---

### Task 2: Rewrite `dashboard/public/index.html` CSS, HTML, and JS for Option B Unified Control-Plane Shell
**Files:** `dashboard/public/index.html`
Implement the full cohesive single-file Option B update cleanly (single file avoids multi-task merge churn and ensures CSS/HTML/JS IDs and ARIA bindings stay 100% consistent):
1. **CSS (`<style>`):**
   - Lift `--text-dim: #90909a`, add semantic `--ok-text: #86efac`, `--warn-text: #fde68a`, `--danger-text: #fca5a5`, `--chart-axis: #8a8a94`; remove raw inline hex colors from HTML/JS.
   - Clean 2-zone header (Brand + Services with `↗` indicators + mobile `.service-group` right-edge fade mask; compact right actions: `Control Center` button with queue & quota badges, `Theme`, `Live · 2s`).
   - Mobile `≤640px` header: **2 compact rows** (`Row 1`: Brand + `Control Center` + `Theme` + `Live` dot/pill; `Row 2`: fade-masked scrollable Services strip).
   - Remove fake static Host progress bar; add clean `.vital-status-line` for live service count. Make Disk card clickable (`button`-styled or interactive card with focus-visible ring).
   - Unified `#controlDrawer` (`width: min(540px, 100vw)`, `100vw` on `≤640px`) with consistent `--surface-inset` item cards across all 5 tabs (`Tasks`, `Queue`, `History`, `Cloud`, `rclone.conf`).
   - Consolidated Maintenance & Trackers footer inside the right-hand `Active Operations` card; clean button hierarchy reserving `.btn-accent` for primary CTAs (`Control Center`, `+ Add URL`, `Add`, `Retry All`, `Save Config`).
   - Ordered responsive cascade (`1200px` → `1080px` → `768px` → `640px` → `380px` → `340px` → `max-height: 520px` → `pointer: coarse` → `prefers-reduced-motion`).
   - Stale-data visual dimming (`.is-stale .stale-dim`), inline error banner with Retry button (`.inline-error`), skeleton rows (`.skeleton-row`), toast close button (`.toast-close`).
2. **HTML (`<body>`):**
   - Semantic landmarks, `aria-label`s, `(opens in new tab)` sr-only spans on external links.
   - Single `#controlDrawer` (`role="dialog"`, `aria-modal="true"`, `aria-labelledby="controlDrawerTitle"`), 5 linked `role="tab"`/`aria-controls` + `role="tabpanel"`/`aria-labelledby` panels (`Tasks`, `Queue`, `History`, `Cloud`, `rclone.conf`).
   - Move **Cloud Quotas** summary above **Destinations** inside the `Cloud` tab.
   - Replace hardcoded `/downloads` copy in Queue tab with `/data`.
   - Wrap `Add Task` and `Cloud → Add` in `<form>` elements for `Enter` submission.
   - Add `Sync` filter chip and `#logSearchInput` to Upload Log Stream; add `aria-pressed` on segmented buttons.
   - Add `+ Add URL` CTA in `Active Operations` header and consolidated Tracker & Maintenance section with inline relative timestamps (`#maintBackupPill`, `#maintTrackerPill`).
   - Keep `id="conn-status"`, `id="diskGuardBanner"`, `id="toastStack"`, `id="themeSwitcherBtn"`, `id="themePanel"`, and all vital IDs clean.
3. **JS (`<script>`):**
   - Reusable `openControlDrawer(tab)` / `closeControlDrawer()` with focus trap (`Tab`/`Shift+Tab`), `main.app.inert = true` while open, initial focus inside drawer, focus restoration to trigger; `Escape` closes drawer or theme popover.
   - Keyboard arrow navigation + `aria-checked` + active checkmark inside `#themePanel`.
   - Unified `armInlineConfirm()` replacing **all** native `confirm()` calls (`Queue → Delete`, `History → Clear`, `Clear Logs`, `Delete Destination`, and active/waiting/ops `Remove`). Zero `alert()` or `confirm()`.
   - Full `try/finally` busy/disabled state management on every mutating button.
   - Explicit loading skeletons + inline error banner with **Retry** button on `loadTasks`, `loadUploadQueue`, `loadHistory`, `loadCloudDestinations`, `loadCloudQuotas`, `loadMaintenanceStatus` (zero silent `catch (_) {}`).
   - Chart accuracy: separate `peakDownBps` / `peakUpBps`, auto-unit formatting (`KB/s` below `1 MB/s`, `MB/s` otherwise), clickable Down/Up legend toggles (`showDown`/`showUp`).
   - Shared `renderProgressBar(progress, colorVar)` producing `role="progressbar"` + `aria-valuenow`/`valuemin`/`valuemax` + indeterminate state when `progress === -1` in BOTH `Active Operations` and `Tasks`.
   - Inline `Pause` / `Remove` buttons on `Active Operations` downloads when `t.gid` is present; actionable empty states (`+ Add URL / Magnet` button, `Add Destination` button).
   - Log stream: `Sync` chip + text search filter + incremental append for single new lines (rebuild only when filtering/initializing/truncating).
   - `rclone.conf` dirty-state badge (`Unsaved changes`) and inline confirm guard when switching away/closing drawer while dirty.
   - Offline stale-data dimming + `Last update` relative timestamp; relative timestamp helper `formatRelativeTime(iso)` for maintenance pills (`just now`, `2h ago`, `3d ago`); error toasts stay 8s with manual dismiss button.
- Run `node --check` on extracted `<script>` and `cd dashboard && npm test`. Commit changes.

---

### Task 3: Headless Chromium Visual, Responsive & Functional Verification
- Start a local mocked Node preview server serving `dashboard/public/index.html` with realistic data (active downloads, indeterminate magnet fetch, active rclone upload, failed/stranded queue items, history entries, cloud quotas with >90% warning, `backup.log`/`tracker.log` `updatedAt` timestamps, disk guard toggle, and offline/error state).
- Drive installed `/usr/bin/google-chrome` via CDP (or lightweight Node WebSocket script) across `320×568`, `390×844`, `768×1024`, `1024×768`, `1440×900`, `1920×1080` asserting:
  - Zero JS errors / console errors
  - Zero horizontal overflow (`scrollWidth <= innerWidth`)
  - Mobile (`390×844`) header height compact (2 rows)
  - Control Center drawer open/tab switch/focus trap/`Escape` close/focus restore
  - Inline confirm works with zero native dialogs
  - Offline / error retry banners visible when API fails
  - Save screenshots (`390×844`, `1440×900`, `1440×900` drawer open) to scratch directory and inspect every screenshot visually with `read_file`.
- Fix any visual/layout/functional issue found, re-verify, clean up temp preview server.
