# credential-ui Specification

## Purpose

Owns the desktop credential-manager UI: list/search/sort, summary cards with disclosure, grouped public details, per-key copy, model testing with stable feedback, the credential editor, TOTP display, and settings — as the web-frontend implementation of the established KeyMan interaction design.

## Requirements

### Requirement: Compact summary cards with disclosure
Credentials SHALL render as compact summary rows (favorite, icon, title, secondary line of key/model counts or account/note preview, essential actions) with a disclosure control toggling a full-width grouped detail region below.

#### Scenario: Toggle details
- **WHEN** a user activates the chevron disclosure on a credential
- **THEN** the chevron rotates to match state, activation reads Show details/Hide details, and the summary height stays stable

#### Scenario: Direct click toggles once
- **WHEN** a user clicks the summary title directly
- **THEN** the card expands or collapses exactly once per activation

### Requirement: Grouped public detail sections
Expanded details SHALL present grouped sections — Connection (base URL with copy/open), API Keys (per-key reference labels, concealed indicators, per-key copy), Models (shared test-key selector in the heading, per-model copy and test actions, stable feedback line), and Notes & Tags (selectable notes, tag chips) — using the secret-free projection.

#### Scenario: Expand an API credential
- **WHEN** an API-key credential with a base URL, two named keys, two models, notes, and tags is expanded
- **THEN** all four groups appear full-width with per-key copy controls and one shared test-key selector

#### Scenario: Long values adapt
- **WHEN** labels or values exceed the available width at default or larger text sizes
- **THEN** content wraps or stacks instead of clipping or overflowing horizontally

### Requirement: Model testing with per-model feedback
Each model row SHALL retain an independent test action with per-model status (idle/testing/succeeded/failed) presented in a dedicated feedback line that does not resize controls, and overlapping outcomes SHALL keep their key/model association when the selected key changes.

#### Scenario: Test two models
- **WHEN** a user tests two models on one credential
- **THEN** each row keeps its own testing/success/failure feedback and results stay associated with the selected key at test time

#### Scenario: Test cannot run
- **WHEN** a model's base URL or key prerequisite is missing
- **THEN** the action is visibly disabled with nearby recovery guidance and cannot start a request

### Requirement: Credential editor
Creating and editing credentials SHALL offer type selection, name, account, base URL, multi-model inputs, per-key rows (reference + new/replace value with leave-empty-to-keep), notes, tags, TOTP secret/algorithm, and favorite — with standard text-editing behavior in every field.

#### Scenario: Edit keeps unspecified values
- **WHEN** an existing credential is saved with an existing key's replacement value left empty
- **THEN** the stored key value is preserved

### Requirement: List navigation and quick copy
Search, category/tag filters, sort orders (updated/name/created/most-used with favorites first), and numeric quick-copy shortcuts (list-context ⌘1–⌘9 / Ctrl1–9 by platform convention) SHALL operate on the filtered/sorted order with visible success feedback; quick-copy SHALL NOT fire while a text input or editor sheet has focus.

#### Scenario: Quick copy from the list
- **WHEN** the list — not an input or sheet — has focus and the user invokes a documented numeric shortcut
- **THEN** the intended item is copied with feedback, and no secret value appears in the UI

#### Scenario: Cursor in an input
- **WHEN** any editable field has focus and a numeric shortcut is pressed
- **THEN** the shortcut does not copy background credentials or change clipboard content

### Requirement: TOTP display
Credentials with a stored TOTP secret SHALL display the current code with remaining-time indicator, generating codes per the stored algorithm without exposing the secret.

#### Scenario: Read a TOTP code
- **WHEN** a TOTP credential is expanded
- **THEN** the current code and its countdown are visible and refresh each time step

### Requirement: Settings surface
Settings SHALL include theme (system/light/dark), autostart, auto-lock, clipboard-clear interval, custom categories, backup folder, recovery-phrase management, and the global shortcut recorder, each taking effect without restart where the platform allows.

#### Scenario: Change theme
- **WHEN** the user switches theme
- **THEN** the UI restyles immediately in both light and dark appearances

### Requirement: Setup, unlock, and recovery
First-run SHALL create a vault with master password confirmation and recovery-phrase display; subsequent runs unlock by password (or remembered credential where the platform keyring allows); recovery from the 12-word phrase SHALL restore access.

#### Scenario: First run
- **WHEN** no vault exists and the user completes setup
- **THEN** a new encrypted vault exists, the recovery phrase is shown once, and the manager opens

#### Scenario: Recover from phrase
- **WHEN** the user enters the correct 12-word recovery phrase
- **THEN** the vault unlocks using the phrase-derived credential
