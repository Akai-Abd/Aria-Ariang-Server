# Nexly Live (`/live/`) Multi-Resolution & Mobile Responsive Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Optimize `dashboard/public/index.html` so the Nexly Live dashboard renders cleanly with zero horizontal overflow, proper touch ergonomics, and mobile-first ordering across every viewport from `320px` phones and short landscape screens to `1920px+` desktops.

**Architecture:** All changes live in the single self-contained file `dashboard/public/index.html`: CSS updates for safe areas, breakpoints (`1200px`, `1080px`, `640px`, `340px`, `max-height: 520px`, `pointer: coarse`), and minimal vanilla JS additions for clamped chart tooltip positioning, tap-to-inspect/outside-dismiss, and drawer body scroll locking. Verification runs via a local Node check + headless Chromium viewport audit against a mock HTML/Socket.IO harness in `/tmp`.

**Tech Stack:** HTML5, CSS3 (Grid, Flexbox, `display: contents`, `dvh`, `env(safe-area-inset-*)`, `clamp()`, media queries), vanilla JavaScript, Node.js v24 + headless Chromium for verification.

**Spec:** `docs/superpowers/specs/2026-12-21-live-responsive-mobile-design.md`

## Global Constraints
- Edit only `dashboard/public/index.html` (no changes to `ariang/`, `dashboard/server.js`, `docker-compose.yml`, `aria2-nginx.conf`, or `package.json`).
- Zero new dependencies and zero build step.
- Preserve 100% of existing Socket.IO event handlers, relative `./api/*` paths, theme tokens/keys (`cyan-pink`, `purple-magenta`, `matrix-green`, `tron-blue`), and `escapeHtml` / `textContent` XSS safety.
- Keep desktop (`>1200px`) Precision Obsidian layout visually intact and honor `prefers-reduced-motion`.
- Maintain zero horizontal overflow (`document.documentElement.scrollWidth <= window.innerWidth`) at every tested viewport.

## Review Focus
1. **Unbroken long strings (filenames, URLs, tokens) inside logs, host card, and cloud destinations** — must truncate with ellipsis or wrap via `overflow-wrap: anywhere` without widening the page on `320px` screens.
2. **Chart tooltip positioned near the left edge (`xPct ≈ 0–10%`), middle (`xPct ≈ 50%`), or right edge (`xPct ≈ 95–100%`) on a `320px` plot** — must clamp within `#chartPlot` bounds with zero clipping on either side.
3. **Opening the Theme popover when the `Theme` button wraps to the left edge on narrow screens** — must stay fully visible inside the viewport (`rect.left >= 8 && rect.right <= innerWidth - 8`).
4. **Opening the Cloud drawer while scrolled halfway down on mobile, then switching tabs (`Destinations`, `Add`, `rclone.conf`) and closing via Close/backdrop/`Escape`** — must lock/restore `body.drawer-open`, keep all inputs `>=16px` font-size on mobile, and never trap scroll after close.
5. **Short landscape phone (`667×375`) and ultra-narrow portrait (`320×568`)** — header, vitals, chart, logs, tracker buttons, and drawer textarea must all fit and remain interactive without clipped buttons or horizontal scrollbar.

---

### Task 1: Baseline Viewport & Structural CSS (Safe Areas, Overflow, Flex/Grid Safety)

**Files:**
- Modify: `dashboard/public/index.html`

**Interfaces:**
- Consumes: existing HTML/CSS in `dashboard/public/index.html` (lines 4–9, 60–120, 402–468, 518–793, 795–954, 1015–1112).
- Produces: safe-area-aware base styles, `body.drawer-open` scroll lock rule, `.log-box` / `.drawer-body` scroll containment, `.task-name` truncation safety, `touch-action: pan-y` on `.chart-stage`, `100dvh` on `.drawer`, and `overflow-wrap: anywhere` on `.log-line`.

