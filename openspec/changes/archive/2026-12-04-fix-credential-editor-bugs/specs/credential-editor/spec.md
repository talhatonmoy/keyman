# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: Editor input validation before submission
The editor SHALL validate and normalize inputs before sending them to the backend, rejecting malformed data client-side rather than surfacing opaque backend errors.

#### Scenario: Whitespace-only base URL is normalized to absent
- **WHEN** the user enters only whitespace characters in the Base URL field and saves
- **THEN** the base URL is sent as null/absent rather than a whitespace string, preventing invalid URL storage

#### Scenario: API Key credential requires at least one key value
- **WHEN** the user attempts to save an API Key credential where every key row has an empty replacement secret and no existing key IDs are referenced
- **THEN** the editor displays an inline error explaining that at least one key must have a value, and the save does not proceed

### Requirement: Credential kind stability during edit
The editor SHALL NOT silently change a credential's kind (type) during save operations. The kind used for persistence SHALL match either the existing item's kind (when editing) or the user's explicit selection (when creating).

#### Scenario: Editing preserves the original kind
- **WHEN** the user opens an existing credential of any kind for editing and saves without changing the type picker
- **THEN** the saved item retains its original kind, regardless of what the default type picker value was set to

#### Scenario: New item uses the selected kind
- **WHEN** the user creates a new credential and selects a specific kind from the type picker
- **THEN** the saved item's kind matches the user's selection, not a hardcoded default
