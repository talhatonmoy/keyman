# secret-privacy Specification

## Purpose

Owns the prohibition on raw API-key material in any public UI surface, the projection-based state model, redaction of provider diagnostics, and secret-free accessibility output — independent of the widget framework.

## Requirements

### Requirement: No raw API key in public library surfaces
Collapsed or expanded credential views and their key/model metadata SHALL NOT render, select, or derive visible text from API-key secret values.

#### Scenario: Expand a stored credential
- **WHEN** a user activates an API-key credential's details control
- **THEN** only names, references, fixed concealed placeholders, connection information, models, and other public metadata appear

#### Scenario: Interact repeatedly
- **WHEN** a user repeatedly clicks a card title, disclosure control, empty background, or key copy action
- **THEN** no interaction path places raw or partial API-key text into the public UI, including prefix/suffix previews

### Requirement: Secret-free UI state by projection
Public UI state SHALL be a projection containing only metadata and stable key IDs; raw secrets SHALL resolve exclusively at action boundaries (copy, test) and never populate UI state.

#### Scenario: Copy populates no reveal state
- **WHEN** a user copies a stored key through its row control
- **THEN** the intended value enters the clipboard under clearing rules and the UI state contains no secret material

### Requirement: Privacy across stored data formats
Concealment SHALL apply equally to current multi-key records and legacy single-secret records, including credentials with empty key values or missing references, without falling back to raw storage values.

#### Scenario: Legacy record before migration
- **WHEN** an API-key record with only legacy single-secret storage is expanded
- **THEN** a safe concealed representation or recovery-safe empty state appears, never the legacy field's value

### Requirement: Redacted provider diagnostics
Model-test failure text SHALL show the provider's exact structured error message when available, with stored credentials, credential excerpts of 8–20 characters, and Bearer tokens redacted before display; raw response bodies SHALL NOT be shown.

#### Scenario: Provider echoes a credential
- **WHEN** a provider error message contains the stored key or a substring of it
- **THEN** the displayed text replaces those substrings with a redaction marker while preserving the rest of the provider's wording

#### Scenario: No structured message
- **WHEN** a provider returns an error status without a usable structured message
- **THEN** a status-only failure line appears instead of a raw body

### Requirement: Accessibility output is secret-free
Screen-reader labels, values, hints, and selected text SHALL NOT include API-key material or concealed decorative characters.

#### Scenario: Traverse details with assistive tech
- **WHEN** an assistive-technology user moves across disclosure, key rows, and copy controls
- **THEN** they hear key references or positional labels and actions, not stored values or concealed placeholder characters

### Requirement: Clipboard clearing
Secret copies SHALL arm a clearing timer that clears the clipboard after the configured interval unless the user replaced the content, and non-secret copies SHALL NOT cancel an armed secret clear.

#### Scenario: Secret copy clears
- **WHEN** a secret is copied with a non-zero clear interval and the clipboard still holds it at expiry
- **THEN** the clipboard is cleared
