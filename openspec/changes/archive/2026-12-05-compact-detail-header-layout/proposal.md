# Proposal

## Why

In the main workspace, the combined vertical stack of the workspace header and the credential detail pane's header (kind eyebrow, title, account, and primary action buttons) consumes roughly half of the window height, leaving the scrollable detail content — Connection, API Keys, Models, Notes & Tags — squeezed into around 40% of the screen. Users must scroll constantly to reach the fields they actually operate on, which contradicts the app's compact-utility positioning.

## What Changes

- Compress the credential detail header into a single dense row that merges identity (kind, title, account) and primary actions (Edit, Delete, favorite), eliminating the stacked primary-action row.
- Reduce workspace-header vertical density so the title row and controls row together occupy a fixed compact band (~20% of the viewport at default sizes, and never more on typical desktop heights).
- Establish a proportional budget for the workspace pane: scrollable credential content gets ≥80% of the pane's height; all fixed headers combined get ≤20%.
- Keep all existing controls reachable: search, sort, filters, favorite, edit, delete, and back navigation remain present, just reorganized denser.
- Preserve narrow-viewport degradation (controls wrap; detail header keeps a Back control) without horizontal scrolling.
- Honor reduced motion and keep existing keyboard focus order and test ids stable where controls remain.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `credential-detail-experience`: The detail header becomes a single-row compact identity+actions band and the detail scroll region is guaranteed the majority (≥80%) of the detail pane's height.
- `workspace-layout`: The workspace header density requirement is tightened to an explicit proportional budget (header ≤20% of pane height, content ≥80%).

## Impact

- `src/features/credentials/CredentialDetail.svelte` — restructure detail header markup (merge identity row and action row).
- `src/features/credentials/MainView.svelte` — possible minor restructuring of workspace header rows.
- `src/app.css` — density/height rules for `.workspace-header`, `.detail-header`, `.detail-primary-actions`, `.detail-scroll`, and the master/detail grid.
- UI tests under `tests-ui/` that assert header structure or test ids.
