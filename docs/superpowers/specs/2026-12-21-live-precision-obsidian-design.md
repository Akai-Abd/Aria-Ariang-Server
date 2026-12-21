# Nexly Live (`/live/`) — Precision Obsidian Redesign Spec

**Date:** 2026-12-21  
**Status:** Draft (awaiting approval)  
**Target file:** `dashboard/public/index.html`

## Intent & Why
Modernize the `/live/` monitoring dashboard from its dated retro neon aesthetic (scanlines, glows, floating overlapping theme button, DOM-rebuilt bar chart, native `alert()`/`confirm()` popups, hardcoded placeholder hardware strings) into a crisp, high-contrast **Precision Obsidian** interface inspired by Linear, Vercel, and Cloudflare.

## Size
Small, focused single-file frontend change. Zero backend, Docker, Nginx, or dependency changes.

## Goals
- Replace the UI in `dashboard/public/index.html` with the approved **Precision Obsidian** layout and visual system (`#09090b` canvas, `#111114` elevated cards, `1px` hairline borders, `Inter` + `JetBrains Mono` with `tabular-nums`, subtle depth instead of neon glow, no scanlines or emojis).
- Preserve 100% of existing Socket.IO events (`connect`, `disconnect`, `update`, `logs:init`, `log`, `logs:cleared`) and relative `./api/*` endpoints so the `/live/` reverse proxy keeps working unchanged.
- Replace hardcoded placeholder OS/CPU strings with clean loading skeletons until the first live `update` payload arrives.
- Replace the 20-bar DOM rebuild with a crisp dual-series **SVG traffic chart** supporting `Area` / `Bars` toggle, `60s` / `120s` history window (30 / 60 ticks at 2s polling), auto-scaled Y-axis labels, Peak/Avg readout, and hover tooltip.
- Replace all `alert()` / `confirm()` dialogs with non-blocking toast notifications and inline confirmation buttons.
- Tuck the Theme switcher cleanly inside the header bar (no fixed floating overlap) and keep `nexly-theme` `localStorage` persistence using 4 calm Obsidian accent presets (mapping existing keys: `cyan-pink` → Sky/Amber default, `purple-magenta` → Violet/Rose, `matrix-green` → Emerald/Cyan, `tron-blue` → Indigo/Sky).
- Remove desktop `100vh` clipping so long transfer lists scroll naturally, keep mobile responsive (2-column vitals, stacked main panes), and honor `prefers-reduced-motion`.
- **Proposed included upgrades** *(from mockup — confirm or drop before coding)*:
  1. **Tracker Enhance button** wired to existing `POST ./api/enhance-all` alongside `GET ./api/tracker-cleanup`, with toast feedback.
  2. **Log filters & controls**: `All` / `Info` / `Warn` / `Error` filter chips, Pause auto-scroll toggle, Copy visible logs button, inline confirm on `DELETE ./api/logs`.
  3. **Tabbed Cloud slide-over drawer**: `Destinations` / `Add` / `rclone.conf` tabs replacing the stacked modal, preserving all existing cloud CRUD/test/config endpoints.

## Non-Goals
- No changes to `dashboard/server.js`, `docker-compose.yml`, `aria2-nginx.conf`, or `package.json`.
- No fabricated metrics (e.g., do not display `loadavg` — `server.js` emits only `cpu.load`, `cpu.model`, `cpu.cores`).
- No frontend build step, framework, or external charting library.
- No changes to AriaNg (`/`), Rclone (`/rclone/`), FileBrowser (`/download/`), or Portainer (`/portainer/`).

## Anti-Goals
- Breaking subpath routing (`/live/`): all API calls must stay relative (`./api/...`), Socket.IO stays default `io()` (`/socket.io/`).
- Breaking XSS safety: continue escaping dynamic filenames/logs/destination fields via `escapeHtml` / `textContent`.
- Hardcoded inline colors that break when switching themes.

## Constraints
- Single self-contained HTML file: `dashboard/public/index.html`.
- Pure HTML/CSS/vanilla JS (plus existing `/socket.io/socket.io.js`).
- Fonts: `Inter` and `JetBrains Mono` with crisp local system fallbacks.
- Header service links stay exact: Aria2 (`/`), Rclone (`/rclone/`), FileBrowser (`/download/`), Portainer (`/portainer/`).

## Approaches Considered
1. **In-place single-file redesign (`dashboard/public/index.html`) — *Selected***  
   - *Pros:* Zero build step, matches existing repo structure and Docker copy behavior, no extra cache-busting files, smallest diff surface.  
   - *Cons:* Longer single file (~900–1200 lines) with CSS/HTML/JS co-located.
2. **Split into `index.html` + `styles.css` + `app.js` — *Not selected***  
   - *Pros:* Cleaner file separation.  
   - *Cons:* Adds multi-file cache-busting overhead without a bundler.

## Layout & Architecture Summary
- **Header bar:** Brand mark (`Nexly Live`), 4 clickable service status pills (`Aria2`, `Rclone`, `FileBrowser`, `Portainer`), `Cloud` drawer button, `Theme` popover trigger, live connection badge (`Live · 2s` / `Reconnecting…` / `Offline`).
- **Vitals strip (5-col desktop, 2-col mobile):** Network throughput (Down + Up MB/s), Host (OS + hostname), CPU (cores + load % bar, warning color >80%), Memory (`used / total` + % bar), Disk (`free` + total + % bar, warning color >80%).
- **Main workspace (2-col desktop, stacked mobile):**
  - **Left column:**
    - *Real-Time Traffic card:* Peak/Avg readout, `Area`/`Bars` and `60s`/`120s` segmented toggles, SVG dual-series chart with dashed horizontal gridlines, Y-axis units, and pointer hover crosshair + tooltip.
    - *Upload Log Stream card:* Filter chips (`All`/`Info`/`Warn`/`Error`), `Pause`, `Copy`, inline-confirmed `Clear`, monospace scrollable log buffer (keeps last 200 lines client-side).
  - **Right column:**
    - *Active Operations card:* Grouped *Downloads (Aria2)* and *Uploads (Rclone)* task rows with progress bars, speed, size, and indeterminate state when `progress === -1`.
    - *Tracker Health footer:* Loaded count (from Socket.IO) + Stable API count (from `./api/tracker-health`), `Enhance All` + `Cleanup Dead` buttons.
- **Overlays:**
  - *Cloud slide-over drawer:* Keyboard `Esc` / backdrop close, tabs for *Destinations* (toggle ON/OFF, Test, inline Delete confirm), *Add* (name, remote select from `./api/cloud/remotes`, optional path), and *rclone.conf* (lazy-loaded editor with save + status feedback).
  - *Toast stack:* Bottom-right auto-dismissing notifications (`info` / `success` / `error`).
- **Empty / disconnected states:**
  - Skeleton placeholders until initial `update` arrives.
  - Non-destructive "Offline / Reconnecting" header pill preserving last-known stats.
  - Clean muted empty states when no downloads/uploads or cloud destinations exist.

## Left to the Builder
- Exact spacing, border alpha values, SVG crosshair positioning math, and aria labels/focus-visible rings.
- Debouncing/throttling chart redraws only on incoming `update` events (every 2s) and pointer hover.
- Verifying all endpoints/interactions against a local mocked Socket.IO/HTTP harness or live DOM check before finalizing.
