## Context

KeyMan is currently an adhoc-signed, manually-compiled personal tool. To become a polished platform, it needs biometric unlock, breach monitoring, cross-device sync, browser integration, a CLI, SSH agent support, a proper build system, and CI. This proposal covers the architectural and integration work needed to elevate KeyMan from a personal script to a distributable application. These features are individually complex (100–500 lines each) and several require Apple Developer entitlements.

## Goals / Non-Goals

**Goals:**
- Unlock the vault with Touch ID using the Secure Enclave.
- Optionally check credentials against Have I Been Pwned using the k-anonymity API.
- Sync the encrypted vault between Macs via iCloud / CloudKit.
- Provide a Safari web extension for domain-matched auto-fill.
- Ship a `keyman` CLI tool for terminal-based vault access.
- Store SSH private keys in the vault and serve them to ssh-agent.
- Migrate to SPM with a proper `Package.swift`.
- Set up GitHub Actions CI for build + test.

**Non-Goals:**
- No Face ID (macOS Touch ID only, Face ID is iOS/iPadOS).
- No real-time breach monitoring (on-demand check, not continuous).
- No sync conflict resolution beyond last-write-wins (no CRDT).
- No Firefox/Edge extension (Safari + Chrome only).
- No CLI autocomplete or shell integration (basic commands only).
- No SSH certificate support (private keys only).
- No Xcode project generation beyond what SPM provides (no `.xcodeproj` manually maintained).
- No App Store distribution (adhoc/developer-signed only).
- No Windows/Linux support.

## Decisions

### D1 — Touch ID via `LocalAuthentication` + Keychain with `SecAccessControl`

On app launch (`applicationDidFinishLaunching`), after auto-unlock attempt:
1. Check `LAContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics)`.
2. If available and the vault exists, attempt to read the master password from a dedicated Keychain entry with access control: `SecAccessControlCreateWithFlags(.biometryCurrentSet, .or, .devicePasscode)`.
3. On success, proceed with `unlock(masterPassword:)`.
4. On failure (wrong finger, too many attempts), fall back to manual password unlock.

**Keychain entry:** separate from the auto-unlock entry. Uses `kSecAttrAccessControl` instead of plain `kSecAttrAccessible`. Created with `SecAccessControl` flags: `.biometryCurrentSet` — any fingerprint enrollment change invalidates the entry. Fallback: `.devicePasscode` allows device passcode as an alternative.

**Why `LAContext`, not direct Keychain access:** `LAContext` provides the system Touch ID dialog (standard UI, localized). Direct Keychain access with `SecAccessControl` silently blocks — no user feedback on why the read failed.

**Re-auth on auto-lock:** when auto-lock fires and the user reopens the popover, attempt Touch ID again instead of showing the unlock view. Only fall back to password after 3 failed Touch ID attempts or user cancellation.

### D2 — Breach watchtower via HIBP k-anonymity

**Model:** `BreachService` utility class with a single method: `check(items: [CredentialItem]) async throws -> [UUID: BreachStatus]`.

**For each item with a non-empty password (Passwords kind + API keys with non-empty secret):**
1. SHA-1 hash the password (lowercased UTF-8).
2. Split the hex-encoded hash: first 5 chars → `prefix`, remaining 35 → `suffix`.
3. GET `https://api.pwnedpasswords.com/range/{prefix}`.
4. Response is a text list of `suffix:count`. Parse and look for our suffix.
5. If found → `BreachStatus.breached(count: Int)`. If not → `BreachStatus.safe`.
6. Cache the breached status per item with `Date()` timestamp.

**Network call:** use `URLSession.dataTask`. Off main thread. Shows "Checking…" in Settings during the check. Supports cancellation.

**UI:** Settings → "Check for Breaches" button. After check, badge items in the vault: 🛡 (safe) / ⚠ (breached, N times). Badge appears on the `CredentialRow` icon. Clicking the badge shows the count.

**Why k-anonymity, not sending full passwords:** the HIBP API specifically supports this model. Only the hash prefix (5 hex chars of SHA-1) leaves the device. Even if intercepted, the prefix maps to ~500 possible passwords — impossible to reverse without the suffix.

**Why `async`, not callback-based:** this is the one feature where `async/await` is justified for readability. The network call + parse + cache update is naturally expressed as an async function. Wrap in `Task { @MainActor in }` for UI updates. This single adoption of `async/await` does not force a full codebase migration.

### D3 — iCloud sync via CloudKit

**Architecture:**
- `SyncService` class (owned by `AppState`). Uses `CKContainer.default().privateCloudDatabase`.
- On vault save (after write to disk), push the encrypted vault blob to a `CKRecord` with record type `"Vault"` and record name `"current"`.
- On app launch (after unlock), fetch the latest `"Vault"` record. If its `updatedAt` is newer than local `VaultPayload.updatedAt`, download + decrypt + replace local vault.
- Conflict: last-write-wins by `updatedAt` timestamps. Both local and remote vaults have monotonic timestamps; the newer one wins.

