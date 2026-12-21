# Nexly Live (`/live/`) — Multi-Resolution & Mobile Responsive Design Spec

**Date:** 2026-12-21  
**Status:** Approved for planning (pending final plan review)  
**Target file:** `dashboard/public/index.html`

## Intent & Why
Make the Precision Obsidian `/live/` dashboard genuinely crisp, ergonomic, and overflow-free across all viewport sizes — from ultra-narrow phones (`320px`) and notched mobile viewports to tablets, small laptops, desktops, ultrawide monitors, and short landscape phone screens.

## Size
Small, focused single-file change. CSS responsive refinements plus minimal vanilla JS updates for touch chart interaction, tooltip clamping, and drawer scroll lock. Zero backend, Docker, Nginx, or dependency changes.

## Goals
- Zero horizontal page overflow at any width from `320px` through `1920px+` (including with long filenames, unbroken log lines, and open popovers/drawers).
- Full notched-device and dynamic viewport support (`viewport-fit=cover`, `env(safe-area-inset-*)`, `100dvh` drawer height).
- Clean, non-jagged header layout on every breakpoint, with a viewport-safe theme popover that never clips off the left or right edge.
- Dense, scannable mobile vitals strip: Network Load full width above a 2×2 grid (`360px–640px`), collapsing to 1 column only on ultra-narrow viewports (`<340px`).
- Mobile workspace order (`≤1080px`): **Real-Time Traffic → Active Operations → Upload Log Stream** so active downloads/uploads are reachable immediately below the chart.
- Mobile-friendly traffic chart: compact Y-axis, `touch-action: pan-y` so vertical page scrolling works over the chart, tap/scrub tooltip with dismiss-on-outside-tap, and edge-clamped tooltip positioning.
- Comfortable touch ergonomics: `≥38–42px` interactive targets under `@media (pointer: coarse)` and `16px` form controls on narrow/touch screens to prevent iOS Safari auto-zoom.
- Clean Cloud drawer on mobile: body scroll lock while open, scrollable tabs, stacked destination cards on narrow phones, and `clamp()`-sized `rclone.conf` textarea.
- Preserve 100% of existing Precision Obsidian visual tokens, themes, Socket.IO events, relative `./api/*` endpoints, and XSS protections.

## Non-Goals
- No changes to third-party minified AriaNg (`ariang/`), Rclone, FileBrowser, or Portainer UIs.
- No changes to `dashboard/server.js`, `docker-compose.yml`, `aria2-nginx.conf`, or `package.json`.
- No frontend framework, CSS library, or build step.
- No new dashboard features or metric changes.

## Anti-Goals
- Blocking vertical scroll when dragging a finger across the traffic chart.
- Triggering iOS Safari pinch/zoom on focus inside the Cloud drawer.
- Leaving `theme-popover` or `trafficTooltip` clipped past viewport or plot bounds.
- Allowing background page scroll while the Cloud slide-over drawer is open.
- Introducing hardcoded theme colors or breaking `/live/` relative routing.

## Constraints
- Single self-contained file: `dashboard/public/index.html`.
- Pure HTML/CSS/vanilla JS; no new dependencies.
- Keep desktop (`≥1201px`) Precision Obsidian layout visually intact.
- Honor `prefers-reduced-motion`.

## Approaches Considered
1. **In-place CSS + minimal JS hardening in `dashboard/public/index.html` — *Selected***  
   - *Pros:* Smallest diff, matches repo architecture, fixes real mobile UX bugs (scroll trapping, tooltip clipping, popover clipping, iOS zoom, drawer scroll bleed) alongside layout breakpoints.  
   - *Cons:* Slightly larger inline `<style>` section in one file.
2. **CSS-only media queries without JS updates — *Not selected***  
   - *Pros:* Pure stylesheet change.  
   - *Cons:* Leaves tooltip clipping, touch dismiss, and drawer background scroll lock broken on real phones.
3. **Add a CSS utility framework (e.g., Tailwind) — *Not selected***  
   - *Pros:* Prebuilt responsive utilities.  
   - *Cons:* Violates the zero-build, zero-dependency constraint and adds unnecessary bloat.

## Responsive Breakpoint & Component Design
- **Global & Safe Areas:** Add `viewport-fit=cover` to `<meta name="viewport">`, set `overflow-x: clip` on `html, body`, apply `env(safe-area-inset-*)` padding on `body`, `.drawer`, and `.toast-stack`.
- **Desktop (`>1200px`):** Keep 5-column vitals (`1.35fr repeat(4, minmax(0, 1fr))`), 2-column workspace (`minmax(0, 1.75fr) minmax(320px, 1fr)`), centered `max-width: 1480px`.
- **Small Laptop / Large Tablet (`1081px–1200px`):** Allow `.vital-label` to wrap cleanly and adjust `.vitals-grid` to `repeat(3, minmax(0, 1fr))` (Network Load spanning 2 cols or Host/CPU/Memory/Disk balanced in 2 rows: e.g., Network Load full-width row 1? Actually 3 cols → row 1: Network (span 2) + Host, row 2: CPU + Memory + Disk, zero empty slot!) and tighten `.workspace` column 2 minimum (`minmax(290px, 1fr)`).
- **Tablet (`641px–1080px`):**
  - `.vitals-grid`: `repeat(2, minmax(0, 1fr))`, Network Load spans 2 cols.
  - `.workspace`: single column with `display: flex; flex-direction: column;` and `.left-col { display: contents; }` so CSS `order` places **Traffic Chart (1) → Active Operations (2) → Upload Log Stream (3)** without duplicating DOM.
  - Header keeps a tidy two-row flow when wrapped.
