# Tasks

## 1. Sidebar collapse

- [x] 1.1 Add `sidebarCollapsed` state to `MainView.svelte`, initialized `true`, loaded from persisted UI state on mount and saved on change.
- [x] 1.2 Add collapse/expand toggle button (`data-testid="sidebar-toggle"`, `aria-expanded`, `aria-controls`, 44px target) and apply the `sidebar-collapsed` class to `.workspace-shell`.
- [x] 1.3 Collapsed presentation: hide labels/count/vault-status text; keep brand symbol, nav icons, status dot, and icon-only Lock button with `title` + `aria-label` on all icon-only controls.
- [x] 1.4 CSS in `app.css`: switch `.workspace-shell` grid column for the collapsed class, rail styling, and a 150–200ms transition respecting `prefers-reduced-motion`; keep focus on the toggle after activation.

## 2. Compact workspace header

- [x] 2.1 Restructure header into two rows: title + count + Add credential; search + sort + category/tag chips inline below. Remove the standalone filter bar label.
- [x] 2.2 Reduce header paddings/typography in `app.css` so credential content starts within ~120px of the pane top on desktop; ensure narrow viewports wrap without horizontal scroll.
- [x] 2.3 Preserve all existing `data-testid`s (`add-button`, `search-input`, `sort-select`, `filter-*`, `tag-*`).

## 3. Editor sheet polish (create + edit)

- [x] 3.1 Restructure `EditorView.svelte` into form > sticky header (title + ✕ `data-testid="editor-close"`, calls existing `requestClose`) / scrollable body / sticky footer (Save `type="submit"` primary + Cancel ghost).
- [x] 3.2 CSS: `.sheet` flex-column with zero padding; `.sheet-header`, `.sheet-body` (`overflow-y:auto`), `.sheet-footer` with elevated background and top border.
- [x] 3.3 Improve section grouping/rhythm (headings, gaps, helper hints) for Item, Models, API Keys, TOTP, Notes & Tags without moving fields or changing validation/save logic.
- [x] 3.4 Keep every existing `data-testid`; verify Escape and focus-trap behavior still work with the new structure.

## 4. Tests & verification

- [x] 4.1 Add/extend `tests-ui` coverage: sidebar renders collapsed by default, toggles and persists, collapsed icon-only items have accessible names; header fits two rows on desktop width.
- [x] 4.2 Add/extend editor tests: sticky close button visible while body scrolls (or header/footer exist outside scroll region), ✕ triggers the unsaved-changes guard, Save still submits the form.
- [x] 4.3 Run `pnpm run test:ui` and `pnpm run check`; fix selector fallout only where markup necessarily changed.
- [x] 4.4 Manual pass in `pnpm tauri dev`: launch → sidebar collapsed; expand + relaunch → expanded; editor scroll keeps header/footer visible; check reduced-motion and narrow widths.
