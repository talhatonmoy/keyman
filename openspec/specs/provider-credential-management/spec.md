# provider-credential-management Specification

## Purpose

Manages one or more API keys within each provider credential while preserving secret confidentiality, stable key identity, and compatibility with existing encrypted vaults and backups.

## Requirements

### Requirement: Multiple API keys per provider
The system SHALL allow an API-key credential to contain multiple keys and SHALL allow keys to be added, edited, or removed independently without changing sibling keys.

#### Scenario: Add a second key
- **WHEN** a user adds a second secret to an existing API-key credential and saves
- **THEN** the credential contains both keys in their displayed order with their original values intact

#### Scenario: Remove one of several keys
- **WHEN** a user removes one key from a credential that has other keys and saves
- **THEN** only that key is removed and the remaining keys retain their identities, references, and values

#### Scenario: Save a new credential without a usable key
- **WHEN** all key rows in a new API-key credential are empty and the user attempts to save
- **THEN** saving is unavailable until at least one non-empty key value is entered

### Requirement: Optional key reference names
Each API key SHALL support an optional trimmed reference name, and unnamed keys SHALL receive a deterministic positional display label.

#### Scenario: Save a named key
- **WHEN** a user enters "Production" as a key reference and saves
- **THEN** "Production" identifies that key wherever key selection or copying is offered

#### Scenario: Save an unnamed key
- **WHEN** a user leaves a key reference blank and saves
- **THEN** no reference is stored and the interface displays a stable label such as "Key 2" based on its position

#### Scenario: Reference-only row
- **WHEN** a retained existing key has an unchanged secret and its reference is edited
- **THEN** the new reference is saved without requiring the user to re-enter the secret

### Requirement: Existing key preservation while editing
Existing secrets SHALL be retained when their editor values are left empty, and replacing or removing a key SHALL affect only that key.

#### Scenario: Edit provider metadata only
- **WHEN** a user edits the title, base URL, models, or references without entering replacement key values
- **THEN** all existing key values remain retrievable after saving

#### Scenario: Replace one key
- **WHEN** a user enters a replacement value in one existing key row and saves
- **THEN** that key returns the replacement value and all other key values are unchanged

### Requirement: Secret-safe key copying
The system SHALL copy an explicitly selected API key without revealing it in public details and SHALL apply the configured secret clipboard-clearing behavior.

#### Scenario: Copy an unnamed key
- **WHEN** a user chooses the copy action for the second unnamed key in public details
- **THEN** exactly that key's value is placed on the clipboard as a secret and no key value is displayed

#### Scenario: Copy from a multi-key card action
- **WHEN** a user invokes the card-level copy action on a credential with multiple keys
- **THEN** the user can select which reference or positional key label to copy instead of an implicit key being chosen

#### Scenario: Copy from a single-key card action
- **WHEN** a user invokes the card-level copy action on a credential with one key
- **THEN** that key is copied directly without an additional selection step

### Requirement: Legacy single-key migration
API-key records saved before multiple-key support SHALL decode as one-key records without requiring user repair or losing their existing secret.

#### Scenario: Decode a legacy record
- **WHEN** the app reads an encrypted vault containing only legacy single-key fields
- **THEN** the API-key credential exposes one key with a stable identity and the legacy secret value

#### Scenario: Continue legacy quick-copy behavior
- **WHEN** a quick-copy shortcut targets a multi-key API credential
- **THEN** the first stored key is copied consistently and the operation does not reveal any key

### Requirement: Non-API credential compatibility
The multiple-key representation SHALL apply only to API-key credentials; password, note, and other credential secret behavior SHALL remain unchanged.

#### Scenario: Edit a password credential
- **WHEN** a user edits a Passwords credential using its single-secret editor
- **THEN** its secret, secret history, copy, and explicit reveal behavior continue to work as before

### Requirement: Multi-key backup and restore
Encrypted backups SHALL preserve every API key and its association with its credential and key identity while continuing to import legacy single-key backups.

#### Scenario: Restore a multi-key backup
- **WHEN** a user imports an encrypted backup containing multiple API keys
- **THEN** all key values, optional references, ordering, and credential associations are restored

#### Scenario: Import a legacy backup
- **WHEN** a user imports a backup created before multi-key support
- **THEN** each legacy API-key secret is restored as that credential's first key

#### Scenario: Secrets remain protected at rest
- **WHEN** key metadata or secrets are persisted or exported
- **THEN** secret values remain inside the encrypted vault or encrypted backup rather than being written as plaintext metadata
