# cross-platform-build Specification

## Purpose

Owns building, signing, and packaging the same Tauri application into native deliverables for macOS, Windows, and Linux — with build identification, release verification, and reproducible local builds.

## Requirements

### Requirement: Per-platform native packages
A release build SHALL produce, from the same source tree: a signed-capable `.app` bundle (and dmg) for macOS, an installer package (MSI/NSIS) for Windows, and an AppImage plus deb for Linux x64 and arm64.

#### Scenario: Build all deliverables
- **WHEN** a maintainer runs the release build on a machine with each platform's toolchain
- **THEN** every native package is produced and launches the same app version

#### Scenario: Cross-arch Linux
- **WHEN** Linux builds target aarch64
- **THEN** the produced package runs on that architecture without emulation

### Requirement: Build identification
Every deliverable SHALL embed a derived build identifier (source-content hash + configuration + timestamp) discoverable from the app (about/diagnostic surface) and from bundle metadata, matching between project record and packaged artifact.

#### Scenario: Identify a running build
- **WHEN** a user or maintainer inspects the delivered app
- **THEN** its build identifier matches the recorded identifier for that release, distinguishing stale copies from fresh ones

### Requirement: Vault compatibility gate in CI
Automated checks SHALL include the fixture-vector suite proving derived-key and container-format compatibility with the Swift implementation, and a packaging build SHALL fail if the vectors diverge.

#### Scenario: Crypto regression
- **WHEN** a change alters key derivation or container serialization in a way the Swift app cannot read
- **THEN** the fixture-vector test fails and the build is rejected

### Requirement: Parity verification before release
A release SHALL NOT be cut until the credential-manager UI passes the interactive parity checklist (list/search/sort, disclosure, per-key copy, model testing incl. redacted diagnostics, editor round-trip, backups both directions, settings, unlock/recovery) on each target platform.

#### Scenario: Pre-release gate
- **WHEN** packaging runs for a release
- **THEN** the parity checklist for that platform is recorded as complete, or the release is blocked

### Requirement: Existing Swift app coexistence during transition
While the Swift app remains in use, builds of the new app SHALL NOT alter the shared vault format in ways the Swift app cannot read, and both apps SHALL be installable side by side without bundle-identifier collisions on macOS.

#### Scenario: Side-by-side install
- **WHEN** both apps are installed on the same Mac during the transition
- **THEN** they coexist as distinct apps and both open the same vault file safely, one writer at a time

### Requirement: Update channel
The app SHALL check and notify about newer releases from a configured source without auto-installing, keeping user control over upgrades.

#### Scenario: Update notice
- **WHEN** a newer release is available
- **THEN** the app surfaces a dismissible notice with a link; nothing installs without user action
