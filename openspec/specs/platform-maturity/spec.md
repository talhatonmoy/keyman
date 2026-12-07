# platform-maturity Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Touch ID can unlock the vault via Secure Enclave

The system SHALL use the `LocalAuthentication` framework to authenticate the user via Touch ID (or device passcode as fallback) and unlock the vault without typing the master password. The master password SHALL be stored in a dedicated Keychain entry protected by `SecAccessControl` with the `.biometryCurrentSet` flag. Touch ID SHALL be attempted on app launch and on every auto-lock re-auth. After 3 failed Touch ID attempts, the system SHALL fall back to manual password entry.

#### Scenario: Touch ID unlocks vault on launch

- **WHEN** the app launches, a vault exists, Touch ID is available, and the Keychain entry exists
- **THEN** the system SHALL prompt for Touch ID
- **AND** on successful authentication, the vault SHALL unlock without showing the unlock screen

#### Scenario: Touch ID falls back to password after failures

- **WHEN** Touch ID authentication fails 3 times (or user cancels)
- **THEN** the unlock screen SHALL appear for manual password entry

#### Scenario: Fingerprint change invalidates Touch ID entry

- **WHEN** the user adds or removes a fingerprint in System Settings
- **THEN** the Keychain entry SHALL become unreadable and Touch ID unlock SHALL be disabled until re-enabled with the master password

---

### Requirement: Breach watchtower checks credentials against HIBP

The system SHALL provide an opt-in breach monitoring feature that checks credential passwords against the Have I Been Pwned API using the k-anonymity model. Only the first 5 characters of the SHA-1 hash of each password SHALL be transmitted. Results SHALL be cached for 24 hours. Items found in breaches SHALL display a warning badge with the breach count.

#### Scenario: Breach check flags compromised passwords

- **WHEN** the user initiates a breach check and a password's hash prefix matches entries in the HIBP response
- **THEN** items with matching passwords SHALL display a breach warning badge

#### Scenario: Breach check does not send full password

- **WHEN** a breach check is performed
- **THEN** only the first 5 characters of the SHA-1 hex digest SHALL be sent to the HIBP API
- **AND** the full password or full hash SHALL NOT leave the device

#### Scenario: Breach results are cached

- **WHEN** a breach check completes
- **THEN** results SHALL be cached with the current timestamp
- **AND** a subsequent check within 24 hours SHALL use the cache

#### Scenario: Breach check respects opt-in

- **WHEN** the user has not enabled breach checking in Settings
- **THEN** no network requests SHALL be made and no breach badges SHALL appear

---

### Requirement: Encrypted vault syncs across devices via iCloud

The system SHALL support optional cross-device sync of the encrypted vault blob via CloudKit. The vault SHALL be pushed to CloudKit after every local save. On launch (after unlock), the system SHALL pull the latest vault from CloudKit and use it if it is newer than the local copy. Settings SHALL sync via `NSUbiquitousKeyValueStore`. Sync SHALL be opt-in and SHALL NOT transmit unencrypted data.

#### Scenario: Local save pushes to CloudKit

- **WHEN** iCloud sync is enabled and the vault is saved locally
- **THEN** the encrypted vault blob SHALL be uploaded to the CloudKit private database

#### Scenario: Newer remote vault replaces local on launch

- **WHEN** the app launches, iCloud sync is enabled, and the remote vault's `updatedAt` is newer than the local vault's
- **THEN** the remote vault SHALL be downloaded, decrypted, and used as the current vault

#### Scenario: Sync does not send plaintext

- **WHEN** the vault is pushed to CloudKit
- **THEN** the data SHALL be the same encrypted blob stored on disk; no decrypted content SHALL leave the device

#### Scenario: Sync is opt-in

- **WHEN** the user has not enabled iCloud sync
- **THEN** no CloudKit operations SHALL be performed

---

### Requirement: Safari web extension auto-fills credentials

The system SHALL include a Safari web extension that communicates with the KeyMan app via native messaging. The extension SHALL detect login forms on webpages and request matching credentials from the app based on the page's domain. The app SHALL respond with the first matching credential's account and secret. The extension SHALL auto-fill detected fields.

