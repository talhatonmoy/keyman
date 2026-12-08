# Spec Delta

## MODIFIED Requirements

### Requirement: Standalone notes
The system SHALL allow users to create and save a Notes item with a title and note body without requiring a secret, username, URL, or model. Notes SHALL be searchable and editable like other vault items.

#### Scenario: Create a note
- **WHEN** a user selects the Notes item type, enters a title and note body, and saves
- **THEN** the note is saved in the vault and appears in the Notes category

#### Scenario: Create a note with an empty body
- **WHEN** a user saves a Notes item with a title and an empty body
- **THEN** the item is saved without requiring a secret

#### Scenario: Edit a note without secret material
- **WHEN** a user edits a saved note, changes its title or body, and submits no secret
- **THEN** the note saves successfully and remains a Notes item
