## Why

KeyMan is a personal tool built with adhoc signing, raw `swiftc` compilation, and zero external dependencies. That's part of its charm — but it also limits its reach. There's no Touch ID unlock, no breach monitoring, no cross-device sync, no browser integration, no CLI, and no CI pipeline. The manual build script is arm64-only and the test harness only covers model+crypto. These are not bugs — they're growth gates. This change levels KeyMan up from a personal hack to a polished, trustworthy platform that could be shared and depended on.

## What Changes

- **Touch ID / biometric unlock**: integrate `LocalAuthentication` framework. On launch, if the vault exists and auto-unlock (Keychain) fails or is disabled, attempt Touch ID. The master password is stored in the Secure Enclave via `SecAccessControl` with `.biometryCurrentSet` flag — any fingerprint change invalidates it. Fallback to manual password unlock. Touch ID prompt on every auto-lock re-auth.
- **Breach watchtower**: opt-in feature. Uses the k-anonymity model from Have I Been Pwned: hash each password with SHA-1, send the first 5 hex characters to the HIBP API, receive a list of matching hash suffixes, compare locally. Flag matching items with a warning badge. No plaintext password leaves the device. Requires network access (user opt-in). Results cached for 24 hours.
- **Cross-device sync via iCloud**: optional sync using CloudKit with `CKRecord` encrypted values. The vault file itself is encrypted; sync only transports the opaque encrypted blob between devices. Uses `NSUbiquitousKeyValueStore` for settings sync (auto-lock, clipboard, categories) and `CKContainer` with a private database for the vault blob. Conflict resolution: last-write-wins by `updatedAt`. Requires iCloud entitlement; still works offline (local-first).
- **Browser extension**: a Safari web extension (bundled in the app) that communicates via `SFSafariApplication` native messaging. Auto-fills credentials on matching domains using the base URL field. Requires `SFSafariApplication` entitlement. Chrome extension communicated via a local WebSocket or native messaging host script.
- **CLI companion**: a `keyman` CLI tool built as a separate SPM target. Reads the vault file, prompts for master password, supports `keyman list`, `keyman get <name>`, `keyman copy <name>`, `keyman totp <name>`. Uses the same `CryptoBox` + `VaultStore` code as a shared library. Installed via `cp keyman /usr/local/bin/` or a `make install` target.
- **SSH agent integration**: optional. Store SSH private keys as a new built-in credential kind (`SSH Key`). Register with `ssh-agent` via the `SSH_AUTH_SOCK` protocol to offer keys on demand. Protected by the same vault encryption. Requires linking `SshAgent` protocol implementation.
- **SwiftUI modernization**: migrate from `@ObservableObject` / `@Published` to the `@Observable` macro (requires macOS 14+). Eliminate `AnyView` type-erasure where present. Simpler property wrapper syntax, better performance. Bump minimum deployment target to macOS 14.0.
- **SPM / Xcode project**: replace manual `swiftc` build with a `Package.swift`. Enables `swift build`, `swift test`, Xcode project generation, and dependency management. Keep the standalone `build.sh` as a convenience wrapper around `swift build -c release`. Add `app` and `cli` targets.
- **CI pipeline**: GitHub Actions workflow that runs `swift test`, `swift build`, and linting on every push and PR. Uses `macos-14` runner (Apple Silicon). Caches SPM dependencies.

## Capabilities

### New Capabilities

- `touch-id-unlock`: Vault can be unlocked using Touch ID via the Secure Enclave, with fallback to master password.
- `breach-watchtower`: Opt-in breach monitoring via HIBP k-anonymity API with local-only password hashing.
- `icloud-sync`: Opaque encrypted vault synced across devices via CloudKit; settings via iCloud KVS.
- `browser-extension`: Safari/Chrome extension for domain-matched credential auto-fill.
- `cli-companion`: A `keyman` CLI tool for terminal-based vault access.
- `ssh-agent-integration`: SSH private keys stored in vault and served to ssh-agent.
- `spm-build-system`: Swift Package Manager project replacing manual swiftc compilation.
- `ci-pipeline`: GitHub Actions CI running build + test on push.

### Modified Capabilities

- `secret-storage-in-vault`: SSH private keys treated as secrets with the same encryption model.
- `ui-state-persistence`: `@Observable` macro replaces `@Published`; behavior unchanged.
- `popover-focus-and-sizing`: Minimum deployment target bump to macOS 14.0; no code change needed.

## Impact

- **Code**: New files: `Sources/KeyMan/BiometricAuth.swift`, `Sources/KeyMan/BreachChecker.swift`, `Sources/KeyMan/SyncService.swift`, `Sources/KeyMan/SSHAgent.swift`, `Sources/KeyMan/TOTPGenerator.swift` (shared with power-user-features), `Sources/KeyManCLI/main.swift`, `Sources/KeyManSafariExtension/`, `Package.swift`, `.github/workflows/ci.yml`. Modified: `KeyManApp.swift` (Touch ID flow), `AppState.swift` (sync, breach state), `VaultStore.swift` (CloudKit save), `Views.swift` (breach badges, sync status), `Info.plist` (entitlements), `build.sh` (SPM wrapper).
- **Data format**: `VaultSettings` gains `icloudSyncEnabled: Bool`, `breachCheckEnabled: Bool`, `lastBreachCheck: Date?`. `CredentialItem` gains `breachStatus: BreachStatus?` (transient, not persisted — computed from breach check cache). `CredentialKind` gains `.sshKey` (if custom categories from Tier 1 are not yet applied). No `VaultPayload.version` bump.
- **Security posture**: Touch ID uses Secure Enclave with `.biometryCurrentSet` — any fingerprint change invalidates. HIBP uses k-anonymity (only password hash prefix leaves device). iCloud sync transports already-encrypted blobs; CloudKit does not see plaintext. SSH keys stored encrypted in vault, decrypted only when served to agent. Browser extension communicates over local-only channels (native messaging / localhost WebSocket).
- **Dependencies**: `LocalAuthentication` (system), `CloudKit` (system), `SafariServices` (system), `CryptoKit` (already linked). No third-party packages required for base implementation. SPM enables future dependencies cleanly.
- **Tests**: Touch ID auth flow (mock LAContext), breach check hash + API mock, CloudKit record encode/decode, SSH agent protocol, TOTP RFC 6238 vectors, CLI integration test, CI workflow validation.
- **Entitlements**: `com.apple.developer.icloud-services` (CloudKit), `com.apple.security.files.user-selected.read-write` (backup folder access), `com.apple.developer.authentication-services.autofill-credential-provider` (browser auto-fill), `com.apple.developer.networking.networkaccess` (HIBP API, CloudKit).
- **Build**: requires Apple Developer account for entitlements (free tier suffices for CloudKit dev). CI requires a paid GitHub plan for macOS runners (or self-hosted). Minimum macOS 14.0 for `@Observable` macro.
