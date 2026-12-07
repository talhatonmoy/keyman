# Tasks

## 1. Workspace header density

- [x] 1.1 In `src/app.css`, reduce `.workspace-header` padding to ~10px top / 8px bottom and gap to ~6px.
- [x] 1.2 Compact the title row: h1 to ~17–18px, header-sub inline with or beside the title (hide on narrow widths as already done), shrink Add-credential button vertical footprint while keeping ≥44px hit target via padding.
- [x] 1.3 Verify the controls row (search/sort/filters) fits one row at default width and wraps without horizontal scroll at narrow widths.

## 2. Detail header single-row restructure

- [x] 2.1 In `src/features/credentials/CredentialDetail.svelte`, merge the identity block and `.detail-primary-actions` into one `.detail-header` row: back control, kind eyebrow (inline chip/prefix), title (~16–17px, truncated with tooltip), account (truncated secondary), then right-aligned favorite, Edit, Delete.
- [x] 2.2 Remove the standalone `.detail-primary-actions` block; delete or repurpose its CSS in `src/app.css`; set `.detail-header` to a single-row flex layout with ~10px/20px padding.
- [x] 2.3 Condense Edit/Delete to icon buttons with `aria-label` + `title` on narrow widths (labels may remain on wide widths if they fit without wrapping); keep `busy`/disabled states on Delete.
- [x] 2.4 Preserve test ids (`detail-back`, `favorite-*`, `edit-*`, `delete-*`), favorite `aria-pressed`, and focus order (back → favorite → edit → delete).

## 3. Proportion verification

- [x] 3.1 Confirm at the app's default desktop window size that workspace header + detail header combined measure ≤20% of the pane height (≈140px absolute ceiling) and `.detail-scroll` visibly dominates the pane.
- [x] 3.2 Check short-window behavior: fixed headers use the absolute pixel cap so controls never clip; scroll region stays usable.
- [x] 3.3 Check narrow (<880px) detail pane: single-row header wraps or condenses without horizontal scroll; Back navigation intact.

## 4. Tests and regression

- [x] 4.1 Update `tests-ui/` assertions that reference `.detail-primary-actions` or two-row header structure; add/adjust a check that Edit and Delete remain operable in the compact row.
- [x] 4.2 Run the UI test suite and fix regressions.
- [x] 4.3 Manual pass: light/dark themes, reduced motion, keyboard-only navigation through the compact headers, long title/account truncation tooltips.
