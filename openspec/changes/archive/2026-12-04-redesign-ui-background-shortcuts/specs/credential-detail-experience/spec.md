# Spec Delta

## ADDED Requirements

### Requirement: Adaptive dedicated detail layout
Credential details SHALL appear beside the list in a wide master/detail layout and in a full-width pane with explicit Back navigation at narrower supported widths.

#### Scenario: Select an item in a wide window
- **WHEN** the user selects a credential with sufficient window width for both regions
- **THEN** the list and selected item’s detail surface remain visible together with a clear selected state

#### Scenario: Open and leave details in a narrow window
- **WHEN** the user selects a credential at a narrow width and then activates Back
- **THEN** the detail pane gives way to the prior list with its search, filters, scroll position, and selection context intact

#### Scenario: No credential selected
- **WHEN** the wide workspace has no selected credential
- **THEN** the detail region explains how to select or add an item rather than displaying another credential’s data

### Requirement: Detail selection remains synchronized
The selected credential SHALL consistently drive the summary highlight, detail content, detail actions, editor target, and refreshes without leaking stale information between items.

#### Scenario: Selection disappears after filtering
- **WHEN** active filters exclude the selected credential
- **THEN** the detail surface clears or reports that selection without displaying stale details and offers a path to restore or clear filters

#### Scenario: Selected credential is deleted
- **WHEN** the selected credential is deleted from its detail actions
- **THEN** its details and pending operations clear, the refreshed list no longer selects it, and deletion feedback is announced once

#### Scenario: Selected credential is edited
- **WHEN** the user saves changes from the selected credential’s editor
- **THEN** the same item remains selected when still present and its detail content reflects refreshed public data without exposing secrets

### Requirement: Consistent detail operation states
Detail copy, favorite, edit, delete, model-test, and TOTP operations SHALL retain stable action placement and independent pending and result feedback associated with the selected item.

#### Scenario: Selection changes during model testing
- **WHEN** a model test finishes after the user selects another credential
- **THEN** the result remains associated with its originating item and does not overwrite the newly selected item’s feedback

#### Scenario: Detail action fails
- **WHEN** a detail action rejects
- **THEN** inline or announced feedback near that action explains recovery and the rest of the selected public details remain readable

## MODIFIED Requirements

### Requirement: Full-width grouped detail region
The dedicated detail surface SHALL use its available width below the selected credential’s identity and actions, grouping related public content predictably without exposing secrets.

#### Scenario: Expand an API credential
- **WHEN** a user selects an API-key credential with a base URL, named keys, two models, notes, and tags
- **THEN** the detail surface shows a compact header above full-width Connection, API Keys, Models, and Notes/Tags groups

#### Scenario: Detail widths remain stable
- **WHEN** a user inspects long values in the detail surface at the app’s default dimensions
- **THEN** fields use the available detail region and do not squeeze against the detail-level action controls

### Requirement: Clear and consistent details disclosure
Credential summaries SHALL use a disclosure chevron and explicit Show details language; the detail surface SHALL provide Hide details or Back language as appropriate, and an eye or reveal icon SHALL NOT imply that public metadata discloses a secret.

#### Scenario: Toggle details from the disclosure control
- **WHEN** a user activates the credential summary’s disclosure control
- **THEN** the chevron and selected state match the open state and accessible activation text reads Show details or Hide details

#### Scenario: Keyboard use
- **WHEN** a keyboard user tabs through summary and detail controls
- **THEN** every disclosure, favorite, copy, test, back, edit, delete, and menu control has logical focus order, visible focus, descriptive label, and one activation outcome
