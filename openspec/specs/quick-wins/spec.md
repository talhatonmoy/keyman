# quick-wins Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Global hotkey toggles the popover

The system SHALL register a system-wide keyboard shortcut (default `⌘⇧K`) that toggles the KeyMan menu-bar popover from any application. The shortcut SHALL open the popover if it is hidden and close it if it is shown. The shortcut SHALL NOT interfere with the menu-bar icon click behavior.

#### Scenario: Hotkey opens popover from another app

- **WHEN** another application is frontmost and the user presses ⌘⇧K
- **THEN** the KeyMan popover SHALL open and accept keyboard input

#### Scenario: Hotkey closes popover when already open

- **WHEN** the KeyMan popover is open and the user presses ⌘⇧K
- **THEN** the popover SHALL close

#### Scenario: Hotkey does nothing when vault is locked

- **WHEN** the vault is locked and the user presses ⌘⇧K
- **THEN** the popover SHALL open to the unlock screen (same as clicking the menu bar icon)

---

### Requirement: Vault file is backed up before every write

The system SHALL create a backup copy of the vault file (`keyman.vault.bak`) before overwriting the vault file on every save. The system SHALL retain the last 3 backup revisions (`keyman.vault.bak`, `keyman.vault.bak.1`, `keyman.vault.bak.2`), rotating old revisions out. Backup files SHALL be stored in the same directory as the vault file.

#### Scenario: Save creates a backup

- **WHEN** the app saves the vault (creating, updating, or deleting a credential, or changing settings)
- **THEN** a copy of the current vault file SHALL be written to `keyman.vault.bak` before the vault file itself is overwritten
- **AND** the vault file SHALL be written atomically as before

#### Scenario: Backup rotation keeps last 3 revisions

- **WHEN** the vault has been saved at least 4 times
- **THEN** the files `keyman.vault.bak`, `keyman.vault.bak.1`, and `keyman.vault.bak.2` SHALL exist
- **AND** no `keyman.vault.bak.3` SHALL exist

#### Scenario: Backup survives crash during rotation

- **WHEN** a backup rotation is interrupted (e.g., app crash)
- **THEN** at least one backup file from before the interrupted save SHALL still exist and be valid

---

### Requirement: Password generator creates strong random secrets

The system SHALL provide a "Generate" button adjacent to the secret field in the credential editor. Activating the button SHALL replace the current secret field content with a randomly generated password. The generated password SHALL be 24 characters long and SHALL contain at least one character from each of: lowercase letters, uppercase letters, digits, and symbols.

#### Scenario: Generate replaces empty secret field

- **WHEN** the user opens the editor with an empty secret field and taps "Generate"
- **THEN** the secret field SHALL be populated with a 24-character random password containing all four character classes

#### Scenario: Generate warns before replacing non-empty secret

- **WHEN** the user opens the editor with a non-empty secret field and taps "Generate"
- **THEN** the system SHALL show a confirmation alert before replacing the secret

#### Scenario: Generated password uses cryptographically secure randomness

- **WHEN** a password is generated
- **THEN** the randomness SHALL be sourced from `SecRandomCopyBytes`

---

### Requirement: Keyboard shortcuts copy visible item secrets

The system SHALL register local keyboard shortcuts ⌘1 through ⌘9 that copy the secret of the Nth visible credential item in the current filtered list. The shortcuts SHALL only be active when the popover is visible and the main vault view is displayed. Pressing a shortcut when fewer than N items are visible SHALL be a no-op. Secret-copy operations SHALL resolve clipboard-clear settings and secret material under a single vault-state lock scope and SHALL NOT deadlock or freeze the application while doing so.

#### Scenario: ⌘1 copies the first visible item's secret
- **WHEN** the popover is visible with at least one item and the user presses ⌘1
- **THEN** the first item's secret SHALL be copied to the clipboard with the configured auto-clear timer

#### Scenario: ⌘5 does nothing when only 3 items are visible
- **WHEN** the user presses ⌘5 while only 3 items are visible
- **THEN** nothing is copied and no error is shown

