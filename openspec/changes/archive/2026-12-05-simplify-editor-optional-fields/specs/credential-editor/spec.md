# Spec Delta

## REMOVED Requirements

### Requirement: Editor input validation before submission
**Reason**: Replaced by name-only validation — the item Name is the only required field, every other field (key/password values, account, base URL, models, notes) is optional and saves empty; blank new key rows are dropped as leftover affordances rather than rejected, and an API Key credential no longer requires a key value.
**Migration**: The surviving behavior (whitespace-only base URL normalization) and the new contract are carried by the ADDED requirement "Name-only validation" in this delta; the error-highlighting contract moves to the ADDED requirement "Failed-save errors highlight the offending fields".

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: Grouped sections with persistent action footer
The editor SHALL organize its fields into visually grouped sections (Item, Models, API Keys for API type, Notes) with consistent section rhythm, and SHALL present its action row (Save credential as the single primary action; Cancel subordinate) in a persistent footer region that remains visible while the form body scrolls.

#### Scenario: Persistent save affordance
- **WHEN** the user scrolls within the editor sheet
- **THEN** the Save credential button remains visible and operable in the footer without scrolling to the bottom of the form

#### Scenario: Save behavior unchanged
- **WHEN** the user activates Save
- **THEN** all existing duplicate-resolution and data-preservation semantics apply exactly as before this change
