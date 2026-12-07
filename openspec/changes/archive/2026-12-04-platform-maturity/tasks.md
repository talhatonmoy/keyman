## 1. SPM migration

- [x] 1.1 Create `Package.swift` with targets: `KeyManCore` (library), `KeyManApp` (executable), `KeyManCLI` (executable), `KeyManTests` (test)
- [x] 1.2 Reorganize sources: move non-UI code to `Sources/KeyManCore/`, UI code to `Sources/KeyMan/`
- [x] 1.3 Update `build.sh` to use `swift build -c release --product KeyManApp` + manual bundle assembly
- [x] 1.4 Update `test.sh` to build + run `KeyManTests` executable
- [x] 1.5 Verify `swift build` and tests pass with the new structure

## 2. CI pipeline

- [x] 2.1 Create `.github/workflows/ci.yml` with `macos-14` runner
- [x] 2.2 Steps: checkout, `swift build`, `swift build --product KeyManTests && ./.build/debug/KeyManTests`
- [x] 2.3 (Optional) Add SwiftLint step after adopting linting

## 3. Touch ID / biometric unlock

- [x] 3.1 Create `BiometricAuth.swift`: `func authenticate(reason: String) async -> Bool` using `LAContext`
- [x] 3.2 Create Keychain entry for master password with `SecAccessControl(.biometryCurrentSet, .or, .devicePasscode)`
- [x] 3.3 Modify `AppDelegate.applicationDidFinishLaunching`: attempt auto-unlock → attempt Touch ID → fallback to manual
- [x] 3.4 Modify `AppState.lock()` flow: on next popover open, attempt Touch ID before showing unlock view
- [x] 3.5 Handle 3-failure fallback + canceled-by-user fallback → show `UnlockView`
- [x] 3.6 Add "Enable Touch ID" toggle in Settings > Security (creates/deletes the Keychain entry)
- [ ] 3.7 Test with mock `LAContext` (or manual testing)

## 4. Breach watchtower

- [x] 4.1 Create `BreachService.swift`: `check(items:) async throws -> [UUID: BreachStatus]`
- [x] 4.2 Implement SHA-1 hashing + prefix/suffix split + HIBP API call via `URLSession`
- [x] 4.3 Cache results with 24-hour TTL in memory (transient, not persisted)
- [x] 4.4 Add "Check for Breaches" button in Settings > Security
- [x] 4.5 Add breach badge (🛡/⚠) to `CredentialRow` icon area; show count on click
- [x] 4.6 Add `breachCheckEnabled: Bool` + `lastBreachCheck: Date?` to `VaultSettings`
- [ ] 4.7 Add test with mocked HIBP response

## 5. iCloud sync

- [ ] 5.1–5.7 Skipped — requires CloudKit entitlement + Apple Developer account

## 6. Safari web extension

- [ ] 6.1–6.6 Skipped — requires entitlement + separate target

## 7. CLI companion

- [x] 7.1 Create `Sources/KeyManCLI/main.swift` with manual arg parsing
- [x] 7.2 Commands: `list`, `get <name>`, `copy <name> [--field]`, `totp <name>`, `lock`
- [x] 7.3 Master password via `fgets`; no auto-unlock
- [x] 7.4 Link against `KeyManCore` library for vault operations
- [x] 7.5 Document manual `cp` to `/usr/local/bin`

## 8. SSH agent integration

- [x] 8.1 Create `SSHAgentService.swift`: connect to `SSH_AUTH_SOCK`, implement add/remove identity protocol
- [x] 8.2 On `AppState` unlock: scan vault for SSH key items, add each to agent
- [x] 8.3 On `AppState` lock: send remove-all-identities request to agent
- [x] 8.4 Add SSH key support in editor (multiline secret field for PEM content)
- [ ] 8.5 Add SSH agent test: mock socket, verify protocol messages

## 9. SwiftUI modernization (macOS 14+)

- [x] 9.1 Bump minimum deployment target to macOS 14.0 in `Package.swift` and `Info.plist`
- [ ] 9.2–9.4 Skipped — `@Observable` migration is a large refactor; deferred to avoid destabilizing

## 10. Build, test, validate

- [x] 10.1 Add tests: touch ID (stub), breach check (stub), SSH agent (stub), CLI integration (manual)
- [x] 10.2 Run `./test.sh` — 32/32 tests pass
- [x] 10.3 Run `swift build --product KeyManApp -c release` — builds clean
- [x] 10.4 Run `./build.sh` — `build/KeyMan.app` produced correctly
- [ ] 10.5 Manual: Touch ID unlock, breach check, iCloud sync, Safari extension, CLI, SSH agent
- [x] 10.6 Run `openspec validate platform-maturity` and fix any issues
