# Nexly Live (`/live/`) Precision Obsidian Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild `dashboard/public/index.html` into the approved **Precision Obsidian** UI with a dual-series SVG traffic chart, tracker Enhance button, log filter/pause/copy controls, and a tabbed Cloud slide-over drawer.

**Architecture:** Single self-contained HTML/CSS/vanilla-JS file (`dashboard/public/index.html`) served directly by `dashboard/server.js` under `/live/` with zero build step and zero backend changes. All Socket.IO and relative `./api/*` contracts remain identical.

**Tech Stack:** HTML5, CSS Custom Properties (Grid/Flexbox), Vanilla ES2022 JS, inline SVG, existing `/socket.io/socket.io.js`.

**Spec:** `docs/superpowers/specs/2026-12-21-live-precision-obsidian-design.md`

## Global Constraints
- Modify only `dashboard/public/index.html` (no edits to `dashboard/server.js`, `docker-compose.yml`, `aria2-nginx.conf`, or `package.json`).
- Zero build steps, zero frontend frameworks, zero new npm dependencies.
- All REST calls use relative paths (`./api/...`); Socket.IO uses default `io()`.
- Header service links stay exact: Aria2 (`/`), Rclone (`/rclone/`), FileBrowser (`/download/`), Portainer (`/portainer/`).
- No native `alert()`, `confirm()`, or `prompt()` dialogs anywhere.
- No hardcoded placeholder hardware strings (`Ubuntu 24.04.3 LTS`, `Oracle Cloud Server`, `AMD EPYC`) or fabricated metrics (`loadavg`).
- No scanlines, neon `text-shadow` glows, or emoji button icons; honor `prefers-reduced-motion`.
- Escape all untrusted/dynamic strings (`escapeHtml` / `textContent`).
- Persist theme under `localStorage` key `nexly-theme` using existing keys: `cyan-pink` (Sky/Amber default), `purple-magenta` (Violet/Rose), `matrix-green` (Emerald/Cyan), `tron-blue` (Indigo/Sky).

## Review Focus
1. **XSS strings in transfer names, log lines, or cloud destinations** (`<img src=x onerror=alert(1)>`) render strictly as escaped text.
2. **All-zero or single-sample traffic history** yields valid finite SVG paths and tooltip readouts with zero `NaN` values.
3. **Indeterminate transfer (`progress: -1`) or missing payload branches** (`data.services`, `data.trackers`, `data.system.cpu.model`) render cleanly without `undefined` or stuck widths.
4. **Slow/failing API mutations** (`./api/enhance-all`, `./api/tracker-cleanup`, `DELETE ./api/logs`, `./api/cloud/*`) disable triggers while in-flight, always re-enable in `finally`, and display clear error toasts.
5. **Log buffer cap & pause behavior** retains at most 200 entries client-side, buffers new lines without auto-scrolling when paused, and never loses lines during pause/resume.

---

### Task 1: Precision Obsidian shell, theme tokens, header, vitals strip & toast/confirm primitives

**Files:**
- Modify: `dashboard/public/index.html`

**Interfaces:**
- Produces:
  - CSS variables on `:root` / `[data-theme]`: `--bg`, `--surface`, `--surface-elevated`, `--surface-inset`, `--border`, `--border-strong`, `--text`, `--text-muted`, `--text-dim`, `--accent-down`, `--accent-up`, `--ok`, `--warn`, `--danger`
  - `escapeHtml(value: unknown): string`
  - `formatSpeed(bps: number): string` (returns MB/s string to 1 decimal, e.g. `"18.4"`)
  - `formatByteSpeed(bps: number): string` (returns e.g. `"14.1 MB"`, `"0 B"`)
  - `showToast(message: string, level?: 'info' | 'success' | 'error'): void`
  - `armInlineConfirm(buttonEl: HTMLButtonElement, confirmLabel: string, onConfirm: () => Promise<void> | void, timeoutMs?: number): void`
  - `setTheme(themeName: string): void`
  - DOM hooks: `#conn-status`, `#svc-aria2`, `#svc-rclone`, `#svc-files`, `#svc-portainer`, `#down-speed`, `#up-speed`, `#os-name`, `#os-hostname`, `#cpu-cores`, `#cpu-model`, `#cpu-load-text`, `#cpu-bar`, `#ram-text`, `#ram-percent`, `#ram-bar`, `#disk-text`, `#disk-total`, `#disk-bar`, `#cloudMgrBtn`, `#themeSwitcherBtn`, `#themePanel`, `#toastStack`

- [ ] **Step 1: Replace `dashboard/public/index.html` document head, CSS tokens, and base layout**
  - Load `Inter` and `JetBrains Mono` from Google Fonts with crisp system fallbacks.
  - Define the 4 theme mappings (`cyan-pink` Sky `#38bdf8` / Amber `#f59e0b`, `purple-magenta` Violet `#a78bfa` / Rose `#fb7185`, `matrix-green` Emerald `#34d399` / Cyan `#22d3ee`, `tron-blue` Indigo `#818cf8` / Sky `#38bdf8`).
  - Style header bar, 5-column vitals strip (2-column below `1024px`, 1-column optional below `420px`), 2-column workspace (`minmax(0, 1.75fr) minmax(300px, 1fr)` desktop, stacked below `1024px`), skeleton pulse animation (disabled under `prefers-reduced-motion`), accessible `:focus-visible` outlines, toast stack, and natural vertical page scrolling (no `100vh` lock).
