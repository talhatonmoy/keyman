# secret-storage-in-vault Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Credential secrets are stored inline in the encrypted vault

Each credential item SHALL store its secret as an inline string field within the encrypted vault payload. Reading, revealing, or copying a secret SHALL obtain the value from the in-memory decrypted payload, not from the macOS Keychain. Writing (creating or editing) a credential SHALL store the secret into the payload's inline field. The macOS Keychain SHALL NOT be used as the store of record for credential secrets.

#### Scenario: New item saves its secret into the vault

- **WHEN** the user creates a new credential with a secret and saves it
- **THEN** the secret SHALL be stored inline on that item in the encrypted vault payload
- **AND** no per-credential Keychain entry SHALL be created for that secret

#### Scenario: Reveal reads the inline secret

- **WHEN** the user reveals a stored credential's secret while the vault is unlocked
- **THEN** the displayed value SHALL come from the in-memory decrypted payload without a Keychain call

#### Scenario: Editing an item preserves and updates the inline secret

- **WHEN** the user edits an item, leaves the secret field empty, and saves
- **THEN** the existing inline secret SHALL be preserved unchanged
- **AND** when the user enters a new secret and saves, the inline secret SHALL be replaced with the new value

### Requirement: Secrets survive app rebuilds without signature-dependent failures

Secret storage SHALL NOT depend on the app's code-signature stability. Rebuilding and relaunching the app (which changes the adhoc signature) SHALL NOT cause secret reads or writes to fail with signature-bound Keychain ACL errors.

#### Scenario: Rebuilt app reads and writes secrets normally

- **WHEN** the app is rebuilt (new cdhash) and relaunched, then the user unlocks and edits a credential
- **THEN** the save SHALL succeed and subsequent reveal/copy SHALL return the stored secret
- **AND** no `errSecAuthFailed` or `errSecUserCanceled` (-128) shall occur for credential secrets

### Requirement: Existing vaults migrate secrets inline on unlock

When unlocking a vault whose items have no inline secret (written by a prior version that stored secrets in the Keychain), the app SHALL attempt, per item, to read the old Keychain entry and store its value into the inline field. Items whose Keychain entry is still readable SHALL be migrated transparently. Items whose Keychain entry cannot be read due to signature-bound ACL failure SHALL retain all their metadata (title, account, notes, tags, base URL, model) with the secret left empty, and the user SHALL be informed.

#### Scenario: Readable Keychain secrets migrate transparently

- **WHEN** the user unlocks an old vault whose Keychain entries are still readable
- **THEN** each readable secret SHALL be copied into the item's inline field and persisted on the next save
- **AND** reveal/copy of those items SHALL work from the inline value

#### Scenario: Unreadable Keychain secrets are flagged, metadata preserved

- **WHEN** the user unlocks an old vault whose Keychain entries return `errSecAuthFailed` or `errSecUserCanceled` (-128)
- **THEN** the vault SHALL unlock successfully with all item metadata intact
- **AND** affected items SHALL have an empty secret
- **AND** the user SHALL see a status message indicating that some secrets could not be recovered and may be re-entered or restored from a backup

#### Scenario: Mixed readability migrates what it can

- **WHEN** an old vault has some readable and some unreadable Keychain entries
- **THEN** readable entries SHALL be migrated inline and unreadable entries SHALL be left empty with metadata intact, and the status SHALL report the count of unrecoverable secrets

### Requirement: Backups remain compatible and carry secrets inline

Export SHALL write secrets into the backup from the inline payload field. Import SHALL read secrets from the backup into the inline payload field. A backup written by this version SHALL import into a prior version (which reads secrets from the backup into its Keychain), and a backup written by a prior version SHALL import into this version (which reads backup secrets into inline fields).

#### Scenario: New backup imports into old app

- **WHEN** a backup written by this version is imported into a prior version of the app
- **THEN** the prior version SHALL restore secrets into its Keychain from the backup's secrets array

#### Scenario: Old backup imports into new app

- **WHEN** a backup written by a prior version is imported into this version
- **THEN** secrets SHALL be restored into the inline payload fields from the backup's secrets array
- **AND** no per-credential Keychain entries SHALL be created

#### Scenario: Export carries inline secrets into the backup

- **WHEN** the user exports a backup
- **THEN** the backup's secrets array SHALL be populated from the inline secret fields of the items

### Requirement: Master-password auto-unlock remains Keychain-backed

The optional master-password auto-unlock account in the macOS Keychain SHALL remain the mechanism for unlocking the vault automatically at launch. This change SHALL NOT alter the master-password Keychain entry's behavior.

#### Scenario: Auto-unlock still works after rebuild

- **WHEN** the app is rebuilt and relaunched and automatic unlock is enabled
- **THEN** the master password SHALL still be read from the Keychain and the vault SHALL unlock automatically
- **AND** this SHALL not be affected by the credential-secret storage change
