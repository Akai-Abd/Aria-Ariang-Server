# Nexly Live Dashboard — Responsive Polish Design

**Date:** 2026-12-22
**Status:** Approved
**Target file:** `dashboard/public/index.html`

## Intent & Why
Bring the entire Nexly Live dashboard — including the newly added Ops Suite controls (header buttons, Disk Guard banner, Maintenance strip, Operations drawer, and Cloud quotas) — to consistent, overflow-free responsiveness across mobile, tablet, laptop, desktop, ultrawide, and short landscape viewports.

## Goals
- Zero horizontal page overflow at every viewport from `320px` to `1920px+` (including with visible banners, long unbroken filenames, open drawers, and open popovers).
- Clean, predictable header layout on every breakpoint with all 5 action buttons (`Tasks`, `Queue`, `History`, `Cloud`, `Theme`) and their badges (`#queueCountBadge`, `#quotaWarnBadge`) immediately visible on mobile without horizontal scrolling.
- Consistent drawer behavior across both `#cloudDrawer` and `#opsDrawer`: `drawer-open` background scroll lock on `<html>`/`<body>`, closing the opposite drawer and `#themePanel`, and closing on `Escape`.
- Ergonomic Ops Suite drawer internals on narrow viewports: crisp non-shrinking badges, responsive History KPI grid, stacked/wrapped URI input, task toolbar, filter `<select>`s, and Queue retry `<select>`s.
- Eliminate double vertical spacing on `.disk-guard-banner` and `.maint-strip` inside `.app` (`gap: 12px`).
- Touch-friendly controls (`≥36px–40px` under `pointer: coarse`), `16px` form controls to prevent iOS Safari auto-zoom, and compact padding/heights on short landscape screens (`max-height: 520px`).

## Non-Goals
- No changes to third-party UIs (`ariang/`, Rclone, FileBrowser, Portainer).
- No changes to backend (`dashboard/server.js`, `dashboard/lib/*`), Docker, Nginx, or `package.json`.
- No new npm dependencies, CSS frameworks, or build step.
- No functional changes to Ops Suite APIs, confirms, or polling intervals.

## Anti-Goals
- Leaving Ops Suite styles after the `@media` blocks where they override or miss responsive rules.
- Hiding `Tasks`, `Queue`, `History`, `Cloud`, or `Theme` off-screen in a clipped row on phones.
- Allowing `#opsDrawer` to leave background scroll unlocked or stay open behind `#cloudDrawer`.
- Letting inline `style="width:auto;"` on `<select>` elements squeeze buttons or overflow cards on `320px–390px` phones.

## Constraints
- Single self-contained file: `dashboard/public/index.html`.
- Keep desktop (`>1200px`) visual styling intact.
- Honor `prefers-reduced-motion` and existing Precision Obsidian CSS tokens.

## Approaches Considered
1. **In-place CSS reorganization + minimal vanilla JS drawer unification in `dashboard/public/index.html` — *Selected***
   - *Pros:* Smallest diff, fixes CSS cascade order (Ops Suite base rules before `@media`), fixes real mobile bugs (scroll lock, mutual exclusion, `Escape`, inline `width:auto` selects), zero dependencies.
   - *Cons:* All styles remain inline in the single HTML file.
2. **CSS-only overrides appended at the end — *Not selected***
   - *Pros:* Pure CSS.
   - *Cons:* Leaves `#opsDrawer` scroll lock, mutual exclusion, and `Escape` close broken, and fights earlier `@media` cascade.
3. **External stylesheet / utility framework — *Not selected***
   - *Pros:* Separation/utilities.
   - *Cons:* Unnecessary for a single self-contained file and violates zero-build simplicity.