- [x] **Step 1: Update viewport meta tag**
  - Change line 5 in `dashboard/public/index.html` to include `viewport-fit=cover`:
    `<meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover" />`

- [x] **Step 2: Apply base overflow, safe-area padding, and scroll-lock rules**
  - Add `overflow-x: clip;` on `html, body`.
  - Update `body` padding to respect safe areas:
    `padding: max(16px, env(safe-area-inset-top)) max(20px, env(safe-area-inset-right)) max(32px, env(safe-area-inset-bottom)) max(20px, env(safe-area-inset-left));`
  - Add `body.drawer-open { overflow: hidden; }`.

- [x] **Step 3: Fix intrinsic sizing, wrapping, and scroll containment rules**
  - `.vital-label`: add `flex-wrap: wrap;` and `row-gap: 4px;`; give right-side mono labels `min-width: 0; max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;`.
  - `.net-pair`: add `min-width: 0;` and `flex: 1; min-width: 0;` on its child `<div>` blocks.
  - `.panel-title-wrap`: add `min-width: 0;`.
  - `.chart-stage`: change `touch-action: none;` to `touch-action: pan-y;`.
  - `.log-box`: add `overscroll-behavior: contain; -webkit-overflow-scrolling: touch;`.
  - `.log-line`: add `overflow-wrap: anywhere;`.
  - `.task-name`: add `flex: 1; min-width: 0;`.
  - `.task-meta`: add `gap: 8px; flex-wrap: wrap;`.
  - `.drawer`: add `height: 100dvh; max-height: 100dvh;`.
  - `.drawer-hdr`: include top/side safe-area padding (`padding-top: max(16px, env(safe-area-inset-top))`, right safe area).
  - `.drawer-tabs`: add `overflow-x: auto; white-space: nowrap; scrollbar-width: none; -webkit-overflow-scrolling: touch;`.
  - `.drawer-body`: add `overscroll-behavior: contain; -webkit-overflow-scrolling: touch; padding-bottom: max(16px, env(safe-area-inset-bottom));`.
  - `.textarea`: change `min-height: 280px;` to `min-height: clamp(180px, 42dvh, 320px);`.
  - `.toast-stack`: respect right/bottom safe-area insets.

- [x] **Step 4: Quick sanity check**
  - Run: `node -e "const fs=require('fs'),h=fs.readFileSync('dashboard/public/index.html','utf8'); console.log({viewportFit:h.includes('viewport-fit=cover'),drawerOpen:h.includes('body.drawer-open'),panY:h.includes('touch-action: pan-y'),dvh:h.includes('100dvh'),anywhere:h.includes('overflow-wrap: anywhere')});"`
  - Expected: all 5 fields `true`.

- [x] **Step 5: Commit**
  - `git add -- dashboard/public/index.html`
  - `git commit -m "Harden base responsive sizing, safe areas, and scroll containment"`

---

### Task 2: Complete Multi-Resolution Breakpoints & Touch Ergonomics

**Files:**
- Modify: `dashboard/public/index.html` (`@media` block currently lines 1135–1172)

**Interfaces:**
- Consumes: Task 1 base styles and existing DOM classes (`.header`, `.brand`, `.service-group`, `.header-actions`, `.theme-popover`, `.vitals-grid`, `.workspace`, `.left-col`, `.ops-card`, `.chart-stage`, `.log-toolbar`, `.log-divider`, `.log-box`, `.dest-row`, `.tracker-actions`, `.toast-stack`, `.btn`, `.btn-sm`, `.seg-btn`, `.input`, `.select`, `.textarea`).
- Produces: complete responsive stylesheet covering `1200px`, `1080px`, `640px`, `340px`, `max-height: 520px`, and `pointer: coarse`.

- [x] **Step 1: Add `1081px–1200px` small-laptop/large-tablet breakpoint**
  - `@media (max-width: 1200px)`:
    - `.vitals-grid`: `grid-template-columns: repeat(3, minmax(0, 1fr));`
    - `.vitals-grid > .card:first-child`: `grid-column: span 2;` (row 1: Network + Host; row 2: CPU + Memory + Disk — balanced 2×3 with zero empty slots).
    - `.workspace`: `grid-template-columns: minmax(0, 1.5fr) minmax(290px, 1fr);`

