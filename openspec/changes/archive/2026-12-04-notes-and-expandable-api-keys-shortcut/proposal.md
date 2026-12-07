## Why

KeyMan currently stores notes only as metadata on credentials, so users cannot keep standalone secure notes. API key details are always mixed into the list row, and toggling KeyMan depends on clicking its menu bar icon when the shortcut is unavailable or unknown.

## What Changes

- Add standalone Notes items with a title and note body, without requiring a secret.
- Keep API model names repeatable and show URL, models, notes, and key details in an expandable API key card; only one card may be expanded at a time.
- Keep the configurable show/hide shortcut in General settings and use macOS global hotkey registration so it works while another app is active.

## Capabilities

### New Capabilities
- `vault-item-workflows`: Standalone notes, expanded API key details, and reliable global window toggling.

### Modified Capabilities

## Impact

Affected areas include `CredentialKind` and vault item persistence, the main credential list and editor in `Sources/KeyMan/Views.swift`, global shortcut handling in `Sources/KeyMan/KeyManApp.swift`, and import/export compatibility for the new item kind.
