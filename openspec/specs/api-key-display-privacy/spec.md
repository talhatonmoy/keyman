# api-key-display-privacy Specification

## Purpose

Prevents raw API-key material from appearing in any library or public credential surface while retaining deliberate copy and model-test operations behind explicit user action.

## Requirements

### Requirement: No raw API key in public library surfaces
Collapsed or expanded credential cards and their key/model metadata SHALL NOT render, select, prefix/suffix-reveal, or derive visible text from API-key secret values.

#### Scenario: Expand a stored credential
- **WHEN** a user activates an API-key card’s details control
- **THEN** only names, references, fixed concealed placeholders, connection information, models, and other public metadata appear

#### Scenario: Click a card repeatedly
- **WHEN** a user repeatedly clicks a card title, disclosure control, empty background, or key copy action
- **THEN** no interaction path places raw API-key text into the public detail view

#### Scenario: Inspect for prefix or suffix disclosure
- **WHEN** public details render stored secrets in any form
- **THEN** no secret-bearing form is considered public, including redacted tails, last-four-character previews, or full/partial key excerpts

### Requirement: Public privacy across stored data formats
Concealment SHALL apply equally to current multi-key records and legacy records, regardless of whether their public metadata includes a canonical key array.

#### Scenario: Legacy record without canonical keys
- **WHEN** an API-key record has only legacy single-secret storage and is expanded before migration completes
- **THEN** the interface shows a safe concealed representation or a recovery-safe empty state, never the legacy field’s secret value

#### Scenario: Key-less or empty reference metadata
- **WHEN** a stored credential lacks available key references or contains empty key values
- **THEN** the interface communicates that state without falling back to raw `secret`, `secretID`, or hidden storage data

#### Scenario: Inspect decrypted vault-backed item metadata
- **WHEN** an unlocked item necessarily contains secret data for operational use
- **THEN** public UI metadata exposes no reference to or direct value from any secret-bearing item property

### Requirement: Accessibility content is secret-free
Screen-reader labels, values, hints, selected text, and other accessibility descriptions of public surfaces SHALL NOT include API-key material.

#### Scenario: VoiceOver navigates API details
- **WHEN** a VoiceOver user traverses a card’s disclosure, key row, and Copy controls
- **THEN** they hear the key reference or positional label and action, but not the stored key or concealed decorative characters

#### Scenario: System text selection inspects public fields
- **WHEN** a user selects public text or requests its accessible value
- **THEN** no key-bearing backing-string representation is exposed by that surface

### Requirement: Verify exposure from the delivered app bundle
The delivered app MUST be verified for secret concealment against a known secret fixture, using the user’s observed reproduction if source inspection does not reproduce it.

#### Scenario: Install replacement app
- **WHEN** a user launches the build supplied for this refinement
- **THEN** automated UI coverage or an explicit UI test trace identifies the running app’s build and proves the fixture secret nowhere appears in public details or accessibility output

#### Scenario: Reported raw exposure persists
- **WHEN** a user-supplied reproduction still shows a raw API key after the fix
- **THEN** implementation is incomplete until that display surface is removed or the exact remaining reproduction is documented as an unresolved blocker, not marked complete by tests alone

### Requirement: Safe actions do not require reveal
Per-key copying and model testing SHALL access operational values only for their intended task and SHALL NOT introduce visual disclosure or rely on cached reveal state.

#### Scenario: Copy an unnamed key
- **WHEN** a user copies a key by its positional label
- **THEN** exactly that key enters the clipboard under existing clearing rules, and the public detail view retains its concealed indicator

#### Scenario: Test with a chosen key
- **WHEN** a user tests a model with a selected key
- **THEN** no test action, state change, error feedback, or accessibility announcement includes the key
