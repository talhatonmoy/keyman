# Tasks

## 1. Compact token tier and window

- [x] 1.1 Redefine the semantic type/control tier in `src/app.css`: 13px base text, 11px secondary, `--km-control-h: 32px`, `--km-row-h: 28px`, radii 5/6/10px, component paddings one step tighter; replace `--km-target-min` usages in pointer contexts with `--km-control-h`; verify both themes and `pnpm check && pnpm test:ui`.
- [x] 1.2 Set the main window to 800×560 default with 640×440 minimum in `src-tauri/tauri.conf.json` and verify layout integrity at both minimum and large sizes in the dev runtime.

## 2. Settings full-window layout

- [x] 2.1 Restructure `SettingsView` from a modal backdrop sheet into a full-window view state composed by `App.svelte`, with a sidebar section list plus detail pane; verify opening Settings replaces the workspace, no backdrop renders, and `pnpm test:ui` passes.
- [x] 2.2 Verify section navigation, Back behavior, Escape handling, focus trap retargeting, dirty-close confirmation, and small-width (≤700px) list/detail collapse; update affected component tests.

## 3. Compact forms

- [x] 3.1 Recompose `EditorView` as compact two-column grouped fields (Name|URL, Username|Password) at ≥700px collapsing to single column below, 32px inputs, tightened key rows and 11px section headings; verify editor component tests and keyboard flow.
- [x] 3.2 Compact `CreateVaultView` and `UnlockView` (centered form, 32px inputs, 11px help/error text, reduced paddings); verify lifecycle component tests.

## 4. Dashboard density pass

- [x] 4.1 Apply density-only adjustments to `MainView`, `CredentialList`, and `CredentialDetail` (row heights via `--km-row-h`, one-step padding reductions, sidebar item heights) with no structural change; verify search/filter/selection/detail tests still pass and both themes render correctly.

## 5. Verification

- [x] 5.1 Run `pnpm check`, `pnpm test:ui`, and the dev runtime acceptance across unlock, workspace, editor, Settings (all six sections), create, and recovery at 640×440 and ≥1000px widths in both themes with keyboard-only navigation; record results.
