# platform-integration Specification

## Purpose

Owns operating-system services the app depends on — clipboard with clearing, credential store (master-password memory), autostart, global show/hide shortcut, biometric availability, and per-platform behavior differences across macOS, Windows, and Linux.

## Requirements

### Requirement: Clipboard integration per platform
Copy operations SHALL use the OS clipboard on each platform (macOS pasteboard, Windows clipboard, Linux wl-copy/xclip/xsel where present) including the secret-clearing behavior defined by the privacy capability.

#### Scenario: Copy on each platform
- **WHEN** a user copies a field on any supported OS with its native clipboard tooling available
- **THEN** the value pastes in other applications identically

#### Scenario: Linux without clipboard tooling
- **WHEN** no clipboard utility exists on Linux
- **THEN** copy degrades to a visible fallback (not silent failure) and the limitation is surfaced

### Requirement: OS credential store for remembered master password
Where enabled, the app SHALL store the master password in the platform credential store (macOS Keychain, Windows Credential Manager, Linux libsecret/keyring) and retrieve it for automatic unlock; denial or absence of the store degrades to password-only unlock.

#### Scenario: Remembered unlock
- **WHEN** the user enables automatic unlock and reopens the app
- **THEN** the vault unlocks without typing the password, using the OS credential store

#### Scenario: Credential store unavailable
- **WHEN** the platform store is unavailable or permission is denied
- **THEN** the app opens to the password unlock screen with a clear reason, never an error loop

### Requirement: Autostart per platform
The app SHALL offer launch-at-login on each platform (macOS login items, Windows registry/Run entry, Linux desktop-file autostart) and reflect actual state after enable/disable.

#### Scenario: Enable autostart
- **WHEN** the user enables launch-at-login and reboots/logs in
- **THEN** the app starts automatically on that platform

### Requirement: Global show/hide shortcut
A configurable global shortcut SHALL toggle the app window from any focused application, with per-platform modifier conventions (macOS ⌘, Windows/Linux Ctrl), Caps Lock SHALL NOT block matching, and one physical press SHALL toggle exactly once.

#### Scenario: Toggle from another app
- **WHEN** another application is focused and the user presses the configured global shortcut
- **THEN** the app window shows or hides exactly once

#### Scenario: Record a custom shortcut
- **WHEN** the user records a new combination in settings and it is free
- **THEN** the new shortcut takes effect and the old registration is released; a conflicting combination is rejected with guidance

### Requirement: Auto-lock on idle
An unlocked vault SHALL lock automatically after the configured idle period measured across real user interaction with the app window, clearing in-memory secrets per the vault-engine capability.

#### Scenario: Idle expiry
- **WHEN** no interaction occurs within the configured period
- **THEN** the vault locks and requires the master password

### Requirement: Biometric unlock where the platform provides it
On platforms with a biometric/Windows Hello provider and user opt-in, unlock SHALL offer biometric verification backed by the platform credential store; platforms without a provider SHALL NOT display a broken biometric control.

#### Scenario: Platform with biometrics
- **WHEN** the user enabled biometric unlock on a platform with a working provider
- **THEN** reopening the app offers biometric verification before password entry

#### Scenario: Platform without biometrics
- **WHEN** the app runs on a platform with no biometric provider
- **THEN** no biometric UI appears and password unlock remains the only path

### Requirement: Tray/dock presence
The app SHALL provide a persistent tray/dock presence appropriate to each platform (macOS menu-bar item, Windows system-tray icon, Linux tray or app indicator) with quick actions (show/hide, lock, quit).

#### Scenario: Tray quick-lock
- **WHEN** the user chooses Lock from the tray menu
- **THEN** the vault locks immediately and the window reflects the locked state