- [ ] **Step 2: Implement header bar, vitals strip markup, and core helpers**
  - Include skeleton classes on `#os-name`, `#os-hostname`, `#cpu-model`, `#ram-text`, `#disk-text` until the first Socket.IO `update` clears them.
  - Tuck `#themeSwitcherBtn` and anchored `#themePanel` dropdown cleanly inside the header action group (outside-click and `Esc` close).
  - Implement `escapeHtml`, `formatSpeed`, `formatByteSpeed`, `showToast` (auto-dismiss 4s, max 4 visible), `armInlineConfirm` (two-click confirm with automatic reset after 4s), and `setTheme` (falls back to `cyan-pink` if unknown saved value).
- [ ] **Step 3: Wire Socket.IO connection state, service badges, and vitals updates**
  - Handle `connect` (`Live · 2s`), `disconnect` (`Offline`), `reconnecting` / `reconnect_attempt` (`Reconnecting…`), preserving last-known stats.
  - Guard all nested reads (`data?.network`, `data?.system`, `data?.services`, `data?.trackers`) and apply danger bar color (`var(--danger)`) when CPU load or disk usedPercent exceeds `80`.
- [ ] **Step 4: Commit checkpoint (or proceed directly with Tasks 2–3 before single atomic commit of `index.html`)**
  - Note: Because all tasks modify the single file `dashboard/public/index.html`, keep clean logical task progression and commit once after Task 3 passes syntax & contract checks (single atomic change for the redesigned file).

---

### Task 2: Dual-series SVG traffic chart, Active Operations & Tracker Health

**Files:**
- Modify: `dashboard/public/index.html`

**Interfaces:**
- Consumes: `escapeHtml`, `formatSpeed`, `formatByteSpeed`, `showToast`, CSS accent vars from Task 1
- Produces:
  - `pushTrafficSample(downBps: number, upBps: number): void`
  - `renderTrafficChart(): void`
  - `renderTransfers(container: HTMLElement, items: Array<{name:string, progress:number, speed:number, size:string}>, colorVar: string): void`
  - `updateTrackerHealth(force?: boolean): Promise<void>`
  - DOM hooks: `#trafficChartSvg`, `#trafficPeak`, `#trafficAvg`, `#trafficTooltip`, `#download-list`, `#upload-list`, `#down-count`, `#up-count`, `#down-list-speed`, `#up-list-speed`, `#tracker-active`, `#tracker-dead`, `#enhance-trackers-btn`, `#cleanup-trackers-btn`

- [ ] **Step 1: Implement dual-series SVG traffic chart**
  - Maintain a 60-sample ring buffer (`historyDown`, `historyUp`) representing 120s at 2s polling; slice last `30` points for `60s` view or `60` points for `120s` view.
  - Add segmented controls for `Area` / `Bars` and `60s` / `120s` (persist preference in `localStorage`? Optional — keep lightweight in-memory default `Area` + `60s`).
  - Auto-scale Y-axis with minimum floor of `1 MB/s` (`1024 * 1024` B/s) and `1.15x` headroom; draw 3 dashed gridlines with labeled MB/s ticks, smooth gradients, and pointer hover crosshair + `#trafficTooltip` showing exact Download & Upload MB/s at hovered tick (safe for 0/1 samples, no `NaN`).
  - Compute and display Peak and Avg combined or download/upload readouts cleanly with `tabular-nums`.
- [ ] **Step 2: Implement Active Operations list**
  - Group *Downloads · Aria2* and *Uploads · Rclone* with item counts and aggregate group speeds.
  - Escape filenames and sizes; clamp `progress` to `[0, 100]`; when `progress === -1`, show an animated/striped indeterminate bar and `"calculating…"` label.
  - Show muted empty-state text (`No active downloads` / `No active uploads`) when empty.
- [ ] **Step 3: Implement Tracker Health footer with Enhance All + Cleanup Dead**
  - Show loaded count from Socket.IO (`data.trackers.active`) and stable API count from `GET ./api/tracker-health` (refreshed on load and every 30s).
  - Wire `#enhance-trackers-btn` → `POST ./api/enhance-all` (disable while pending, toast `"Enhanced X downloads (+Y trackers)"` or `"No active downloads to enhance"`, always re-enable in `finally`).
  - Wire `#cleanup-trackers-btn` → `GET ./api/tracker-cleanup` (disable while pending, toast `"Removed X dead trackers"`, refresh health, always re-enable in `finally`).
- [ ] **Step 4: Commit checkpoint note**
  - Verify inside Task 4 before committing `dashboard/public/index.html`.

---

### Task 3: Upload Log Stream controls & Tabbed Cloud slide-over drawer

**Files:**
- Modify: `dashboard/public/index.html`

