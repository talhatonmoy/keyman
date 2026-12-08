# credential-editor Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Type picker
The editor SHALL present a two-option segmented control letting the user choose the credential type — **API Keys** or **Passwords** — which drives which fields appear.

#### Scenario: Default type on new add
- **WHEN** the user opens the editor to add a new item
- **THEN** the type picker is visible and defaults to the currently selected category (API Keys when none)

#### Scenario: Switching type
- **WHEN** the user switches the type between API Keys and Passwords
- **THEN** the type-specific field (Model Name vs Username/Email) swaps accordingly and the secret field relabels (API Key vs Password)

### Requirement: Minimal type-aware field set
The editor SHALL collect only the fields relevant to the chosen type and no others. The editor SHALL NOT present TOTP or Tags editing: the TOTP section (secret input, algorithm select, keep-current-secret option) and the tags input are removed from both create and edit; stored TOTP secrets and tags remain in the vault data and are preserved untouched by editor saves.

#### Scenario: API Key fields
- **WHEN** the type is API Keys
- **THEN** the form shows Name, Base URL, Model Name, API Key (secret), and Note — and nothing else

#### Scenario: Password fields
- **WHEN** the type is Password
- **THEN** the form shows Name, Base URL, Username/Email, Password (secret), and Note — and nothing else

#### Scenario: Removed fields are absent
- **WHEN** the editor is open (either type)
- **THEN** there is no Category dropdown, TOTP section, Tags field, Favorite toggle, password generator button, password strength bar, Activity section, or Password History section

#### Scenario: Stored TOTP survives an editor save
- **WHEN** the user edits a credential that has a stored TOTP secret and saves without the editor offering any TOTP input
- **THEN** the stored TOTP secret and its algorithm are unchanged and still work in the detail view

#### Scenario: Stored tags survive an editor save
- **WHEN** the user edits a credential that has stored tags and saves without the editor offering a tags input
- **THEN** the stored tags are unchanged and still appear in the detail view and filters

### Requirement: Secret field visibility toggle
The secret field SHALL provide a show/hide toggle so the user can verify what they typed, without any generator or strength meter.

#### Scenario: Toggle secret visibility
- **WHEN** the user clicks the eye toggle next to the secret field
- **THEN** the secret switches between masked and plain text

### Requirement: Explicit close button
The editor SHALL provide an explicit ✕ close button in its header that dismisses the editor without saving. The close button SHALL live in a persistent (sticky) header region that remains visible while the form body scrolls, alongside the editor title ("Edit credential" / "New credential").

#### Scenario: Close with ✕
- **WHEN** the user clicks the ✕ button in the editor header
- **THEN** the editor dismisses and no item is created or modified

#### Scenario: Close guards unsaved changes
- **WHEN** the user activates the ✕ close button while the editor has unsaved changes
- **THEN** the unsaved-changes confirmation dialog is shown before the editor dismisses

#### Scenario: Close affordance stays reachable
- **WHEN** the user scrolls anywhere within the editor form body
- **THEN** the ✕ close button and the editor title remain visible in the sticky header

### Requirement: Data-preserving save
Saving SHALL NOT erase stored TOTP, tags, favorite state, or API keys merely because those fields were absent, empty, or unchanged in the submitted form. An explicitly cleared optional field (TOTP secret) SHALL be honored when the user signals intent to clear it. Empty secrets SHALL NOT be persisted as blank strings; they SHALL be treated as absent. Duplicate merge operations SHALL preserve all existing data not explicitly replaced by the draft. Favorite toggles SHALL NOT require re-submitting secret material.

#### Scenario: Edit an item that has TOTP/tags/favorite
- **WHEN** the user edits an existing item that has a TOTP secret, tags, or is favorited, changes only the Name, and saves
- **THEN** the saved item retains its original TOTP secret, tags, and favorite state

#### Scenario: Base URL stored for both types
- **WHEN** the user saves an item (either type) with a Base URL filled in
- **THEN** the Base URL is persisted on the item

#### Scenario: API item clears Reference
- **WHEN** the user saves an API Key item
- **THEN** the account/Reference value is empty (Username/Email applies to Password items only)

#### Scenario: Empty primary secret is not stored as a blank string
- **WHEN** the user saves a non-API-Key credential (Password or Note) without entering a primary secret
- **THEN** the item's secret field is absent (None/null), not an empty string, and copy-to-clipboard reports "No secret is stored for this item" rather than copying nothing silently

#### Scenario: Explicit TOTP clearing
- **WHEN** the user edits an existing credential that has a TOTP secret, deletes the TOTP secret field content, and explicitly opts out of keeping the stored value
- **THEN** the saved item's TOTP secret is removed (set to None/null)

