# Proposal

## Why

KeyMan's GUI is SwiftUI/AppKit, which locks the app to macOS; Windows and Linux users get a CLI-only experience while the full credential manager (cards, concealment, model testing, backups, settings) exists only on Mac. Rebuilding the GUI on Tauri 2 (Rust core + Svelte frontend) produces one maintained codebase that runs natively on macOS, Windows, and Linux while preserving the existing encrypted vault format — no data migration for current users.

## What Changes

- Introduce a new Tauri 2 application (Rust backend + Svelte frontend) that becomes the single KeyMan GUI across macOS, Windows, and Linux. **BREAKING** for macOS users: it eventually replaces the Swift app (retirement is a separate decision after parity is reached; both can read the same vault).
- Re-implement the vault engine in Rust: same PBKDF2-HMAC-SHA256 (210,000 iterations) key derivation, AES-256-GCM sealed-box container, and JSON payload schema, so existing `keyman.vault` and `.keymanbackup` files open with their current master passwords.
- Re-implement the credential UI as web components: summary cards with key/model counts, chevron disclosure, full-width grouped details (Connection / API Keys / Models / Notes & Tags), per-key copy by stable ID, model testing with exact provider error messages, favorites, search/filter/sort, and the credential editor.
- Preserve the privacy architecture structurally: public UI state is a secret-free projection; secrets resolve only at action boundaries; provider error text is redacted before display.
- Replace OS integrations with cross-platform equivalents: clipboard with clearing timer, credential store via OS keyring, autostart, autolock, and a global show/hide shortcut per platform conventions.
- Package per-platform deliverables: `.app`/dmg (macOS), installer (Windows), AppImage/deb (Linux), each stamped with a derived build identifier.
- The existing Swift codebase is untouched during this change and remains the daily-driver GUI until parity is verified; the Rust core ports the crypto output-identity guarantees proven by the Linux CLI port.

## Capabilities

### New Capabilities
- `vault-engine`: Rust vault core — encryption, key derivation, schema/decoding, CRUD, multi-key normalization, backups, lock file, and byte-compatible reading of existing Swift-created vaults.
- `credential-ui`: The desktop GUI surface — list/search/sort, cards and disclosure, grouped public details, per-key copy, model testing, editor, TOTP display, and settings.
- `secret-privacy`: Prohibition on raw API-key material in any public UI surface, projection-based state, redacted provider diagnostics, and accessibility-safe labels.
- `platform-integration`: OS services — clipboard with clearing, OS keyring for master-password memory, autostart, autolock, global shortcut, and per-platform behavior differences.
- `cross-platform-build`: Building, signing, and packaging the same app for macOS, Windows, and Linux, with build identification and release verification.

### Modified Capabilities
None. No archived main capability specs exist yet; the in-flight Swift-era change specs remain the reference for parity requirements.

## Impact

- **New code**: a Tauri workspace inside this repo (Rust crate for the vault engine + Svelte frontend). The Swift package (`Sources/`, `Package.swift`) is not modified and remains buildable during the transition.
- **Data compatibility**: existing `~/Library/Application Support/KeyMan/keyman.vault` (and Linux equivalent) must be readable and writable by both apps during the transition; the container format (JSON envelope + PBKDF2/AES-GCM) is frozen as the interchange contract.
- **Dependencies**: adds Rust toolchain, Node/pnpm, Tauri 2, Svelte 5, and audited crates (`aes-gcm`, `pbkdf2`/`sha2`, `keyring`, `arboard`, `tauri-plugin-autostart`, `global-hotkey`). No new network behavior beyond the existing model-test request.
- **Verification tooling**: the proven Swift test suite (46 core tests) becomes the executable spec of vault behavior; the Rust core gets its own test suite asserting identical derived keys and container bytes for fixture inputs.
- **Scope boundaries**: Touch ID/biometric unlock is Apple-only in v1 (platform APIs differ); model testing keeps the OpenAI-compatible chat-completions probe; the CLI remains a supported product sharing the same vault.