- [x] **Step 2: Upgrade `<=1080px` tablet breakpoint with mobile-first panel order**
  - `@media (max-width: 1080px)`:
    - `.vitals-grid`: `grid-template-columns: repeat(2, minmax(0, 1fr));`
    - `.vitals-grid > .card:first-child`: `grid-column: span 2;`
    - `.workspace`: `display: flex; flex-direction: column; gap: 12px;`
    - `.left-col`: `display: contents;`
    - `.left-col > .card:first-child`: `order: 1;` (Real-Time Traffic)
    - `.ops-card`: `order: 2;` (Active Operations)
    - `.left-col > .card:last-child`: `order: 3;` (Upload Log Stream)

- [x] **Step 3: Replace `<=560px` with full `<=640px` mobile breakpoint**
  - `body`: `padding: max(10px, env(safe-area-inset-top)) max(10px, env(safe-area-inset-right)) max(24px, env(safe-area-inset-bottom)) max(10px, env(safe-area-inset-left));`
  - `.card`: `padding: 12px 13px;`
  - `.header`: `display: flex; flex-wrap: wrap; align-items: center; gap: 8px;` with `.header-actions { display: contents; }` so items lay out cleanly across 3 compact rows even at `320px` with zero DOM changes:
    - Row 1: `.brand { order: 0; }` (left) + `#conn-status { order: 1; margin-left: auto; }` (right).
    - Row 2: `.service-group { order: 2; flex: 1 0 100%; flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; -webkit-overflow-scrolling: touch; padding-bottom: 2px; }` (with `.service-pill { flex-shrink: 0; }`).
    - Row 3: `#cloudMgrBtn { order: 3; flex: 1; }` + `.theme-wrap { order: 4; flex: 1; }` (with `#themeSwitcherBtn { width: 100%; }`).
  - `.header .brand-path`: hide (`display: none;`) on narrow phones to save horizontal room.
  - `.theme-popover`: `position: fixed; left: 12px; right: 12px; top: auto; bottom: calc(12px + env(safe-area-inset-bottom)); width: auto; max-width: none; z-index: 120;` so it always stays fully on-screen.
  - `.vitals-grid`: keep `grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 8px;` with `.vitals-grid > .card:first-child { grid-column: span 2; }` (Network full width, Host/CPU/Memory/Disk in compact 2×2 grid).
  - `.vital-kpi`: `font-size: 18px;`, `.net-pair { gap: 10px; }`.
  - `.chart-stage`: `height: 168px; grid-template-columns: 46px minmax(0, 1fr); padding: 8px 8px 6px; gap: 4px 6px;`
  - `.chart-controls`: `width: 100%; justify-content: space-between;`
  - `.chart-legend`: `width: 100%; margin-right: 0;`
  - `.log-toolbar`: `width: 100%;` with `.log-toolbar .segmented { width: 100%; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); }`, `.log-divider { display: none; }`, and `.log-toolbar > .btn { flex: 1; }`.
  - `.log-box`: `height: 210px; padding: 8px 10px;` and `.log-line { font-size: 11px; }`.
  - `.drawer`: `width: 100vw; border-left: none;`.
  - `.drawer-tabs`: `padding: 8px 14px 0;`.
  - `.drawer-body`: `padding: 14px 14px max(16px, env(safe-area-inset-bottom));`.
  - `.dest-row`: `flex-direction: column; align-items: stretch; gap: 8px;` with `.dest-actions { justify-content: flex-end; }`.
  - `.toast-stack`: `left: 12px; right: 12px; bottom: calc(12px + env(safe-area-inset-bottom)); max-width: none;`.
  - `.input, .select, .textarea`: `font-size: 16px;` (prevent iOS auto-zoom).