**Settings sync:** `NSUbiquitousKeyValueStore` for `VaultSettings` (auto-lock, clipboard, categories, sort order). Settings are small key-value pairs; KVS is sufficient and simpler than CKRecord for settings.

**Why CloudKit, not iCloud Drive file sync:** CloudKit gives database-style conflict resolution and push notifications (`CKSubscription` for remote changes). iCloud Drive file sync is opaque and can produce conflict copies. CloudKit is the correct API for app data sync.

**Entitlement:** `com.apple.developer.icloud-services` with `CloudKit` service. Requires Apple Developer account (free tier includes CloudKit for development). No server-side code — CloudKit is a managed service.

**Offline-first:** the local vault is always the source of truth during normal operation. Sync is fire-and-forget: push on save, pull on launch. No real-time sync (push notifications optional, deferred to later iteration).

### D4 — Safari web extension

**Architecture:**
- Bundled Safari web extension target in the KeyMan app.
- Extension uses `SFSafariApplication` to communicate with the native app via `SFSafariApplication.dispatchMessage`.
- The app sends credentials to the extension on request; the extension auto-fills matching fields.
- Domain matching: extension's `manifest.json` declares `content_scripts` that run on all pages. Script detects login forms, queries the app for matching credentials (by `baseURL` domain match), and fills username + password fields.

**Native messaging:** Safari extensions use `SFSafariApplication.dispatchMessage(withName:userInfo:)` → app receives via `SFSafariApplication` delegate. The app responds with matching credentials.

**Why Safari-first, not Chrome-first:** Safari extension is bundled in the macOS app (no separate distribution). Chrome extension requires Chrome Web Store publishing. Safari is the native platform.

**Chrome extension:** deferred to a follow-up change. Would use a local WebSocket server in the KeyMan app + a Chrome extension that connects to `ws://localhost:<port>` and requests credentials.

### D5 — CLI companion

**Architecture:** `Sources/KeyManCLI/main.swift` — a standalone executable target in SPM. Links against the shared `KeyManCore` library (the vault logic).

**Commands:**
- `keyman list [--kind <kind>] [--search <query>]`: list all items (title, account, kind).
- `keyman get <name>`: show item details (account, baseURL, model, notes, tags).
- `keyman copy <name> [--field secret|baseURL|model|totp]`: copy a field to clipboard. Default: secret. Uses `NSPasteboard` (must run in a GUI session — not pure CLI).
- `keyman totp <name>`: print current TOTP code.
- `keyman lock`: lock the vault (clears the in-memory session in the GUI app as well, via inter-process communication if needed, or just for the CLI process).

**Master password:** CLI prompts via `readpassphrase` (secure, no echo). Does NOT use auto-unlock — user must type the password each time (CLI sessions are ephemeral).

**Install:** `swift build -c release && cp .build/release/keyman /usr/local/bin/`.

**Why a separate target, not a subcommand of the GUI app:** the GUI app is an `.app` bundle, not a CLI. SPM makes it trivial to add an executable target that shares the library code.

### D6 — SSH agent integration

**Architecture:**
- New built-in kind: `CredentialKind.sshKey` (or if custom categories from Tier 1 exist, the user creates an "SSH Keys" category).
- Store the SSH private key as the `secret` field (PEM format, multiline).
- `SSHAgentService` class: on unlock, scans vault for SSH key items. For each, registers with `ssh-agent` via the `SSH_AUTH_SOCK` Unix socket protocol (`SSH_AGENTC_ADD_IDENTITY` message).
- On lock, sends `SSH_AGENTC_REMOVE_ALL_IDENTITIES`.
- The SSH key is decrypted from the vault into memory only when being sent to the agent. It's never written to `~/.ssh/`.

**Protocol:** the SSH agent protocol is a simple binary protocol over a Unix domain socket. It's well-documented (RFC 4251 + SSH agent protocol draft). `SSHAgentService` implements the client side (sending requests to the agent). No third-party library needed.

**Why store SSH keys in the vault:** `~/.ssh/id_ed25519` is plaintext (or encrypted with a passphrase, which the user must type every time). KeyMan's unlock-once model protects SSH keys with the same master password. Auto-lock removes keys from the agent.

