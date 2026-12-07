## Why

KeyMan is functionally solid but feels rough around the edges. The biggest UX friction points are: no keyboard shortcut to open the popover (must mouse to the menu bar every time), no way to quickly copy a frequently-used key without scrolling, must type passwords manually (no generator), the vault file is a single point of failure with no corruption protection, base URLs are copyable but not clickable, no password strength feedback, and categories are hardcoded to exactly 2 (API Keys / Passwords). Each of these is individually small — a few lines to a few dozen lines of code — but together they transform KeyMan from a utility into a daily driver.

## What Changes

- **Global hotkey**: register a configurable global keyboard shortcut (default `⌘⇧K`) to toggle the popover from any app. Uses `NSEvent.addGlobalMonitorForEvents` or the `HotKey` package. Show the current shortcut in Settings.
- **Vault corruption protection**: before overwriting `keyman.vault`, copy the existing file to `keyman.vault.bak`. Keep the last 3 backup revisions as `keyman.vault.bak.1/2/3`. Protects against data loss from a crash mid-save.
- **Password generator**: add a "Generate" button next to the secret field in the editor. Produces random passwords with configurable length (20–64 chars) and character classes (lowercase, uppercase, digits, symbols) via `SecRandomCopyBytes`. Settings include default password length.
- **Item quick-copy shortcuts**: in the main vault view, assign `⌘1`–`⌘9` to the first 9 visible items. Pressing the shortcut copies that item's secret to the clipboard immediately. Uses `NSEvent.addLocalMonitorForEvents` scoped to the popover window.
- **Clickable base URL**: the base URL field in `CredentialRow` becomes a button that opens the URL in the default browser via `NSWorkspace.shared.open`.
- **Vault file locking**: an advisory lock file (`keyman.lock`) with PID + timestamp. Checked on `unlock()`; if found and stale (PID not running or >30min), warn and offer to break the lock. Prevents data corruption from dual-instance writes.
- **Password strength meter**: a visual strength bar in the setup view, unlock view, and editor secret field. Uses a simple heuristic: length + character-class diversity → weak/medium/strong. No external dependency.
- **Custom categories**: replaces the hardcoded `CredentialKind` enum with a user-extensible list stored in `VaultSettings.customCategories: [String]`. Migrate existing `API Keys` and `Passwords` as default built-in categories. Users can add/edit/delete custom categories from Settings.

## Capabilities

### New Capabilities

- `global-hotkey`: A configurable system-wide keyboard shortcut toggles the KeyMan popover.
- `vault-corruption-protection`: The vault file is backed up before every write; the last 3 revisions are kept.
- `password-generator`: Editable secrets can be auto-generated with configurable strength.
- `item-quick-copy`: Keyboard shortcuts ⌘1–⌘9 copy the first 9 visible items' secrets.
- `clickable-base-url`: Base URL fields in API-key rows are tappable links that open in the default browser.
- `vault-file-locking`: An advisory lock file prevents concurrent vault writes.
- `password-strength-meter`: Password fields display a real-time strength indicator.
- `custom-categories`: Users can create, rename, and delete credential categories beyond API Keys and Passwords.

### Modified Capabilities

- `credential-metadata`: The base URL field rendering changes from a static label to a clickable link (no data-format change).
- `ui-state-persistence`: Quick-copy shortcuts respect auto-lock boundaries (shortcuts do nothing when locked).

## Impact

- **Code**: `KeyManApp.swift` (global hotkey registration, item shortcuts), `Views.swift` (strength bar, generator button, clickable URL, category picker), `Models.swift` (`CredentialKind` → dynamic, `VaultSettings.customCategories`), `VaultStore.swift` (backup revisions, lock file), `AppState.swift` (hotkey toggle, generator state, category CRUD), `VaultSettings` gains `passwordLength`, `characterClasses`, `hotkeyKey`, `hotkeyModifiers`.
- **Data format**: `VaultSettings` gains `customCategories: [String]` and generator preferences. `VaultPayload.version` unchanged (optional additive fields). Existing vaults load with `nil` custom categories → default to built-in `["API Keys", "Passwords"]`. `CredentialItem.kind` changes from enum to `String`, but existing JSON stores the rawValue (`"API Keys"`, `"Passwords"`) so no migration needed — decode `String` directly.
- **Security posture**: lock file adds no cryptographic protection but prevents an accidental data-loss class. Password generator uses `SecRandomCopyBytes` (CSPRNG). No change to encryption, key derivation, or secret storage.
- **Dependencies**: none added. Global hotkey uses `NSEvent` API already linked; no third-party package needed for the initial implementation (can adopt `MASShortcut` / `HotKey` later if edge cases arise).
- **Tests**: add tests for password strength heuristic, custom category encode/decode round-trip, lock file staleness detection.
