# Nexly Live — Unified Control-Plane Shell Design (Option B)

**Date:** 2026-12-25
**Status:** Approved by user (selected Option B from interactive visual comparison)
**Target files:** `dashboard/server.js` (minimal additive fields), `dashboard/test/server.test.js`, `dashboard/public/index.html`

## Intent & Why
Upgrade Nexly Live (`/live/`) from a fragmented two-drawer monitor with P0 safety/contrast/state gaps into a cohesive **Unified Control-Plane Shell** while keeping 100% of the **Precision Obsidian** aesthetic, zero frontend build step, and subpath-safe relative `./api/*` architecture.

## Goals
1. **Safety & Error Handling (P0):** Replace every remaining `confirm()` (`Queue → Delete`, `History → Clear`) and destructive `Remove` action with `armInlineConfirm()`; eliminate silent `catch (_) {}` blocks with inline error states + Retry; enforce `try/finally` busy/disabled states on all mutating buttons.
2. **Chart & Progress Accuracy (P0):** Show separate `↓ Peak` and `↑ Peak` (matching Y-axis scaling), auto-format sub-1 MB/s speeds as `KB/s`, allow clickable Down/Up legend toggles, and render indeterminate progress (`progress === -1`) consistently in both `Active Operations` and `Tasks` (with minimal additive `gid` + `-1` fix in `dashboard/server.js`).
3. **Accessibility & Contrast (P0/P1):** Lift `--text-dim` to `#90909a` (WCAG AA `≥5.0:1` on `#111114`/`#0c0c0f`) and chart X-axis to `#8a8a94`; add `role="dialog"`, `aria-modal`, focus trap, background `inert`, and focus restore to the drawer; complete tab ARIA bindings (`aria-controls`, `aria-labelledby`, arrow keys), form labels, `aria-pressed`, and `role="progressbar"`.
4. **Unified Control-Plane Shell (P1):**
   - Clean 2-zone header (≤2 compact rows on mobile `≤640px`), external `↗` indicators + mobile scroll edge fade mask, single **Control Center** button with queue & quota warning badges, Theme popover with checkmark + keyboard navigation, and live connection pill.
   - Single unified **Control Center** slide-over drawer (`540px` desktop, `100vw` mobile) with consistent `--surface-inset` card depth across 5 tabs: `Tasks`, `Queue`, `History`, `Cloud` (Quotas summary above Destinations), and `rclone.conf` (dirty-state indicator + unsaved-changes guard).
   - Remove fake static Host progress bar; replace with real service health summary (`All 4 services up` / `N offline`); make Disk card keyboard-accessible shortcut to `Queue`.
   - Inline `+ Add URL` button and inline Pause/Remove controls (when `gid` exists) directly in `Active Operations`.
   - Consolidate Tracker Health & Maintenance into one clear footer section with inline relative timestamps (`updatedAt`) instead of hover-only `title` tooltips.
5. **Ergonomics & Performance (P2):** Add `Sync` filter chip + text search to Upload Log Stream, incremental single-line DOM appends, `<form>` Enter-key submit on `Add Task` and `Cloud → Add`, actionable empty states, stale-data dimming + `Last update` timestamp when offline, and dismissible 8s error toasts.

## Non-Goals / Constraints
- No changes to bundled third-party UIs (`ariang/`, Rclone, FileBrowser, Portainer).
- No new npm dependencies, no frontend framework, no build step.
- Preserve all existing API endpoints, Socket.IO event names, `nexly-theme` localStorage keys (`cyan-pink`, `purple-magenta`, `matrix-green`, `tron-blue`), and `/live/` relative URLs (`./api/...`).