## Design Decisions
- **CSS cascade:** Move `OPS SUITE ADDITIONS` base rules above the `@media` responsive section and keep all responsive overrides in one ordered block from largest to smallest breakpoint (`1200px` → `1080px` → `960px` → `768px` → `640px` → `380px` → `340px` → `max-height: 520px` → `pointer: coarse` → `prefers-reduced-motion`).
- **Header (`≤640px`):** `.header-actions` uses `display: contents`; Row 1 = `.brand` (left) + `#conn-status` (right); Row 2 = `.service-group` (single horizontally scrollable strip); Row 3 = `#opsTasksBtn`, `#opsQueueBtn`, `#opsHistoryBtn` (equal 3-up row via `flex: 1 1 0`); Row 4 = `#cloudMgrBtn`, `.theme-wrap` (equal 2-up row). Keep Row 3 and Row 4 grouped cleanly with CSS `order` and a `flex-basis: 100%` break or flex-grid layout so items never jump rows.
- **Header (`641px–1100px`):** Tidy two-row wrap with `.header-actions` taking full width on row 2, buttons neatly wrapped, and `#conn-status` pinned right (`margin-left: auto`). Theme popover opens left-aligned at `641px–960px` and bottom-anchored fixed sheet at `≤768px`.
- **Ops Drawer (`#opsDrawer`) & Cloud Drawer (`#cloudDrawer`):**
  - Unify `syncDrawerScrollLock()` helper checking whether either drawer is `.open`.
  - Opening either drawer closes `#themePanel` and the opposite drawer.
  - `Escape` closes both drawers and `#themePanel`.
  - Replace inline `style="width:auto;"` on `#histStatusFilter`, `#histDestFilter`, and dynamic queue retry `<select>` with reusable CSS classes (`.ops-add-row`, `.ops-toolbar`, `.ops-toolbar-actions`, `.ops-filter-row`, `.ops-filter-group`, `.ops-select`).
  - `.ops-item-hdr` uses `align-items: flex-start; min-width: 0; overflow-wrap: anywhere;` with `.ops-item-hdr > span:first-child { flex: 1; min-width: 0; }` and `.ops-item-hdr > span:last-child { flex-shrink: 0; white-space: nowrap; }`.
  - `.ops-kpi-row` stays 3-col above `380px`, collapses to 2-col with last card spanning 2 (or 1-col at `≤340px`).
  - `.ops-add-row`, `.ops-toolbar`, `.ops-filter-row` wrap cleanly on `≤640px`; selects grow cleanly to fill available width on narrow phones.
  - `.ops-item-actions .select` uses `flex: 1 1 160px; min-width: 0; max-width: 100%;`.
- **Banners & Maintenance Strip:** Remove `margin-bottom: 14px` from `.disk-guard-banner` and `margin-top: 14px` from `.maint-strip` so `.app`'s `gap: 12px` handles vertical rhythm cleanly. At `≤640px`, `.maint-actions` expands to full width with equal buttons (`flex: 1 1 0`); at `≤340px`, stack `.maint-actions` and `.disk-guard-banner .btn` full-width.
- **Short landscape (`max-height: 520px`):** Tighten `.drawer-hdr` and `.drawer-body` vertical padding and keep `.drawer-tabs` compact so inner content has usable scroll space.
- **Small desktop / tablet:** Also guard `.vitals-grid` so KPIs never clip and keep `.workspace` order **Traffic Chart → Active Operations → Upload Log Stream** at `≤1080px`.

## Verification Plan
- Run `npm test` inside `dashboard/`.
- Run a headless Chromium verification script against a local Node preview serving `dashboard/public/index.html` (with mocked API endpoints and realistic long filenames, visible Disk Guard banner, active tasks, stranded queue items with long remote names, history entries, quotas, and open drawers) across `320×568`, `360×740`, `390×844`, `430×932`, `667×375`, `768×1024`, `1024×768`, `1152×720`, `1280×800`, `1440×900`, and `1920×1080`.
- Assert zero horizontal overflow (`scrollWidth <= innerWidth`), zero clipped header controls/badges, proper drawer scroll lock & Escape handling, and save/inspect screenshots on key breakpoints (`320`, `390`, `667×375`, `768`, `1440`) using `read_file`.
