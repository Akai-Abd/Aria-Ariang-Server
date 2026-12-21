# Dashboard Responsive Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make every part of `dashboard/public/index.html` (including Ops Suite controls, banners, maintenance strip, and both drawers) cleanly responsive and overflow-free from `320px` to `1920px+` and short landscape viewports.

**Architecture:** Reorder Ops Suite base CSS above the `@media` responsive block, replace brittle inline Ops Suite widths with reusable responsive classes, refine header/banner/drawer breakpoints, and unify drawer scroll-lock / mutual-exclusion / `Escape` handling in vanilla JS inside `dashboard/public/index.html`.

**Tech Stack:** HTML5, CSS3 (Grid, Flexbox, `@media`, `env(safe-area-inset-*)`, `100dvh`), vanilla JavaScript, Node.js test runner + headless Chromium for verification.

**Spec:** `docs/superpowers/specs/2026-12-22-dashboard-responsive-polish-design.md`

## Global Constraints
- Modify only `dashboard/public/index.html` (plus spec/plan docs).
- Zero new npm dependencies, no backend/Docker/Nginx changes, no build step.
- Preserve all Precision Obsidian tokens, themes, relative `./api/*` routes, Socket.IO handlers, and XSS escaping.
- Zero horizontal overflow at every tested width (`320px` through `1920px+`).
- Touch targets `≥36px–40px` under `pointer: coarse`; `font-size: 16px` on form controls at `≤768px` / `pointer: coarse`.

## Review Focus
1. Very narrow `320px` phones with `Queue` badge + `Cloud` quota warning badge visible simultaneously — header buttons must stay in tidy rows without clipping or wrapping text awkwardly.
2. Long unbroken filenames / remote names inside `.ops-item-hdr` and Queue retry `<select>` — must wrap/truncate inside card bounds while keeping percent/status badges crisp (`flex-shrink: 0`).
3. Switching directly from `#cloudDrawer` to `#opsDrawer` (or vice versa) and pressing `Escape` — must leave only the active drawer open and keep/clear `drawer-open` scroll lock accurately.
4. Visible `#diskGuardBanner` on `320px–640px` — must keep uniform `12px` spacing with adjacent sections and never overflow horizontally.
5. Short landscape phones (`667×375`) with `#opsDrawer` open — header/tabs/body padding must leave comfortable vertical scroll space for task/queue/history lists.

---

### Task 1: Reorder Ops Suite CSS & Replace Rigid Inline Styles in `dashboard/public/index.html`

**Files:**
- Modify: `dashboard/public/index.html`

**Interfaces:**
- Produces CSS classes: `.ops-add-row`, `.ops-toolbar`, `.ops-toolbar-actions`, `.ops-filter-row`, `.ops-filter-group`, `.ops-select` (used by `#opsDrawer` HTML and dynamic Queue retry `<select>`).

- [ ] **Step 1: Move `OPS SUITE ADDITIONS` base rules before `/* ========== RESPONSIVE ========== */` and fix base spacing/overflow rules**
  - Remove `margin-bottom: 14px` from `.disk-guard-banner` and `margin-top: 14px` from `.maint-strip`.
  - Add `min-width: 0` on `.ops-item`, update `.ops-item-hdr` to `align-items: flex-start; min-width: 0; overflow-wrap: anywhere;` with first/last span rules (`flex: 1; min-width: 0;` and `flex-shrink: 0; white-space: nowrap;`).
  - Add `.ops-add-row`, `.ops-toolbar`, `.ops-toolbar-actions`, `.ops-filter-row`, `.ops-filter-group`, `.ops-select`, and `.ops-item-actions .select`.
  - Update `.drawer.wide` to `width: min(560px, 100vw);` and keep `.header-actions` clean across widths.
  - Ensure `body` and `.header` have `min-width: 0` and `.service-group` has `min-width: 0`.
  - Remove inline `style="width:auto;"` from `#histStatusFilter`, `#histDestFilter`, and dynamic retry `<select>` in `loadUploadQueue()` (use `class="select ops-select"` instead); add classes to the Ops Tasks URI row, toolbar, and History filter row.