- [x] **Step 4: Add `<=340px`, short landscape (`max-height: 520px`), and `@media (pointer: coarse)` rules**
  - `@media (max-width: 340px)`:
    - `.card`: `padding: 11px 11px;`
    - `.vitals-grid`: `grid-template-columns: minmax(0, 1fr);`
    - `.vitals-grid > .card:first-child`: `grid-column: span 1;`
    - `.tracker-actions`: `grid-template-columns: minmax(0, 1fr);`
  - `@media (max-height: 520px)`:
    - `body`: `padding-top: max(8px, env(safe-area-inset-top)); padding-bottom: max(12px, env(safe-area-inset-bottom));`
    - `.chart-stage`: `height: 140px;`
    - `.log-box`: `height: 160px;`
    - `.drawer-hdr`: `padding: max(10px, env(safe-area-inset-top)) 14px 10px;`
  - `@media (pointer: coarse)`:
    - `.btn, .service-pill, .drawer-tab, .theme-option`: `min-height: 40px;`
    - `.btn-sm, .seg-btn`: `min-height: 36px; padding-left: 10px; padding-right: 10px;`
    - `.input, .select, .textarea`: `font-size: 16px;`

- [x] **Step 5: Verify no broken CSS braces or missing rules**
  - Run: `node -e "const fs=require('fs'),h=fs.readFileSync('dashboard/public/index.html','utf8'),css=h.match(/<style>([\s\S]*?)<\/style>/)[1]; const o=(css.match(/\{/g)||[]).length, c=(css.match(/\}/g)||[]).length; console.log({open:o,close:c,balanced:o===c}); if(o!==c) process.exit(1);"`
  - Expected: `balanced: true`.

- [x] **Step 6: Commit**
  - `git add -- dashboard/public/index.html`
  - `git commit -m "Add multi-resolution breakpoints, mobile ordering, and touch targets"`

---

### Task 3: JS Hardening (Chart Tooltip Clamping, Touch Inspect, Drawer Scroll Lock)

**Files:**
- Modify: `dashboard/public/index.html` (JS sections around lines 1696–1818 and 2280–2293)

**Interfaces:**
- Consumes: `#chartPlot`, `#trafficTooltip`, `#cloudDrawer`, `#cloudBackdrop`, `renderHoverOverlays()`, `updateChartTooltip(clientX)`, `openCloudDrawer(tab)`, `closeCloudDrawer()`.
- Produces: edge-clamped `#trafficTooltip` positioning, touch tap/scrub + outside-tap dismissal on chart, and `body.drawer-open` toggling in `openCloudDrawer`/`closeCloudDrawer`.

- [x] **Step 1: Clamp `#trafficTooltip` horizontally inside `#chartPlot` in `renderHoverOverlays()`**
  - After setting tooltip `innerHTML` and adding `.visible`, measure `const plotW = elChartPlot.clientWidth; const tipW = elChartTooltip.offsetWidth;` and compute anchor `const anchorX = (xPct / 100) * plotW;`.
  - Prefer placing right (`anchorX + 12`) if it fits within `plotW - 4`, else left (`anchorX - tipW - 12`), and finally clamp `left = Math.max(4, Math.min(rawLeft, plotW - tipW - 4))` with `right = 'auto'`.
  - This guarantees zero left/right clipping at `xPct = 0%`, `50%`, or `100%` on a `320px` plot.

- [x] **Step 2: Support touch tap/scrub and outside-tap dismissal on the chart**
  - On `elChartPlot`, handle `pointerdown` (updates tooltip immediately for touch/mouse tap), `pointermove` (updates during hover or drag), `pointercancel` (hides tooltip), and keep `pointerleave` hiding tooltip for fine pointers (`e.pointerType !== 'touch'`).
  - Add a `document.addEventListener('pointerdown', ...)` listener that clears `hoverIndex = null` and calls `renderHoverOverlays()` when tapping outside `elChartPlot`.

