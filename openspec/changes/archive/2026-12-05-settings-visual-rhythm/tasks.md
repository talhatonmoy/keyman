# Tasks

## 1. Typography & spacing rhythm

- [x] 1.1 Raise `.hint` to 12px with 1.5 line-height in `src/app.css`.
- [x] 1.2 Normalize `.settings-control-group` to the shared rhythm: 8px (`--km-space-2`) inner gap, 12px (`--km-space-3`) card padding, card geometry (raised surface, `--km-border-subtle` border, `--km-radius-md` radius).
- [x] 1.3 Restyle `.settings-sensitive-control` with the same card geometry and a danger-mixed border (replacing the border-top treatment); normalize inner `h4` headings to 12.5px/600.

## 2. Action hierarchy

- [x] 2.1 ShortcutSection: make "Record new shortcut" `variant="primary"`; keep Retry/Restore/Cancel ghost.
- [x] 2.2 SecuritySection: make "Change master password" `variant="primary"`; keep feedback and pending behavior unchanged.
- [x] 2.3 BackupsSection: make "Save backup folder" and "Export now" `variant="primary"`; keep "Import and replace vault" danger.
- [x] 2.4 Align `.settings-quit` card geometry (padding/radius tokens) with the section cards; keep danger styling and test ids.

## 2b. Native backup pickers (revised in)

- [x] 2b.1 Add `dialog:default` to `src-tauri/capabilities/default.json` permissions and `@tauri-apps/plugin-dialog` to package dependencies; run `pnpm install`.
- [x] 2b.2 Add `pickBackupFolder`, `pickExportDestination`, `pickImportFile` wrappers in `src/lib/api.ts` (resolve `null` on cancel/failure).
- [x] 2b.3 BackupsSection: add browse buttons (`settings-browse-folder`, `settings-browse-export`, `settings-browse-import`) beside each path field; picked values populate the existing bound inputs; cancel leaves fields untouched.
- [x] 2b.4 Extend tests: picker wrappers mocked to return a path populate the fields; cancel/failure leaves fields unchanged; existing typed-path handlers still work.

## 3. Tests & verification

- [x] 3.1 Add rhythm-coverage assertions: `.hint` ≥12px, card properties on `.settings-control-group`, and expected `data-variant` on the mapped action buttons.
- [x] 3.2 Run `pnpm run test:ui` and `pnpm run check`; fix fallout only if markup changes require it.
- [x] 3.3 Manual pass over all six settings sections in light and dark themes: rhythm consistency, card readability, action hierarchy; verify backup export→import round-trip works end-to-end with a real file.
