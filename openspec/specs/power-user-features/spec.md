# power-user-features Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: TOTP codes are generated and displayed live

The system SHALL support TOTP (Time-based One-Time Password) codes stored as a base32-encoded secret on credential items. For items with a `totpSecret`, the credential row SHALL display the current 6-digit code calculated from the current system time, updating in real time. A progress indicator SHALL show the remaining validity window.

#### Scenario: TOTP code displays and updates for an item

- **WHEN** an item has a `totpSecret` set and the vault is unlocked
- **THEN** its row SHALL show a live 6-digit code that changes every 30 seconds
- **AND** a circular progress bar SHALL indicate the remaining time in the current 30-second window

#### Scenario: TOTP code uses configurable algorithm

- **WHEN** an item's `totpSecret` is set with `totpAlgorithm: .sha256`
- **THEN** the generated code SHALL use HMAC-SHA-256 (not SHA-1)

#### Scenario: Item without TOTP shows no code

- **WHEN** an item has no `totpSecret`
- **THEN** the row SHALL NOT display any TOTP code or progress indicator

#### Scenario: TOTP code is never persisted

- **WHEN** the vault is saved
- **THEN** the TOTP code itself SHALL NOT be written to disk (only the base32 secret is stored)

---

### Requirement: Items can be marked as favorites and float to top

The system SHALL allow users to mark credential items as favorites. Favorite items SHALL appear at the top of the item list, separated from non-favorites by a visual divider. The favorite toggle SHALL be available on the credential row and in the editor.

#### Scenario: Favorited item appears at top

- **WHEN** the user favorites an item that was in the middle of the list
- **THEN** the item SHALL move to the top of the list in the "Favorites" section

#### Scenario: Unfavoriting returns item to sort order

- **WHEN** the user removes the favorite mark from a pinned item
- **THEN** the item SHALL return to its position in the normal sort order

#### Scenario: Favorites survive vault close and reopen

- **WHEN** the user favorites items, closes the popover, and reopens
- **THEN** the items SHALL still be marked as favorites and appear at the top

---

### Requirement: Tags are structured, autocompleted, and filterable

The system SHALL store tags as an array of strings. The tag editor SHALL provide autocomplete from all existing tags and render tags as removable chips. The main vault view SHALL display filter chips for all available tags; clicking a chip SHALL filter items to those containing that tag. Migration from comma-separated string tags SHALL be automatic on first unlock.

#### Scenario: Tags render as chips in editor

- **WHEN** the user types a tag and presses comma or return
- **THEN** the tag SHALL appear as a chip with an × to remove it

#### Scenario: Tag autocomplete suggests existing tags

- **WHEN** the user begins typing a tag that partially matches an existing tag
- **THEN** a dropdown SHALL show matching existing tags

#### Scenario: Tag chip filters the item list

- **WHEN** the user clicks a tag chip in the main vault view
- **THEN** only items containing that tag SHALL be shown
- **AND** the active tag chip SHALL be visually highlighted

#### Scenario: Old comma-separated tags migrate to array

- **WHEN** a vault from a prior version with `tags: "ai, prod"` is unlocked
- **THEN** the item's tags SHALL become `["ai", "prod"]` and be saved in the new format

---

### Requirement: Vaults can be imported from Bitwarden, 1Password, and CSV

The system SHALL support importing credentials from Bitwarden JSON exports, 1Password 1PUX exports, Chrome password CSVs, and a generic KeyMan CSV format. The import SHALL show a preview of detected items with a duplicate indicator for items that match existing credentials. The user SHALL be able to select which items to import before confirming.

#### Scenario: Bitwarden JSON import previews items

- **WHEN** the user selects a Bitwarden `.json` export file
- **THEN** a preview sheet SHALL show detected logins, notes, and cards with checkboxes

#### Scenario: Duplicate items are flagged in preview

- **WHEN** an imported item matches an existing credential by title and account
- **THEN** the preview SHALL show a duplicate warning indicator (⚠) next to that item

#### Scenario: Chrome CSV imports passwords

- **WHEN** the user imports a Chrome `Passwords.csv`
- **THEN** each row's name, url, username, and password SHALL be mapped to a password-kind credential

#### Scenario: Skipped items are reported

- **WHEN** some items in the import are deselected during preview
- **THEN** only the selected items SHALL be added to the vault
- **AND** a status message SHALL report "Imported N items (M skipped)"

---

### Requirement: Duplicate credential detection warns on save

The system SHALL check for likely duplicates when saving a new credential. A duplicate SHALL be defined as an existing item with the same (case-insensitive) title and account. The system SHALL offer to either add the credential anyway, merge fields into the existing item, or cancel.