**Entitlement:** accessing `SSH_AUTH_SOCK` requires no special entitlement (it's a file on the filesystem). The KeyMan app already has filesystem access.

### D7 — SPM migration

**`Package.swift` structure:**
```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KeyMan",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "KeyManApp", dependencies: ["KeyManCore"], path: "Sources/KeyMan"),
        .target(name: "KeyManCore", path: "Sources/KeyManCore"),
        .executableTarget(name: "KeyManCLI", dependencies: ["KeyManCore"], path: "Sources/KeyManCLI"),
        .testTarget(name: "KeyManTests", dependencies: ["KeyManCore"], path: "Tests")
    ]
)
```

**Source reorganization:**
- `Sources/KeyMan/` → becomes the `KeyManApp` target: app entry point + views + AppState.
- `Sources/KeyManCore/` → new target: `Models.swift`, `VaultStore.swift`, `CryptoBox.swift`, `KeychainService.swift`, `ClipboardManager.swift`, `TOTPGenerator.swift`, `BreachService.swift`, `SyncService.swift`, etc. — everything that doesn't depend on SwiftUI.
- `Sources/KeyManCLI/` → CLI target.
- `Tests/` → test target depending on `KeyManCore`.

**Build script:** `build.sh` becomes a convenience wrapper:
```bash
#!/bin/bash
set -euo pipefail
swift build -c release --product KeyManApp
mkdir -p build/KeyMan.app/Contents/MacOS build/KeyMan.app/Contents/Resources
cp .build/release/KeyManApp build/KeyMan.app/Contents/MacOS/KeyMan
cp Resources/Info.plist build/KeyMan.app/Contents/Info.plist
echo "build/KeyMan.app"
```

**Why SPM, not Xcode project:** SPM is the standard for Swift projects. It's CI-friendly, headless-buildable, and doesn't require Xcode. An Xcode project can be generated from SPM when needed (`swift package generate-xcodeproj`). SPM is the source of truth.

### D8 — CI pipeline

**`.github/workflows/ci.yml`:**
```yaml
name: CI
on: [push, pull_request]
jobs:
  build-and-test:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: Build
        run: swift build -c release
      - name: Test
        run: swift test
      # - name: Lint (future)
      #   run: swiftlint
```

**Why `macos-14`:** Apple Silicon runner. The app targets `arm64-apple-macosx14.0`. `macos-14` is the smallest GitHub-hosted macOS runner that supports this.

**Future additions:** SwiftLint step, archive build artifact (`KeyMan.app` zip), notarization (if code-signed with Developer ID).

## Risks / Trade-offs

- **[Touch ID: Secure Enclave Keychain entry invalidated on fingerprint change]** → By design: if someone adds a finger, the vault re-locks. The user must enter the master password to re-create the Keychain entry. This is a security feature, not a bug.
- **[Breach check: network dependency]** → Opt-in. The vault works fully offline. Breach check is an explicit user action, not a background service. Network failure shows a clear error, not silent failure.
- **[iCloud sync: CloudKit requires Apple Developer account]** → Free tier includes CloudKit for development. Distribution (outside adhoc) requires a paid account. Since this is a personal app, the free tier suffices for personal use.
- **[iCloud sync: last-write-wins can lose data]** → If two devices write simultaneously, the last write overwrites the other. Since KeyMan is single-user and unlikely to have concurrent writes on two devices, this is acceptable. CRDT-based merge is overengineered.
- **[Safari extension: requires Safari + "Allow Unsigned Extensions" in Develop menu]** → For adhoc-signed builds, the extension must be manually enabled. This is documented. A Developer ID-signed build would allow seamless installation.
- **[SPM migration: source file reorganization]** → Breaking change for any scripts that reference individual `.swift` file paths. `build.sh` and `test.sh` are updated. No other external scripts depend on the file layout.
- **[macOS 14.0 minimum deployment]** → Drops support for macOS 13.x. Justified by `@Observable` macro and modern SwiftUI APIs. The user is already on macOS 26.4 (Sequoia), so no impact. Any future Intel Mac users would need macOS 14+.
- **[CLI: `NSPasteboard` requires a GUI session]** → `keyman copy` in an SSH session won't work. Document this limitation. Alternative: print to stdout and let the user pipe to `pbcopy`.

## Migration Plan

1. **SPM migration first** — reorganize sources, create `Package.swift`, verify `swift build` + `swift test` pass. Keep old `build.sh` working as a wrapper.
2. **Touch ID** — add `BiometricAuth.swift`, modify `KeyManApp.swift` launch flow. No data format change.
3. **Breach** — add `BreachService.swift`, Settings UI. No data format change (breach status is transient).
4. **iCloud Sync** — add `SyncService.swift`, CloudKit entitlements, `Info.plist` updates. Add `icloudSyncEnabled` to `VaultSettings`.
5. **Safari Extension** — add extension target in SPM, entitlements, manifest. No vault data format change.
6. **CLI** — add CLI target in SPM. No data format change.
7. **SSH Agent** — add `SSHAgentService.swift`. SSH keys stored as regular credential items with a new kind.
8. **CI** — add `.github/workflows/ci.yml`. No code change.
9. Each feature can be implemented independently and shipped incrementally.

## Open Questions

- Should Touch ID re-auth on every auto-lock, or just on app launch? Decision: every auto-lock (when the popover reopens). This mirrors Apple's own behavior (Notes, Passwords app).
- Should the breach check run on all items or only password-kind? Decision: all items with non-empty secrets. API keys can also appear in breaches (e.g., leaked tokens).
- Should iCloud sync be opt-in or automatic for existing users? Decision: opt-in. Migration should not silently upload data to iCloud. Settings toggle defaults to off.
- Should the CLI ship inside the .app bundle or as a separate binary? Decision: separate binary installed to `/usr/local/bin`. The .app bundle structure is for GUI apps; bundling a CLI inside it is unconventional.
- SSH agent: should we support hardware keys (FIDO2) stored in the vault? Decision: no. Hardware keys are physical devices; the vault can store the SSH key file but not emulate a FIDO2 token.
