# credential-metadata Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: API-key items store optional base URL and model

The credential model SHALL support optional `baseURL` and `model` string fields on each credential item. These fields SHALL be `nil` by default and SHALL be surfaced in the editor and on rows only for API-key items (`kind == .apiKey`). Password-kind items SHALL NOT expose these fields in the UI. The fields SHALL be stored in the encrypted vault payload, not in the macOS Keychain.

#### Scenario: Existing vault with no base URL or model loads unchanged

- **WHEN** the app unlocks a `keyman.vault` file written by a prior version that contains no `baseURL` or `model` keys in its items
- **THEN** the vault SHALL decode successfully and every item's `baseURL` and `model` SHALL be `nil`
- **AND** no migration step, version bump, or user prompt SHALL occur

#### Scenario: Existing backup with no base URL or model imports unchanged

- **WHEN** the app imports a `.keymanbackup` file written by a prior version whose items contain no `baseURL` or `model` keys
- **THEN** the import SHALL succeed and every imported item's `baseURL` and `model` SHALL be `nil`

#### Scenario: New API-key item with base URL and model persists

- **WHEN** the user creates an API-key item and enters a base URL and a model
- **THEN** the saved item SHALL persist `baseURL` and `model` in the encrypted vault
- **AND** the values SHALL reappear when the item is edited later

#### Scenario: Password item does not expose base URL or model

- **WHEN** the user creates or edits a password-kind item
- **THEN** the editor SHALL NOT display base URL or model fields
- **AND** saving SHALL set both fields to `nil` for that item

### Requirement: Base URL and model are copyable independently of the secret

The system SHALL allow the user to copy an API-key item's base URL and model to the system clipboard independently of copying the secret. Copying base URL or model SHALL NOT arm the secret-clear clipboard timer and SHALL NOT cancel an already-armed secret-clear timer.

#### Scenario: Copy base URL does not disturb a pending secret-clear timer

- **WHEN** the user copies an item's secret (arming a clipboard-clear timer) and then copies that item's base URL
- **THEN** the clipboard SHALL hold the base URL
- **AND** the previously armed secret-clear timer SHALL remain armed and SHALL still fire and clear the clipboard at its scheduled time if the clipboard still holds the secret value

#### Scenario: Copy base URL when empty is unavailable

- **WHEN** an API-key item has an empty `baseURL`
- **THEN** the row SHALL NOT render a copy affordance for the base URL

#### Scenario: Copy model does not auto-clear

- **WHEN** the user copies an item's model
- **THEN** the clipboard SHALL hold the model and SHALL NOT arm any clipboard-clear timer for that copy
