# credential-detail-experience Specification

## Purpose

Makes credential details coherent and easy to operate in a compact macOS utility by separating summary, grouped public information, actions, and accessible feedback.

## Requirements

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

### Requirement: Legible native detail typography
Public details SHALL use readable semantic text styles, adequate line spacing and contrast, and layout behavior that supports dynamic text resizing in light and dark modes.

#### Scenario: Read primary field values
- **WHEN** a user reads a model name, key reference, or base URL in a supported theme
- **THEN** values are visually stronger than their captions, remain readable, and are not presented in tiny low-contrast text

#### Scenario: Increase system text size
- **WHEN** a user increases the macOS text size
- **THEN** detail labels and values wrap or adapt without clipping or horizontal content overflow

### Requirement: Readable model-test controls and feedback
A single labeled test-key control SHALL apply to a credential’s model list, while every model SHALL retain an independent test action and stable result presentation.

#### Scenario: Test two models
- **WHEN** a credential has two models and a user runs tests for both
- **THEN** the shared test-key selection appears once above the list and each row keeps its own testing, success, or failure feedback

#### Scenario: Receive a long provider error summary
- **WHEN** a model test returns a multi-word safe error
- **THEN** the result appears in a readable feedback area without enlarging or replacing the test action in a layout-breaking way

#### Scenario: A test cannot run
- **WHEN** a model cannot be tested because its base URL or key is missing
- **THEN** the unavailable action and nearby explanation identify the required fix without looking enabled or losing text on dark backgrounds

### Requirement: Operable compact actions
Credential actions SHALL provide adequate hit areas, clear hover/pressed/disabled feedback, and action-specific outcomes without interfering with neighboring controls. In the single-row compact detail header, secondary actions (Edit, Delete) MAY condense to icon buttons with accessible labels and tooltips, and every control SHALL retain its minimum hit target.

#### Scenario: Copy one key
- **WHEN** a user activates a key row’s Copy control
- **THEN** the app copies only that key without toggling the card or causing adjacent layout movement

#### Scenario: Use dense action rows
- **WHEN** a user targets small icon controls beside fields, in a card summary, or in the compact detail header
- **THEN** each control has an expanded effective hit target, descriptive label or tooltip, and visible pressed/disabled affordance

### Requirement: Specific provider diagnostics without secret disclosure
A failed model test SHALL display the provider's exact structured error message when available, presented in the stable feedback row with stored credentials and credential excerpts removed.

#### Scenario: Provider supplies a structured reason
- **WHEN** a provider rejects a test with a JSON `error.message`, string `error`, `message`, or `detail` field
- **THEN** the app shows that specific diagnostic in place of a generic failure, without echoing credentials or raw response bodies

### Requirement: Stable and restrained detail transitions
Expansion, result updates, and loading feedback SHALL preserve content continuity, avoid abrupt jumps, and honor the user’s reduced-motion preference.

#### Scenario: Reduce motion
- **WHEN** the user has enabled macOS Reduce Motion
- **THEN** details and results change without nonessential animated movement or delayed control

### Requirement: Adaptive dedicated detail layout
Credential details SHALL appear beside the list in a wide master/detail layout and in a full-width pane with explicit Back navigation at narrower supported widths. The detail pane SHALL reserve at least 80% of its height for the scrollable detail content: its header SHALL be a single dense row combining identity (kind, title, account) with the primary actions (favorite, Edit, Delete), and the scrollable region SHALL be the pane's flexible remainder.

#### Scenario: Select an item in a wide window
- **WHEN** the user selects a credential with sufficient window width for both regions
- **THEN** the list and selected item’s detail surface remain visible together with a clear selected state

#### Scenario: Expand an API credential
- **WHEN** a user selects an API-key credential with a base URL, named keys, two models, notes, and tags
- **THEN** the detail surface shows a one-row compact header — kind, title, account inline with favorite, Edit, and Delete actions — above full-width Connection, API Keys, Models, and Notes/Tags groups, with the scrollable group region occupying at least 80% of the detail pane's height at the app's default window size

#### Scenario: Detail widths remain stable
- **WHEN** a user inspects long values in the detail surface at the app's default dimensions
- **THEN** fields use the available detail region and do not squeeze against the detail-level action controls

#### Scenario: Header does not crowd the content
- **WHEN** the user measures the vertical space at the default desktop window size
- **THEN** the detail header row and the workspace header together occupy no more than 20% of the window height, and the detail scroll region remains scrollable and visibly dominant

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
