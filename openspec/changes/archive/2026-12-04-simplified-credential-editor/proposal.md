## Why

The credential editor (`CredentialEditorView`) has accreted a dozen field sections — Category dropdown, Reference/account, API Details, Secret + generator + strength bar, TOTP, Tags, Favorite, Notes, plus edit-only Activity and Password History. For the two things users actually save (an API key or a password) this is overwhelming, and the form has no obvious close affordance (only a "Cancel" text button buried bottom-left; no ✕). Users want a focused form: pick a type, fill five fields, save.

## What Changes

- **Type picker**: Replace the free-text Category field + dropdown with a two-option segmented control — **API Keys** / **Passwords** — bound to `CredentialDraft.kind`.
- **Minimal, type-aware field set**:
  - API Key → Name, Base URL, Model Name, API Key (secret), Note
  - Password → Name, Base URL, Username/Email, Password (secret), Note
- **Close (✕) button**: Add an explicit ✕ in the editor header that dismisses the sheet.
- **Removed from the editor** (the "unnecessary things"): Category dropdown, the universal Reference/account field (now Username/Email, Password-type only), the "API Details" grouping box, TOTP section, Tags field, Favorite toggle, password generator (sparkles) button, password strength bar, Activity section, and Password History section.
- **No data loss on edit**: `beginEditor` already loads every stored value into the draft; `save()` keeps reading `tags`, `totpSecret`, `totpAlgorithm`, and `isFavorite` from the draft, so removing their UI fields does **not** wipe stored data. For API items the now-removed Reference value is intentionally cleared.
- **No model / vault changes**: `CredentialItem` already carries `title`, `baseURL`, `account`, `secret`, `model`, `notes`, `kind`. `Base URL` is now stored for both types (previously API-only).

Out of scope (deferred): full light/dark/auto theming — tracked separately under the existing `beautiful-theming-and-ux` change.

## Capabilities

### New Capabilities
- `credential-editor`: The focused add/edit form — type picker (API Key / Password), type-aware minimal fields, explicit ✕ close, and data-preserving save.

### Modified Capabilities
- None. (The prior `editor-scroll-layout` capability from `interaction-clarity-polish` remains valid — the form stays scrollable; this change only reduces its fields.)

## Impact

- `Sources/KeyMan/Views.swift` — Rewrite `CredentialEditorView` body (header + ✕, type picker, minimal fields, footer) and adjust `save()` field mapping (account/baseURL per type). Reuses existing `StyledTextField`, `StyledSecureField`, `SectionLabel`, `IconButton`, `PrimaryButtonStyle`.
- `Sources/KeyManCore/Models.swift` — No changes.
- `Sources/KeyMan/AppState.swift` — No changes (`beginEditor`/`save(item:secret:)` already fit).
- No vault-format, migration, or dependency changes. Existing items with TOTP/tags/favorites keep their data; it just isn't editable from this form.
