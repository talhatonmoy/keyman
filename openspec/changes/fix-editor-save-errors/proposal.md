# Proposal

## Why

Creating or editing credentials frequently fails with disabled Save controls, generic errors, or data loss after apparently successful actions. The editor currently treats optional secrets as mandatory in some cases, dismisses before asynchronous persistence reports failures, and persistence paths can overwrite protected data with empty values.

## What Changes

- Allow new API-key, password, and note items to save when only the name is provided.
- Replace silent Save-button blocking with field-level validation and clear, actionable errors.
- Keep the editor open until persistence succeeds; show failures in the editor context.
- Preserve existing secrets, API-key rows, TOTP data, tags, favorite state, and other fields during metadata-only edits and duplicate merges.
- Make favorite toggles independent of secret re-submission.
- Normalize optional whitespace-only fields and discard blank new API-key rows.
- Preserve credential kind during edits and honor the selected kind for new items.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `credential-editor`: Change save validation, error presentation, optional-field handling, kind stability, and data-preserving edit behavior.
- `vault-item-workflows`: Ensure standalone note creation and editing succeeds without secret material.

## Impact

- SwiftUI editor in `Sources/KeyMan/Views.swift`.
- Application save, merge, favorite, and error handling in `Sources/KeyMan/AppState.swift`.
- Vault persistence and secret-preservation behavior in `Sources/KeyManCore/VaultStore.swift`.
- Credential draft/model normalization in `Sources/KeyManCore/Models.swift`.
- Existing core tests and new editor/persistence regression coverage.
