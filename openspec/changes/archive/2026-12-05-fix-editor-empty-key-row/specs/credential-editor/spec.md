# Spec Delta

## MODIFIED Requirements

### Requirement: Editor input validation before submission
The editor SHALL validate and normalize inputs before sending them to the backend, rejecting malformed data client-side rather than surfacing opaque backend errors. Blank *new* key rows (rows with no stored key behind them) SHALL be treated as leftover form affordances, not data: the editor SHALL NOT submit them, and their presence SHALL NOT block or fail a save that is otherwise valid. Existing key rows keep their "leave empty to keep" semantics.

#### Scenario: Whitespace-only base URL is normalized to absent
- **WHEN** the user enters only whitespace characters in the Base URL field and saves
- **THEN** the base URL is sent as null/absent rather than a whitespace string, preventing invalid URL storage

#### Scenario: API Key credential requires at least one key value
- **WHEN** the user attempts to save an API Key credential where every key row has an empty replacement secret and no existing key IDs are referenced
- **THEN** the editor displays an inline error explaining that at least one key must have a value, and the save does not proceed

#### Scenario: Blank extra new key row does not block the save
- **WHEN** the user fills at least one new key row with a value, leaves another new key row completely blank, and saves
- **THEN** the blank row is dropped from the submitted draft and the save succeeds without a validation error

#### Scenario: Blank new row with only a reference is still dropped
- **WHEN** a new key row has a reference typed but its value is left blank and the user saves
- **THEN** the row is dropped from the submitted draft (a reference without a value is not a key) and the save proceeds with the remaining rows

#### Scenario: Existing key row left empty keeps its stored value
- **WHEN** the user edits a credential with an existing API key, leaves that row's value blank, and saves
- **THEN** the stored key value is preserved unchanged (existing "leave empty to keep" behavior)

## ADDED Requirements

### Requirement: Failed-save errors highlight the offending fields
When a save fails validation, the editor SHALL mark the offending field(s) with `aria-invalid`, surface a message stating what is wrong with that field, and move keyboard focus to the first offending field, so error text referring to highlighted fields is accurate.

#### Scenario: No key value anywhere highlights the first key row
- **WHEN** the user attempts to save an API Key credential with no key value in any row
- **THEN** the first key-value field is marked invalid, receives focus, and an inline message states that at least one key needs a value

#### Scenario: Backend validation failure no longer claims false highlighting
- **WHEN** a save is rejected by a validation error that the editor did not anticipate
- **THEN** the editor shows the backend's message as-is and does not claim that fields are highlighted unless fields actually are