- **Mobile (`≤640px`):**
  - **Header:** Using `display: contents` on `.header-actions` (zero DOM changes): Row 1 = Brand (left) + Connection pill (right); Row 2 = `.service-group` as a single non-wrapping horizontally scrollable strip (`overflow-x: auto; scrollbar-width: none; -webkit-overflow-scrolling: touch`); Row 3 = `Cloud` + `Theme` as an even two-button bar that fits cleanly down to `320px`.
  - **Theme popover:** Viewport-safe anchored panel (`position: fixed; left: max(12px, env(safe-area-inset-left)); right: max(12px, env(safe-area-inset-right)); top: auto; bottom: max(12px, env(safe-area-inset-bottom)); width: auto;`) on `≤768px` and left-aligned wrapped-header fallback at `641px–960px` so it can never clip off-screen regardless of button position; opening `#cloudDrawer` closes `#themePanel`.
  - **Vitals:** Network Load full width (2-col span) above a compact **2×2 grid** for Host, CPU, Memory, Disk; `.vital-label` allows `flex-wrap: wrap` with compact gaps; `.vital-kpi` scales to `18px–19px` so speeds never overflow.
  - **Chart:** `.chart-stage` height `168px`, Y-axis column `minmax(46px, max-content)`, `touch-action: pan-y`.
  - **Logs:** `.log-toolbar` stacks filter segmented group on row 1 (`width: 100%`, equal flex buttons) and `Pause`/`Copy`/`Clear` evenly on row 2; `.log-divider` hidden; `.log-box` height `210px`, `font-size: 11px`, `overscroll-behavior: contain`, `overflow-wrap: anywhere` on `.log-line`.
  - **Operations:** `.task-name` gets `flex: 1; min-width: 0;`, `.task-meta` gets `gap: 8px; flex-wrap: wrap;`. `.tracker-actions` stays 2-column down to `340px`.
  - **Cloud drawer:** `width: 100vw; height: 100dvh; border-left: none;`, safe-area padding on header/body, scrollable `.drawer-tabs`, stacked `.dest-row` (info full-width above right-aligned actions), `textarea` height `clamp(180px, 42dvh, 320px)`.
  - **Toasts:** Full-width bottom-pinned (`left: max(12px, env(safe-area-inset-left)); right: max(12px, env(safe-area-inset-right)); bottom: max(12px, env(safe-area-inset-bottom)); max-width: none;`).
- **Ultra-Narrow (`≤340px`):** `.vitals-grid` and `.tracker-actions` collapse to 1 column; tighter card padding (`11px 12px`) and `.net-pair` gap reduction (`10px`) / stacking if needed.
- **Short / Landscape Phones (`max-height: 520px`):** Compact `body` padding, `.chart-stage` height `140px`, `.log-box` height `160px`, drawer header/tabs tightened.
- **Touch / Coarse Pointer (`@media (pointer: coarse)` and `≤768px` forms):**
  - `.btn`, `.btn-sm`, `.seg-btn`, `.service-pill`, `.drawer-tab`, `.theme-option` meet comfortable thumb hit height (`min-height: 36px–40px`).
  - `.input, .select, .textarea` use `font-size: 16px` to prevent iOS auto-zoom.
- **JS Hardening:**
  - Chart: add `pointerdown`, `pointermove`, `pointerup`/`pointercancel` support alongside mouse hover, plus outside-click/tap dismissal so mobile users can tap/scrub points without blocking vertical scroll. Clamp `#trafficTooltip` horizontally inside `#chartPlot` using measured `offsetWidth` vs `plot.clientWidth` so it never overflows on narrow screens.
  - Drawer: toggle `drawer-open` on both `document.documentElement` and `document.body` (`html.drawer-open, body.drawer-open { overflow: hidden; }`) when opening/closing the Cloud drawer, and ensure `Escape` / backdrop close clears it too.

## Left to the Builder
- Exact micro-spacing, font-size clamps, and `theme-popover` transition/backdrop polish on mobile.
- Clean verification across key widths (`320×568`, `360×740`, `390×844`, `430×932`, `667×375` landscape, `768×1024`, `1024×768`, `1152×720`, `1280×800`, `1440×900`, `1920×1080`) using a local static/mocked preview + headless Chromium checks.