#### Scenario: Extension fills credentials on matching domain

- **WHEN** the user visits a page whose domain matches a credential's base URL
- **THEN** the extension SHALL request credentials for that domain from the app
- **AND** on receiving a match, the login form SHALL be auto-filled

#### Scenario: Extension does nothing on non-matching domain

- **WHEN** the user visits a page with no matching credential
- **THEN** the extension SHALL NOT modify the page

#### Scenario: Extension requires vault to be unlocked

- **WHEN** the vault is locked and the extension requests credentials
- **THEN** the app SHALL respond with no credentials

---

### Requirement: CLI tool reads and copies from the vault

The system SHALL ship a `keyman` command-line tool that lists, retrieves, and copies vault items. The CLI SHALL prompt for the master password on each invocation. The `copy` command SHALL place the secret on the system pasteboard. The CLI SHALL be a standalone executable installed to `/usr/local/bin`.

#### Scenario: `keyman list` shows all items

- **WHEN** the user runs `keyman list` and enters the correct master password
- **THEN** all vault items SHALL be listed with their title, account, and kind

#### Scenario: `keyman copy <name>` copies the secret

- **WHEN** the user runs `keyman copy "OpenAI"` and the item exists
- **THEN** the item's secret SHALL be copied to the system pasteboard

#### Scenario: CLI fails with wrong password

- **WHEN** the user enters an incorrect master password
- **THEN** the CLI SHALL print an error and exit with a non-zero code

---

### Requirement: SSH private keys stored in vault register with ssh-agent

The system SHALL support storing SSH private keys as credential items. On vault unlock, all SSH key items SHALL have their private keys registered with the system's `ssh-agent` via the `SSH_AUTH_SOCK` protocol. On vault lock, all keys SHALL be removed from the agent. The private key SHALL never be written to `~/.ssh/`.

#### Scenario: SSH key is available after unlock

- **WHEN** the vault is unlocked and contains an SSH key item
- **THEN** the private key SHALL be added to the running `ssh-agent`
- **AND** `ssh-add -l` SHALL list the key

#### Scenario: SSH key is removed on lock

- **WHEN** the vault locks
- **THEN** all keys registered by KeyMan SHALL be removed from `ssh-agent`

#### Scenario: SSH key is never written to disk in plaintext

- **WHEN** an SSH key is stored in the vault
- **THEN** the private key SHALL exist only in the encrypted vault and in ssh-agent's memory; it SHALL NOT appear in `~/.ssh/`

---

### Requirement: Project builds with Swift Package Manager

The system SHALL use a `Package.swift` manifest as the build system, supporting `swift build`, `swift test`, and `swift run`. The source code SHALL be organized into library (`KeyManCore`), app (`KeyManApp`), and CLI (`KeyManCLI`) targets. The existing `build.sh` SHALL become a convenience wrapper around `swift build`.

#### Scenario: `swift build` compiles the app

- **WHEN** `swift build -c release` is run
- **THEN** the KeyMan app binary SHALL be produced at `.build/release/KeyManApp`

#### Scenario: `swift test` runs all tests

- **WHEN** `swift test` is run
- **THEN** all core tests (model, crypto, import, TOTP, etc.) SHALL execute

#### Scenario: `build.sh` still produces an app bundle

- **WHEN** `./build.sh` is run
- **THEN** `build/KeyMan.app` SHALL be produced with the correct structure

---

### Requirement: CI pipeline runs on push and PR

The system SHALL include a GitHub Actions workflow that runs `swift build` and `swift test` on every push and pull request. The workflow SHALL use the `macos-14` runner. Build or test failures SHALL be reported as CI failures.

#### Scenario: Push triggers CI build

- **WHEN** code is pushed to the repository
- **THEN** GitHub Actions SHALL run `swift build -c release` and `swift test`
- **AND** the commit status SHALL reflect the CI result

#### Scenario: PR shows CI status

- **WHEN** a pull request is opened
- **THEN** the CI status SHALL be visible on the PR
