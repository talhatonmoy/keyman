# vault-engine Specification

## Purpose

Owns the encrypted vault engine: key derivation, container format, payload schema, CRUD operations, multi-key normalization, backups, and lock coordination. Guarantees that vaults created by any KeyMan implementation (Swift or Rust) are interchangeable.

## Requirements

### Requirement: Vault container compatibility
The vault file SHALL use the existing container format — a JSON envelope carrying PBKDF2-HMAC-SHA256 parameters (iterations 210,000, salt) and an AES-256-GCM sealed payload — such that a vault created or last written by the Swift app opens without conversion.

#### Scenario: Open a Swift-created vault
- **WHEN** the app opens a `keyman.vault` file produced by the existing macOS app and the user enters its master password
- **THEN** the payload decrypts and all items, settings, and API-key entries are present with no import or migration step

#### Scenario: Round-trip a vault between implementations
- **WHEN** the app writes a vault file after edits and the Swift app then opens the same file with the same password
- **THEN** the Swift app reads the updated items without error

### Requirement: Key derivation output identity
Key derivation SHALL produce byte-identical derived keys to the Swift/CommonCrypto implementation for any password and salt, verified against fixture vectors.

#### Scenario: Fixture-vector key agreement
- **WHEN** the engine derives a 32-byte key from fixture password/salt/iteration inputs also processed by the Swift implementation
- **THEN** both derived keys are identical, and an automated test fails the build on any divergence

### Requirement: Payload schema fidelity
The decrypted payload SHALL decode the existing JSON schema — items with kind/title/account/notes/tags/baseURL/model/models/apiKeys/secret/secretID/timestamps/TOTP/favorite/audit fields, vault settings, and secret-history entries — including legacy decoding rules (comma-separated tags, absent canonical `apiKeys`, missing optional fields).

#### Scenario: Decode a legacy record with no canonical key array
- **WHEN** an API-key item stores only a legacy single `secret` field and lacks `apiKeys`
- **THEN** the item decodes and is presented as one usable key with a stable identity, never exposing raw storage identifiers in UI state

#### Scenario: Decode explicit empty key array
- **WHEN** an item carries `apiKeys: []` explicitly
- **THEN** the item decodes as a zero-key credential and the UI shows a safe recovery state, not a legacy fallback

### Requirement: Secret CRUD by stable identity
Per-key read and write operations SHALL resolve secrets by credential ID + key ID, and invalid combinations SHALL fail rather than return another credential's value.

#### Scenario: Resolve a key by stable ID
- **WHEN** the UI requests the stored value of key `K` within credential `C`
- **THEN** exactly that key's value is returned; a key ID belonging to a different credential is an error

### Requirement: Backup export and import
Backups SHALL use the existing `.keymanbackup` format: the same JSON envelope encrypting a backup payload of the full vault plus per-item secret entries, importable by the Swift app and vice versa.

#### Scenario: Import a Swift backup
- **WHEN** the user imports a `.keymanbackup` produced by the Swift app with its backup master password
- **THEN** the vault is replaced by the backup's contents and resealed under the app's current master password

#### Scenario: Export for the Swift app
- **WHEN** the user exports a backup
- **THEN** the Swift app can import the resulting file with the same password

### Requirement: Lock file and concurrent access
While unlocked, the engine SHALL hold a lock file that prevents a second simultaneous writer, and SHALL release it on lock/quit. A stale lock from a crashed instance SHALL be detected and recovered with user confirmation rather than silently overwritten.

#### Scenario: Prevent two writers
- **WHEN** a second instance attempts to unlock a vault already held by a live process
- **THEN** the second instance refuses with a clear error instead of writing

### Requirement: Master password change and auto-lock
The engine SHALL support re-keying the vault under a new master password, and automatic locking after a configurable idle period clears in-memory secrets.

#### Scenario: Change master password
- **WHEN** the user changes the master password and confirms
- **THEN** the vault file is re-encrypted under the new password and the old password no longer opens it

#### Scenario: Idle auto-lock
- **WHEN** no user interaction occurs for the configured auto-lock period while unlocked
- **THEN** the vault locks, in-memory secret state is cleared, and the UI requires the master password to continue