- [x] **Step 3: Lock background scroll while the Cloud drawer is open**
  - In `openCloudDrawer()`: add `document.body.classList.add('drawer-open');`.
  - In `closeCloudDrawer()`: add `document.body.classList.remove('drawer-open');`.
  - Verify `Escape` key handler and backdrop click both call `closeCloudDrawer()`.

- [x] **Step 4: Syntax-check inline JavaScript**
  - Run: `node -e "const fs=require('fs'),h=fs.readFileSync('dashboard/public/index.html','utf8'),scripts=[...h.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/g)].map(m=>m[1]).filter(s=>s.trim()); scripts.forEach((s,i)=>new Function(s)); console.log('JS syntax OK:',scripts.length);"`
  - Expected: `JS syntax OK: 1`.

- [x] **Step 5: Commit**
  - `git add -- dashboard/public/index.html`
  - `git commit -m "Clamp chart tooltip on narrow plots, support touch inspect, and lock drawer scroll"`

---

### Task 4: Cross-Resolution Automated Verification & Edge-Case Audit

**Files:**
- Temporary scratch harness (outside repo, e.g. `/tmp/verify-live-responsive.mjs` or artifact scratch dir — delete or leave out of git)
- Inspect: `dashboard/public/index.html`

**Interfaces:**
- Consumes: finished `dashboard/public/index.html`.
- Produces: pass/fail verification matrix across all required viewports + edge cases (long strings, tooltip clamping, theme popover bounds, drawer scroll lock & input font-size).

- [x] **Step 1: Run multi-viewport headless Chromium audit via Node + CDP (no new npm deps)**
  - Start an in-process HTTP server serving `dashboard/public/index.html` with mocked `/socket.io/socket.io.js` emitting realistic live data including:
    - Long unbroken OS/hostname/download filename/log URL strings (Review Focus #1).
    - Populated downloads, uploads, and cloud destinations.
  - Launch Chromium with `--headless=new --remote-debugging-port=0` and inspect these viewports:
    - `320×568` (ultra-narrow portrait)
    - `360×740` (small Android)
    - `390×844` (iPhone 14)
    - `430×932` (large phone)
    - `667×375` (short landscape phone)
    - `768×1024` (tablet portrait)
    - `1024×768` (tablet landscape)
    - `1152×720` (small laptop)
    - `1280×800` (laptop)
    - `1440×900` (desktop)
    - `1920×1080` (ultrawide)
  - Assert on every viewport:
    1. `document.documentElement.scrollWidth <= window.innerWidth` (zero horizontal overflow).
    2. On `<=1080px`: `ops.top < logs.top` and `chart.top < ops.top` (Traffic → Active Operations → Logs order).
    3. On `360–640px`: vitals cards form 2×2 below full-width Network Load; on `320px`: 1-col cleanly.
    4. Theme popover open: `popoverRect.left >= 0 && popoverRect.right <= window.innerWidth`.
    5. Chart tooltip at left (`0%`), center (`50%`), and right (`100%`) edge: `tipRect.left >= plotRect.left && tipRect.right <= plotRect.right`.
    6. Cloud drawer open: `body.classList.contains('drawer-open')`, `overflow === 'hidden'`, all drawer inputs `computed font-size >= 16px` on `<=640px`, and closing via `Escape` restores scroll lock.

- [x] **Step 2: Visually inspect mobile, tablet, landscape, and desktop screenshots**
  - Capture screenshots for `320×568`, `390×844`, `667×375`, `768×1024`, `1152×720`, and `1440×900` (plus open Cloud drawer and Theme popover on `390×844`), inspect via `read_file`, fix any visual polish defects found, and re-run affected checks.

- [x] **Step 3: Clean up temporary verification files & confirm `git status` / `git diff --stat`**
  - Run: `git status && git diff --stat`
  - Expected: clean working tree (or only intended commits on `dashboard/public/index.html`, spec, and plan).