- [ ] **Step 2: Refine `@media` breakpoints**
  - `max-width: 1200px`: Keep vitals 3-col / workspace `1.5fr / 290px`.
  - `max-width: 1120px`: Allow `.header-actions` clean full-width row-2 wrap with `#conn-status` right-aligned (`margin-left: auto`). Adjust `960px` rule to avoid duplication (keep `theme-popover` left-aligned on wrapped header `641px–1120px`).
  - `max-width: 1080px`: Keep 2-col vitals and reordered workspace (`Traffic → Active Operations → Logs`).
  - `max-width: 768px`: Bottom-anchored fixed `.theme-popover`, `16px` inputs/selects/textareas.
  - `max-width: 640px`:
    - Header using CSS Grid or clean `display: contents` + row-break: Row 1 = `.brand` + `#conn-status`, Row 2 = scrollable `.service-group`, Row 3 = 3-up `#opsTasksBtn` / `#opsQueueBtn` / `#opsHistoryBtn`, Row 4 = 2-up `#cloudMgrBtn` / `.theme-wrap` (with `#themeSwitcherBtn { width: 100%; }`). Verify buttons align edge-to-edge without jumping onto Row 1.
    - Note: Pure `flex` with `display: contents` puts 3-up and 2-up rows cleanly by giving `#opsTasksBtn`, `#opsQueueBtn`, `#opsHistoryBtn` `flex: 1 0 calc(33.333% - 6px)` (or using a small CSS `grid-template-columns: repeat(6, minmax(0, 1fr))` on `.header` at `≤640px`! WAIT — CSS Grid `repeat(6, minmax(0, 1fr))` on `.header` is SO much cleaner and rock-solid:
      - Row 1: `.brand` (`grid-column: 1 / 4;`), `#conn-status` (`grid-column: 4 / 7; justify-self: end;`)
      - Row 2: `.service-group` (`grid-column: 1 / -1;`)
      - Row 3: `#opsTasksBtn` (`1 / 3`), `#opsQueueBtn` (`3 / 5`), `#opsHistoryBtn` (`5 / 7`)
      - Row 4: `#cloudMgrBtn` (`1 / 4`), `.theme-wrap` (`4 / 7`)
      Every single cell aligns pixel-perfectly down to `320px` with zero wrap glitches!)
    - `.disk-guard-banner`: stack cleanly, full-width button if needed.
    - `.maint-strip`: `.maint-actions` full-width, 2 equal buttons.
    - `.ops-drawer` / `.drawer.wide`: `width: 100%; border-left: none;`.
    - `.ops-add-row`: `flex-wrap: wrap` (or input full-width / `min-width: 0` + button sized nicely).
    - `.ops-toolbar`: stack segmented tabs full-width (`grid-template-columns: repeat(3, minmax(0, 1fr))`) and `Pause All` / `Resume All` equal 2-up below.
    - `.ops-filter-row` / `.ops-filter-group`: full-width stacked or 2-up selects + `Clear` button aligned right/full-width.
    - `.ops-item-actions .select`: `flex: 1 1 100%; width: 100%;`.
  - `max-width: 380px`: `.ops-kpi-row` → `repeat(2, minmax(0, 1fr))` with last card spanning 2; `.btn` inside header slightly tighter `padding-left/right: 6px; font-size: 11.5px;`.
  - `max-width: 340px`: `.vitals-grid` 1-col, `.tracker-actions` 1-col, `.ops-kpi-row` 1-col (last card span 1), `.maint-actions` 1-col, `.ops-item-actions > .btn` flex wrap evenly, `.disk-guard-banner .btn` full-width.
  - `max-height: 520px`: Tighten `.drawer-hdr`, `.drawer-tabs`, `.drawer-body`, `.chart-stage`, `.log-box`.
  - `pointer: coarse`: Ensure `.btn`, `.service-pill`, `.drawer-tab`, `.theme-option` have `min-height: 40px`; `.btn-sm`, `.seg-btn` have `min-height: 36px`; `.select`, `.input`, `.textarea` have `font-size: 16px` and comfortable `min-height: 40px`.

### Task 2: Unify Drawer Scroll Lock, Mutual Exclusion & `Escape` Handling

**Files:**
- Modify: `dashboard/public/index.html`

- [ ] **Step 1: Add `syncDrawerScrollLock()` and `closeThemePanel()` helpers**
  - `syncDrawerScrollLock()` checks `cloudDrawer?.classList.contains('open') || opsDrawer?.classList.contains('open')` and toggles `drawer-open` on both `document.documentElement` and `document.body`.
  - Opening `#cloudDrawer` closes `#themePanel` and `#opsDrawer`, then calls `syncDrawerScrollLock()`.
  - Opening `#opsDrawer` closes `#themePanel` and `#cloudDrawer`, then calls `syncDrawerScrollLock()`.
  - Closing either drawer calls `syncDrawerScrollLock()`.
  - Pressing `Escape` calls `closeCloudDrawer()`, `closeOpsDrawer()`, and closes `#themePanel`.

### Task 3: Automated Verification Across Resolutions + Tests

**Files:**
- Temporary scratch script in `/home/akai/.gemini/antigravity/brain/552f1c76-33f7-4f43-84d1-613ebca9986e/scratch/verify-responsive.mjs` (not committed to repo)

- [ ] **Step 1: Run `npm test` in `dashboard/`**
  - Expected: All existing unit/server tests pass (0 failures).
- [ ] **Step 2: Run headless Chromium checks against mocked local server**
  - Serve `dashboard/public/index.html` with mocked API JSON endpoints containing long filenames, long remote names, active downloads/uploads, stranded queue items, history entries, quotas, and visible `#diskGuardBanner`.
  - Verify across `320×568`, `360×740`, `390×844`, `430×932`, `667×375`, `768×1024`, `1024×768`, `1152×720`, `1280×800`, `1440×900`, `1920×1080`:
    - `document.documentElement.scrollWidth <= window.innerWidth`
    - All header buttons and badges within viewport bounds with no overlap
    - `#opsDrawer` opens with `drawer-open` scroll lock, switches cleanly with `#cloudDrawer`, closes on `Escape`
    - Zero overflow with `#opsDrawer` open (all 3 tabs) and `#cloudDrawer` open (with quotas)
    - Capture screenshots for `320×568`, `390×844`, `667×375`, `768×1024`, `1440×900` and inspect visually.
- [ ] **Step 3: Fix any issues found during visual/DOM verification and re-verify**
- [ ] **Step 4: Commit design doc, plan, and `dashboard/public/index.html`**
