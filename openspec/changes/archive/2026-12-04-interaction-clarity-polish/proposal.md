## Why

KeyMan’s current UI is visually polished, but several interaction patterns are unclear or brittle: the sort control is ambiguous, long lists hide their scrollbar, settings content can clip, and the editor has no room for overflow. This change fixes those interaction gaps so the app feels predictable and complete.

## What Changes

- Make sort state explicit and the whole control tappable, not just the icon.
- Always show the vertical scrollbar on the credential list when content overflows.
- Redesign CredentialRow action buttons with clearer affordances and tooltips.
- Improve empty-state guidance with the primary add-item shortcut.
- Add keyboard-shortcut hints to icon-only controls in the header.
- Fix Settings window sizing/layout so detail content never clips.
- Add one-line descriptions to Settings list rows.
- Add an explicit back navigation path in Settings detail views.
- Make editor scrollable and improve grouping for conditional fields.

## Capabilities

### New Capabilities

- `opening-screen-interaction`: Sort control clarity, scrollbar visibility, row action affordances, empty-state guidance, and shortcut hints on the main vault screen.
- `settings-navigation`: Settings list descriptions, explicit back navigation, and window sizing that prevents content clipping.
- `editor-scroll-layout`: Scrollable editor body, clearer conditional grouping, and tighter TOTP row layout.

### Modified Capabilities

- None.

## Impact

- `Sources/KeyMan/Views.swift` — MainVaultView header/footer/content, CredentialRow, EmptyStateView, SettingsNavView/SettingsDetailView, CredentialEditorView layout.
- `Sources/KeyMan/AppState.swift` — Minor bindings/helpers if needed for new state.
- `Sources/KeyManCore/Models.swift` — No model changes expected.
- No breaking API or vault-format changes.
