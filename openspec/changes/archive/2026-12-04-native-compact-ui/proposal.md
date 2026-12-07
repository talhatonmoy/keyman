# Proposal

## Why

KeyMan's interface uses a web/touch sizing system (14px body, 12-13px secondary, 44px minimum targets, 1000×680 window) inside a small native desktop window. Every control renders oversized, the workspace reads as a web app rather than a native macOS utility, and the inner screens — Settings sections and the credential create/edit forms — present full-width stacked web-form layouts that feel wrong in a native panel. The user asked for a compact native density while keeping the graphite/teal identity.

## What Changes

- Introduce a compact native token tier: 13px base text, 11px secondary, 32px control height, 28px compact row height, 6px radius, tighter spacing rhythm — both themes, graphite/teal identity unchanged.
- Resize the main window to 800×560 default, 640×440 minimum.
- Replace the floating Settings modal sheet with a full-window native-preferences layout (sidebar categories + detail pane, no backdrop), in the style of System Settings.
- Recompose the credential editor as a compact two-column grouped form (inset fields, tighter key rows).
- Compact the vault create/unlock forms (tighter centered forms, smaller field groups).
- Apply a density-only pass to the workspace dashboard (rows, list padding, sidebar) — layout structure unchanged.
- No new dependencies; existing Svelte primitives (`Button`, `Icon`, field styles) restyled via tokens rather than replaced.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `ui-ux-quality`: Density and native-presentation requirements change — compact native sizing tier, full-window Settings presentation replacing the modal sheet, compact form layouts for editor and vault lifecycle screens, and window dimensions suited to a desktop utility.

## Impact

- `src/app.css`: token tier redefinition (typography, control heights, spacing, radius), shared control restyling.
- `src-tauri/tauri.conf.json`: window default/min dimensions.
- `src/features/settings/`: SettingsView restructured from modal sheet to full-window layout; section shells restyled.
- `src/features/credentials/EditorView.svelte`, `MainView.svelte`, `CredentialList.svelte`, `CredentialDetail.svelte`: compact form grouping and density pass.
- `src/features/vault/CreateVaultView.svelte`, `UnlockView.svelte`: compact form presentation.
- Existing component tests may need selector/size expectation updates; no behavior or IPC changes.
