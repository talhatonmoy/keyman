# vault-item-workflows Specification

## Purpose

Define how users create and view standalone notes, inspect API key details, and open or hide the KeyMan window with a configurable shortcut.

## Requirements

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

### Requirement: Expandable API key details
The system SHALL allow a user to expand an API key card from its eye control to reveal the key and all saved details, including every model and its notes. The list SHALL keep at most one API key card expanded; expanding another card SHALL close the previously expanded card. Model fields SHALL remain repeatable when editing API keys.

#### Scenario: Expand API key details
- **WHEN** a user activates the eye control on a collapsed API key card
- **THEN** the card expands and shows the secret and all saved details

#### Scenario: Switch expanded API key
- **WHEN** one API key card is expanded and the user expands a different API key card
- **THEN** the first card collapses and the selected card expands

### Requirement: Configurable global show and hide shortcut
The system SHALL allow users to configure the shortcut in General settings and use it to show or hide the KeyMan window while KeyMan is in the background.

#### Scenario: Toggle KeyMan from another app
- **WHEN** a user presses the configured shortcut while another app is active
- **THEN** KeyMan alternates between visible and hidden

#### Scenario: Change shortcut
- **WHEN** a user records and saves a different shortcut in General settings
- **THEN** the new shortcut toggles KeyMan and replaces the previous shortcut
