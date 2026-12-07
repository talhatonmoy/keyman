# Design

## Context

- Stack: Svelte 5 (runes) + Tauri 2, single global stylesheet `src/app.css` with `--km-*` design tokens. No component library.
- Layout today: `.workspace-shell` is a CSS grid `200px + 1fr`; the header region stacks three blocks (`.workspace-header` ~25px padding + 25px h1, `.workspace-controls`, `.filterbar`). The editor is a centered modal sheet (`.sheet`, min(560px, 92vw)) whose heading scrolls away with the form.
- Existing conventions: `data-testid` hooks on interactive elements, 44px `--km-target-min` targets, `aria-pressed`/`aria-invalid` patterns, `pushEscapeHandler` stack, `confirmDialog` for destructive/unsaved flows.

## Goals / Non-Goals

**Goals**
1. Sidebar collapses to an icon rail and defaults to collapsed at launch.
2. Header region shrinks to ≤2 rows on desktop so content starts near the top.
3. Editor sheet gets sticky header (title + ✕), sticky footer (Save/Cancel), grouped sections — without touching validation, save payload, or duplicate-resolution logic.

**Non-Goals**
- Redesigning the credential list/detail panes, theming, or the settings sheet.
- Changing editor fields, validation rules, save semantics, or the API.
- Adding a new persistence backend — reuse whatever local UI state mechanism exists (check `ui-state-persistence` consumers during implementation; if none suitable, use localStorage under a `km.` prefix consistent with existing usage).

## Decisions

### D1: Sidebar collapse — CSS-grid column + class toggle
- `MainView.svelte` holds `let sidebarCollapsed = $state(true)` (default true = collapse by default), initialized from persisted state on mount.
- `.workspace-shell` gets a `sidebar-collapsed` class; grid column switches `200px ↔ 64px` (using an explicit transition is not possible on grid columns cheaply, so animate the sidebar's inner contents' opacity/transform and let the column snap — a 150–200ms width transition via `grid-template-columns` is acceptable in modern WebKit/Tauri, verified during implementation; fall back to snap if janky).
- Collapsed presentation: hide `.brand-name`, nav labels, `.nav-count` text, and vault status text; keep the brand symbol, icons, status dot, and Lock button (icon-only with `aria-label`). Every icon-only control gets `title` + `aria-label`.
- Toggle button: chevron icon, `aria-expanded`, `aria-controls="workspace-sidebar"`, `data-testid="sidebar-toggle"`, placed at the top of the sidebar (or header). ≥44px target.
- Persist under the same local UI state mechanism used elsewhere; key `sidebarCollapsed`.

### D2: Header compaction — two-row header
- Row 1: `h1` "Credentials" + item count + Add credential button (right-aligned).
- Row 2: search field (flex-grow), sort select, and the filter chips inline; tag chips move onto the same wrapping row rather than a separate bar. Reduce paddings: `.workspace-header` padding `16px 20px 10px`, controls row `8px 20px 10px`.
- Remove the standalone `.filter-label` text; category chips keep counts. Keep all existing `data-testid`s (`search-input`, `sort-select`, `filter-all`, `filter-<name>`, `tag-<tag>`, `add-button`) so tests survive.

### D3: Editor sheet — sticky header/footer via flex column
- `.sheet` becomes `display:flex; flex-direction:column; padding:0` with three children: `header.sheet-header` (title + ✕ close button, `flex:none`), `form.sheet-body` (`flex:1; overflow-y:auto; padding: var(--km-space-4)`), `footer.sheet-footer` (Save primary + Cancel ghost, `flex:none`, subtle top border, background elevated).
- The ✕ close button satisfies the existing `credential-editor` "Explicit close button" requirement; it calls the existing `requestClose()` (keeps the dirty-guard dialog). `Escape` behavior unchanged.
- Section grouping: wrap existing `.form-section` blocks with a slightly larger heading style and consistent `--km-space-3` rhythm; add subtle helper text under section titles where valuable. No field moves between sections; API-key/model row layout stays but gets consistent 8px gaps and full-width inputs.
- The `<form>` must wrap the body so submit-on-Enter still works; the Save button moves into the footer but stays `type="submit"` with the form — use `<form>` as the outer element containing header/body/footer, with the body being the scrollable region (keeps form semantics intact).
- Keep all `data-testid`s: `editor-sheet`, `editor-title`, `editor-save`, `editor-cancel`, etc. Add `editor-close` for the ✕.

### D4: Motion & a11y
- Transitions 150–200ms, ease-out; respect `prefers-reduced-motion` (existing tokens if present; otherwise a media query disabling the sidebar width transition).
- Focus management unchanged: focus trap in editor stays; after toggling sidebar collapse, focus stays on the toggle button.
- Contrast: collapsed rail uses existing tokens; no new colors.

## Risks / Trade-offs

- Grid-column animation can cause repaint cost — acceptable in a Tauri desktop window; fallback is a snap transition (still spec-compliant).
- Sticky footer reduces visible form height by ~60px on short windows; the sheet already scrolls, so net UX is positive.
- Tests asserting exact header structure may need updates; keep test ids stable to minimize churn.

## Migration Plan

1. CSS + markup changes in MainView (sidebar + header), then EditorView (sheet structure), then app.css.
2. Run `pnpm run test:ui` and `pnpm run check`; update selectors only where markup necessarily changed.
3. Manual check: default-collapsed at launch, persistence after expand + relaunch, editor scroll behavior.

## Open Questions

- None blocking. Persistence mechanism to be confirmed against existing `ui-state-persistence` implementation during apply.