#### Scenario: Shortcuts do not fire when editor sheet is open
- **WHEN** the credential editor sheet is open and the user presses ⌘1
- **THEN** no secret is copied while the editor intercepts keyboard input

#### Scenario: Copy does not freeze the app
- **WHEN** the user triggers any secret-copy action (keyboard shortcut, detail action, or command invocation)
- **THEN** the operation completes and the application remains responsive

---

### Requirement: Base URL is clickable

The system SHALL render an API-key credential's base URL as a clickable link that opens in the user's default web browser. Password-kind items SHALL NOT display a base URL field. Empty base URLs SHALL NOT render a clickable element.

#### Scenario: Clicking base URL opens in browser

- **WHEN** the user clicks an API-key item's base URL in the vault row
- **THEN** the URL SHALL open in the default web browser via `NSWorkspace.shared.open`

#### Scenario: Invalid URL falls back to non-clickable label

- **WHEN** an API-key item has a base URL that is not a valid URL
- **THEN** the base URL SHALL render as a static text label (no click action)

---

### Requirement: Advisory lock file prevents concurrent vault access

The system SHALL create an advisory lock file (`keyman.lock`) in the app support directory when the vault is unlocked or created. The lock file SHALL contain the current process PID and a timestamp. On subsequent unlock attempts, if a valid lock file exists (PID running and less than 30 minutes old), the system SHALL block the unlock and display a warning. If the lock file is stale (PID not running or older than 30 minutes), the system SHALL offer to break the lock. The lock file SHALL be removed on vault lock, app termination, and vault creation.

#### Scenario: Lock prevents a second instance from unlocking

- **WHEN** try to run the app, but another instance is already running with an unlocked vault, the app SHALL be prevented and show a warning that the vault is in use

#### Scenario: Stale lock is detected and can be broken

- **WHEN** KeyMan is already closed but its lock file is stale (>30 min old), the user SHALL be warned and asked whether to break it to proceed

#### Scenario: Lock file is removed on normal shutdown

- **WHEN** KeyMan locks the vault OR quits normally
- **THEN** the advisory lock file SHALL be removed

---

### Requirement: Password strength meter provides real-time feedback

The system SHALL display a color-coded strength indicator below any password field (setup, unlock, editor secret, generated passwords). The indicator SHALL classify passwords as Weak (red), Medium (yellow), or Strong (green) based on length and character-class diversity.

#### Scenario: Short password shows weak

- **WHEN** the user types a password with fewer than 8 characters
- **THEN** the strength meter SHALL display "Weak" in red

#### Scenario: Diverse long password shows strong

- **WHEN** the user types a password with at least 16 characters containing lowercase, uppercase, digits, and symbols
- **THEN** the strength meter SHALL display "Strong" in green

#### Scenario: Moderate password shows medium

- **WHEN** the user types a 12-character password with two character classes
- **THEN** the strength meter SHALL display "Medium" in yellow

---

### Requirement: Users can create custom credential categories

The system SHALL allow users to define custom credential categories beyond the built-in "API Keys" and "Passwords". Categories SHALL be stored as a list of strings in `VaultSettings.customCategories`. The category picker in the credential editor SHALL support both selecting from existing categories and typing a new category name. Deleting a category that still has items SHALL prompt the user to reassign those items to another category.

#### Scenario: New vault starts with default categories

- **WHEN** a vault is created
- **THEN** `VaultSettings.customCategories` SHALL default to `["API Keys", "Passwords"]`

#### Scenario: User adds a custom category

- **WHEN** the user adds a new category "SSH Keys" in Settings
- **THEN** "SSH Keys" SHALL appear in the credential editor's category picker

#### Scenario: Deleting a category with items prompts reassignment

- **WHEN** the user deletes the "Passwords" category and items exist in that category
- **THEN** the system SHALL prompt to choose a new category for those items before deleting

#### Scenario: Existing vault migrates categories from items

- **WHEN** an existing vault with items in category "API Keys" and "Passwords" is unlocked
- **THEN** `VaultSettings.customCategories` SHALL be populated with those categories if not already set
