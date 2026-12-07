# Proposal

## Why

The multi-key and model-test functionality works, but its detail view is cramped, visually weak, and hard to navigate, while standard Copy/Paste shortcuts no longer behave reliably after the AppKit lifecycle change. A user also continues to observe API-key exposure, so public credential surfaces need stronger privacy guarantees independent of presentation.

## What Changes

- Restructure expanded credential information into a full-width, grouped detail region below a compact card summary instead of nesting controls in the narrow card title column.
- Replace API-detail eye icons with disclosure controls; establish readable text, contrast, consistent spacing, larger hit targets, and keyboard/accessibility feedback.
- Group base URL, API keys, models, notes, and tags predictably. Centralize test-key selection above the models and keep model-test progress and results readable without resizing controls.
- Restore standard macOS Copy, Cut, Paste, and Select All behavior through the app’s menu and first-responder chain in API-key, password, note, and other editable fields.
- Prevent background card expansion from interfering with text selection, and constrain credential quick-copy shortcuts to list interactions with visible discoverability.
- Audit every public library surface and accessibility output for raw API-key representation, including migrated records where canonical `apiKeys` may be missing; preserve copy and selected-key test operations without visual disclosure.
- Preserve the installed feature behavior and existing graphite/teal identity; this is a focused native macOS detail-view refinement, not a wholesale app redesign.

## Capabilities

### New Capabilities

- `credential-detail-experience`: Owns the layout, typography, disclosure, interaction targets, model-test presentation, and accessibility of credential summaries and expanded details.
- `credential-editing-keyboard-input`: Owns standard text-edit shortcuts, first-responder routing, text selection, and the separation between text editing and credential quick-copy interactions.
- `api-key-display-privacy`: Owns the prohibition against displaying or announcing raw API-key material in library/public credential surfaces, including legacy records and accessibility output.

### Modified Capabilities

None. No archived main capability specs exist yet. The related earlier proposal/spec deltas remain in flight and are not treated as archived behavior.

## Impact

- `Sources/KeyMan/Views.swift`: card summary and newly extracted credential-detail components; shared field/copy/disclosure styles; API editor and note-field keyboard behavior.
- `Sources/KeyMan/KeyManApp.swift`: standard AppKit Edit menu and panel focus/first-responder coordination, without changing the now-working global open/close shortcut.
- `Sources/KeyMan/AppState.swift`: narrowly scoped text-selection or quick-copy state if needed; preserve current copy/test business operations.
- `Sources/KeyManCore/Models.swift` and `VaultStore.swift`: compatibility helpers only if necessary to guarantee legacy records do not bypass concealment; no schema change is planned.
- `Sources/KeyMan/ThemeManager.swift` and the `KM` tokens: a compact native typography, hit-target, and detail-surface system usable in both light and dark modes.
- `Tests/CoreTests.swift` and focused UI verification fixtures: standard keyboard behavior, interaction boundaries, and privacy/legacy-path regression coverage.
- `README.md`: corrected keyboard shortcut documentation.
- No new third-party dependencies or network behavior changes.

### Verification Note

The current code shows fixed concealment indicators for API details and no API reveal call, but a user observes raw exposure in the built app. The apply work MUST reproduce that observation against the delivered bundle, identify every remaining display surface, and record an actual-scenario privacy verification rather than relying solely on source inspection.
