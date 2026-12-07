## Why

KeyMan does one thing well: store and copy secrets. But as the user accumulates dozens of credentials, basic organization breaks down. Tags are a raw comma-separated string with no autocomplete or filtering. There's no way to pin frequently-used items to the top, no sorting beyond recency, no duplicate detection, no audit trail of when items were viewed or copied, and no TOTP support for services that require 2FA codes. Import only works from KeyMan's own backup format — switching from another password manager means manually re-entering every credential. If the master password is lost, the vault is irrecoverable with no seed-phrase fallback. These features make the difference between a simple key store and a full credential manager.

## What Changes

- **TOTP / two-factor codes**: add an optional `totpSecret` field to `CredentialItem`. When set, the row displays a live 6-digit TOTP code that updates every 30 seconds. Uses `CryptoKit.HMAC` (already linked). The TOTP secret is stored inline in the encrypted vault alongside the credential secret. Progress bar shows remaining validity window.
- **Favorites / pinning**: add `isFavorite: Bool` to `CredentialItem`. Favorited items float to the top of the list, separated by a subtle divider. Toggled via a star button on the row and in the editor.
- **Tag system overhaul**: change `tags` from a comma-separated `String` to `[String]` in the model. Add tag autocomplete in the editor (sourced from all existing tags across items). Add clickable tag chips below the search bar that filter items. Tags are stored as a JSON array in the vault (backward-compatible via a custom Codable migration from comma-separated string).
- **Import from other managers**: add an "Import from…" section in Settings. Support Bitwarden JSON (`.json`), 1Password 1PUX (`.1pux` zip), Chrome password CSV, and a generic CSV format (`title,account,secret,notes,tags,baseURL,model`). Parse + import into vault items non-destructively (skip duplicates).
- **Duplicate detection**: on save, check if any item already has matching `(kind, title.lowercased(), account.lowercased())`. If found, show a confirmation alert: "A credential with this name and account already exists. Add anyway / Merge / Cancel."
- **Sort options**: add sort picker to the main vault view: "Recently Updated" (current, default), "Name A–Z", "Name Z–A", "Recently Created", "Most Used". Persist preference in `VaultSettings.sortOrder`.
- **Audit log**: add `lastViewedAt`, `lastCopiedAt`, `viewCount: Int`, `copyCount: Int` to `CredentialItem`. Updated on reveal and copy. Display in the edit view as read-only metadata. Non-sensitive — stored inline in the encrypted vault.
- **Password history**: keep the last 5 secrets per item as a rolling `secretHistory: [SecretEntry]` (each with `secret: String`, `changedAt: Date`). Stored inline in the encrypted vault. Show history in the edit view with reveal/copy. Old secrets are encrypted at rest with the same vault key. Provides a safety net for accidental overwrites.
- **Recovery key / seed phrase**: at vault creation, generate a 12-word BIP39 mnemonic from `SecRandomCopyBytes` (128 bits of entropy). Display once with instruction to write it down / print it. The seed phrase is NOT stored anywhere — it derives the same PBKDF2 key via the same salt-iteration path. Add a "Recover from seed phrase" option on the unlock screen. Opt-in: user can skip and rely on master password alone.

## Capabilities

### New Capabilities

- `totp-codes`: Credential items can store a TOTP secret and display a live rolling 6-digit code.
- `favorites-pinning`: Items can be marked as favorites and float to the top of the list.
- `tag-system`: Tags are a structured array with autocomplete, filter chips, and tag-based search.
- `import-from-managers`: Support importing credentials from Bitwarden, 1Password, Chrome, and generic CSV.
- `duplicate-detection`: Saving a credential warns if a likely duplicate already exists.
- `sort-options`: The credential list can be sorted by name, date, or usage.
- `audit-log`: Each item tracks when it was last viewed and copied, and how many times.
- `password-history`: Old secrets are retained as a rolling history, viewable in the editor.
- `recovery-seed-phrase`: An optional BIP39 recovery mnemonic provides an alternative unlock path.

### Modified Capabilities

- `secret-storage-in-vault`: Password history entries are stored inline alongside the current secret; no new storage backend.
- `credential-metadata`: Tags change from comma-separated string to structured array; backward-compatible migration.

## Impact

- **Code**: `Models.swift` (TOTP, favorites, tags array, audit fields, history entries, recovery models), `Views.swift` (TOTP display, star button, tag chips, sort picker, history view, import UI), `AppState.swift` (sort, import, duplicate check, audit updates), `VaultStore.swift` (history save, import parse, tag migration), `KeyManApp.swift` (recovery flow), new `ImportParser.swift` (Bitwarden/1Password/CSV parsing).
- **Data format**: `CredentialItem` gains `totpSecret: String?`, `isFavorite: Bool`, `tags: [String]`, `lastViewedAt: Date?`, `lastCopiedAt: Date?`, `viewCount: Int`, `copyCount: Int`, `secretHistory: [SecretEntry]`. All optional/additive with defaults. `VaultSettings` gains `sortOrder: SortOrder`. `BackupPayload` unchanged (secrets and TOTP secrets travel in the vault payload). Old tags migration: decode comma-separated string → `[String]` on first unlock; re-save in new format.
- **Security posture**: TOTP secrets stored with same encryption as credential secrets. Recovery seed phrase is NOT persisted — shown once, user is responsible for safekeeping. If the user opts in to recovery, entropy is generated and displayed; the derived key path is deterministic (same salt + iterations → same key). Audit fields are non-sensitive metadata. No change to encryption scheme or iteration count.
- **Dependencies**: `CryptoKit.HMAC` (already linked). No third-party packages. BIP39 wordlist is a static `[String]` constant (2048 words, ~16KB embedded in source). CSV parsing uses `String.split`.
- **Tests**: TOTP code generation against RFC 6238 test vectors, tag migration (string → array), duplicate detection logic, import parsing for each format, BIP39 mnemonic encode/decode, password history round-trip.