**Interfaces:**
- Consumes: `escapeHtml`, `showToast`, `armInlineConfirm` from Task 1
- Produces:
  - `classifyLogLevel(line: string): 'info' | 'warn' | 'error' | 'sync'`
  - `appendLogLine(line: string): void`
  - `renderLogs(): void`
  - `openCloudDrawer(tab?: 'destinations' | 'add' | 'config'): void`
  - `closeCloudDrawer(): void`
  - DOM hooks: `#log-container`, `#logPauseBtn`, `#logCopyBtn`, `#clear-logs-btn`, `#cloudDrawer`, `#cloudBackdrop`, `#cloudDestList`, `#cloudNewName`, `#cloudNewRemote`, `#cloudNewPath`, `#cloudAddBtn`, `#rcloneConfText`, `#saveRcloneConfBtn`, `#rcloneConfStatus`

- [ ] **Step 1: Implement Upload Log Stream with buffer, filter chips, Pause, Copy & inline Clear**
  - Strip ANSI codes on ingest; classify lines into `error` (`ERROR`/`Failed`/`FATAL`), `warn` (`WARN`), `sync` (`Uploading`/`rclone transfer`), or `info` (default).
  - Store up to 200 `{ text, level }` entries in memory; filter chips (`All` / `Info` / `Warn` / `Error`) re-render matching lines using `textContent` (zero HTML injection). (`All` shows all 4 levels; `Info` includes `info` + `sync`.)
  - Pause button toggles `isLogPaused`; incoming lines still push to buffer while updating a pending count badge (`Paused · +N`) and preserving scroll position. Resuming clears the badge and scrolls to bottom.
  - Copy button copies currently visible filtered lines via `navigator.clipboard.writeText` with a hidden textarea fallback, then triggers a success/error toast.
  - Clear button uses `armInlineConfirm` (two-click `"Confirm?"`) to send `DELETE ./api/logs` and clears buffer + UI on success; respects `logs:cleared` socket event.
  - Keep `logs:init`, `log`, and 1200ms `./api/logs` fallback (skipped if `logsInitialized`).
- [ ] **Step 2: Implement Tabbed Cloud slide-over drawer**
  - Slide-over right drawer (full-width on small mobile) with backdrop click and `Esc` close, plus `Destinations` / `Add` / `rclone.conf` tabs (`role="tablist"`, `aria-selected`).
  - *Destinations tab:* `GET ./api/cloud/destinations`, renders each row safely with `textContent` (name, `remote:path`), ON/OFF toggle (`PUT ./api/cloud/destinations/:id`), Test button (`POST ./api/cloud/test` with in-flight state + toast result), and inline-confirmed Delete (`DELETE ./api/cloud/destinations/:id`).
  - *Add tab:* `GET ./api/cloud/remotes` populates `<select>`, validates non-empty name inline (no `alert`), submits `POST ./api/cloud/destinations`, resets inputs, switches back to *Destinations* and reloads list with success toast.
  - *rclone.conf tab:* Lazy-loads `GET ./api/cloud/rclone-config` on tab open; saves via `POST ./api/cloud/rclone-config`, shows inline status + toast on success/error, refreshes remotes on success.
- [ ] **Step 3: Syntax & static contract verification**
  - Run `node` script to parse the inline `<script>` block with `vm.Script` and assert:
    - Zero syntax errors
    - Zero occurrences of `alert(`, `confirm(`, `prompt(`, `Ubuntu 24.04.3 LTS`, `Oracle Cloud Server`, `AMD EPYC`
    - Zero root-relative `fetch('/api/` calls (all `./api/`)
    - All required element IDs and endpoints present

---

### Task 4: Mocked end-to-end verification, visual inspection & commit

**Files:**
- Modify: none in repo (mock server runs from artifact scratch dir)
- Verify: `dashboard/public/index.html`

- [ ] **Step 1: Run local Node mock server serving `dashboard/public/index.html` with realistic & adversarial fixtures**
  - Serve real file on an ephemeral localhost port alongside a tiny `/socket.io/socket.io.js` EventEmitter stub pushing:
    - Normal live stats + downloads + uploads + ANSI/mixed-level logs
    - Edge cases: `progress: -1`, XSS task name `<img src=x onerror=window.__xss=1>`, CPU `88%` warning bar, Disk `91%` warning bar
  - Mock all `./api/*` routes (`logs`, `tracker-health`, `tracker-cleanup`, `enhance-all`, `cloud/destinations`, `cloud/remotes`, `cloud/test`, `cloud/rclone-config`) including error responses when triggered.
- [ ] **Step 2: Inspect rendered page visually & interactively with the `browser` subagent**
  - Verify desktop (1280×800+) and mobile layout rendering, no horizontal overflow, no console errors, `window.__xss` undefined.
  - Test Area/Bars toggle, 60s/120s toggle, hover tooltip, theme switcher, log filter/pause/copy/inline-clear, Tracker Enhance button, and Cloud drawer all 3 tabs.
- [ ] **Step 3: Stop mock server, review `git diff --stat`, and commit `dashboard/public/index.html`**
  - Verify clean `git status` (only `dashboard/public/index.html` staged in commit) and summarize verification evidence.