#### Scenario: Duplicate warning on matching title + account

- **WHEN** the user saves a new credential whose title and account match an existing item
- **THEN** an alert SHALL warn "A credential with this name and account already exists" with Add Anyway / Merge / Cancel options

#### Scenario: No warning for different account, same title

- **WHEN** the user saves a new credential ("GitHub", "personal@email.com") and only "GitHub" / "work@email.com" exists
- **THEN** no duplicate warning SHALL appear

#### Scenario: Editing an existing item does not trigger duplicate on itself

- **WHEN** the user edits an existing item without changing its title or account and saves
- **THEN** no duplicate warning SHALL appear

---

### Requirement: Credential list supports multiple sort orders

The system SHALL support sorting the credential list by: most recently updated (default), name A–Z, name Z–A, most recently created, and most used. The sort order SHALL persist in vault settings.

#### Scenario: Sort by name A–Z reorders list alphabetically

- **WHEN** the user selects "Name A–Z" sort order
- **THEN** items SHALL be displayed in alphabetical order by title

#### Scenario: Sort order persists across popover close

- **WHEN** the user sets sort order to "Name A–Z", closes the popover, and reopens
- **THEN** the sort order SHALL remain "Name A–Z"

#### Scenario: Most-used sort orders by view + copy count

- **WHEN** the user selects "Most Used" sort order
- **THEN** items SHALL be sorted by descending combined view and copy counts

---

### Requirement: Audit trail tracks item usage

The system SHALL track when each credential was last viewed (revealed) and last copied, along with total view and copy counts. This data SHALL be displayed as read-only metadata in the credential editor.

#### Scenario: View count increments on secret reveal

- **WHEN** the user reveals an item's secret
- **THEN** `viewCount` SHALL increment by 1 and `lastViewedAt` SHALL update to the current time

#### Scenario: Copy count increments on secret copy

- **WHEN** the user copies an item's secret
- **THEN** `copyCount` SHALL increment by 1 and `lastCopiedAt` SHALL update to the current time

#### Scenario: Audit data is visible in editor

- **WHEN** the user opens the editor for an item that has been viewed 12 times
- **THEN** the editor SHALL display "Viewed: 12 times (last: [date])" and "Copied: 5 times (last: [date])"

---

### Requirement: Password history retains previous secrets

The system SHALL retain the last 5 previous secrets for each credential item as a rolling history. When a secret is changed during editing, the old secret SHALL be prepended to the history. The history SHALL be viewable in the credential editor with the ability to reveal and copy individual historical secrets.

#### Scenario: Changing a secret saves the old one to history

- **WHEN** the user edits a credential and changes its secret from "old-secret" to "new-secret"
- **THEN** "old-secret" SHALL appear in the password history with the timestamp of the change

#### Scenario: History is capped at 5 entries

- **WHEN** an item already has 5 historical secrets and the secret is changed again
- **THEN** the oldest historical secret SHALL be dropped and the new old secret SHALL be prepended

#### Scenario: Historical secret can be revealed and copied

- **WHEN** the user expands the password history in the editor and toggles reveal on a historical entry
- **THEN** the historical secret SHALL be displayed and a copy button SHALL copy it with the auto-clear timer

#### Scenario: First-time creation has no history

- **WHEN** a new credential is created
- **THEN** its password history SHALL be empty

---

### Requirement: Optional BIP39 recovery seed phrase provides alternative unlock

The system SHALL offer, at vault creation, to generate a 12-word BIP39 mnemonic recovery phrase that can unlock the vault independently of the master password. The phrase SHALL be displayed exactly once. The system SHALL store only a SHA-256 hash of the derived seed for verification. The unlock screen SHALL offer a recovery path that accepts the 12 words.

#### Scenario: Recovery phrase is generated and displayed once after vault creation

- **WHEN** the user creates a new vault and opts in to recovery
- **THEN** a 12-word mnemonic SHALL be displayed
- **AND** after the user dismisses it, the phrase SHALL NOT be retrievable from the app

#### Scenario: Recovery phrase unlocks the vault

- **WHEN** the user enters the 12 recovery words on the unlock screen
- **THEN** the vault SHALL unlock if the derived seed's hash matches the stored hash

#### Scenario: Wrong recovery words fail to unlock

- **WHEN** the user enters incorrect recovery words
- **THEN** the vault SHALL NOT unlock and an error SHALL be shown

#### Scenario: Skipping recovery is allowed

- **WHEN** the user declines the recovery phrase during vault creation
- **THEN** the vault SHALL be created without a recovery path
- **AND** a warning SHALL be shown about permanent data loss if the master password is forgotten