#### Scenario: Merge preserves API keys from the target
- **WHEN** the user resolves a duplicate via Merge and the draft contains no API key rows
- **THEN** the merged result retains the existing target item's API keys and primary secret rather than replacing them with empty values

#### Scenario: Toggle favorite without secret loss
- **WHEN** the user toggles the favorite state of an existing credential through the detail view
- **THEN** the operation succeeds without requiring the current secret value, and the stored secret remains unchanged

### Requirement: Name-only validation
The editor SHALL validate and normalize inputs before sending them to the backend. The item Name SHALL be the only required field, in both create and edit. Every other field — key/password values, account, base URL, models, notes — SHALL be optional and save empty. Blank *new* key rows (rows with no stored key behind them) SHALL be treated as leftover form affordances, not data: the editor SHALL NOT submit them. Existing key rows keep their "leave empty to keep" semantics.

#### Scenario: Whitespace-only base URL is normalized to absent
- **WHEN** the user enters only whitespace characters in the Base URL field and saves
- **THEN** the base URL is sent as null/absent rather than a whitespace string, preventing invalid URL storage

#### Scenario: Name is the only required field
- **WHEN** the user enters only a Name and saves a credential of any type, with no key value, password, account, base URL, models, or notes
- **THEN** the save succeeds and the item is stored with only its name (optional fields absent, not blank strings)

#### Scenario: API Key item with zero keys saves
- **WHEN** the user saves an API Key credential whose every key row is blank, with a Name filled
- **THEN** the save succeeds and the item is stored with no API keys (explicitly empty)

#### Scenario: Blank extra new key row does not block the save
- **WHEN** the user fills at least one new key row with a value, leaves another new key row completely blank, and saves
- **THEN** the blank row is dropped from the submitted draft and the save succeeds without a validation error

#### Scenario: Blank new row with only a reference is still dropped
- **WHEN** a new key row has a reference typed but its value is left blank and the user saves
- **THEN** the row is dropped from the submitted draft (a reference without a value is not a key) and the save proceeds with the remaining rows

#### Scenario: Existing key row left empty keeps its stored value
- **WHEN** the user edits a credential with an existing API key, leaves that row's value blank, and saves
- **THEN** the stored key value is preserved unchanged (existing "leave empty to keep" behavior)

### Requirement: Failed-save errors highlight the offending fields
When a save fails validation, the editor SHALL mark the offending field(s) with `aria-invalid`, surface a message stating what is wrong with that field, and move keyboard focus to the first offending field, so error text referring to highlighted fields is accurate.

#### Scenario: Empty name highlights and focuses the Name field
- **WHEN** the user saves with the Name empty or whitespace-only
- **THEN** the Name field is marked invalid, receives focus, and an inline error states a name is required

#### Scenario: Persistence failure remains actionable
- **WHEN** the backend rejects a valid draft during save
- **THEN** the editor remains open, displays a human-readable error associated with the save action, and does not discard the draft

### Requirement: Credential kind stability during edit
The editor SHALL NOT silently change a credential's kind (type) during save operations. The kind used for persistence SHALL match either the existing item's kind (when editing) or the user's explicit selection (when creating).

#### Scenario: Editing preserves the original kind
- **WHEN** the user opens an existing credential of any kind for editing and saves without changing the type picker
- **THEN** the saved item retains its original kind, regardless of what the default type picker value was set to

#### Scenario: New item uses the selected kind
- **WHEN** the user creates a new credential and selects a specific kind from the type picker
- **THEN** the saved item's kind matches the user's selection, not a hardcoded default

### Requirement: Scrollable form
The editor SHALL remain scrollable so the form never overflows the window.

#### Scenario: Form fits
- **WHEN** the form content fits the viewport
- **THEN** no scrolling is required

#### Scenario: Small window
- **WHEN** the window is smaller than the form
- **THEN** the user can scroll to reach the Save button

### Requirement: Grouped sections with persistent action footer
The editor SHALL organize its fields into visually grouped sections (Item, Models, API Keys for API type, Notes) with consistent section rhythm, and SHALL present its action row (Save credential as the single primary action; Cancel subordinate) in a persistent footer region that remains visible while the form body scrolls.

#### Scenario: Persistent save affordance
- **WHEN** the user scrolls within the editor sheet
- **THEN** the Save credential button remains visible and operable in the footer without scrolling to the bottom of the form

#### Scenario: Save behavior unchanged
- **WHEN** the user activates Save
- **THEN** all existing duplicate-resolution and data-preservation semantics apply exactly as before this change
