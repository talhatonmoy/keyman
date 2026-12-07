# credential-detail-experience Delta

## MODIFIED Requirements

### Requirement: Adaptive dedicated detail layout

Credential details SHALL appear beside the list in a wide master/detail layout and in a full-width pane with explicit Back navigation at narrower supported widths. The detail pane SHALL reserve at least 80% of its height for the scrollable detail content: its header SHALL be a single dense row combining identity (kind, title, account) with the primary actions (favorite, Edit, Delete), and the scrollable region SHALL be the pane's flexible remainder.

#### Scenario: Select an item in a wide window

- **WHEN** the user selects a credential with sufficient window width for both regions
- **THEN** the list and selected item's detail surface remain visible together with a clear selected state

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
- **THEN** the detail region explains how to select or add an item rather than displaying another credential's data

## MODIFIED Requirements

### Requirement: Operable compact actions

Credential actions SHALL provide adequate hit areas, clear hover/pressed/disabled feedback, and action-specific outcomes without interfering with neighboring controls. In the single-row compact detail header, secondary actions (Edit, Delete) MAY condense to icon buttons with accessible labels and tooltips, and every control SHALL retain its minimum hit target.

#### Scenario: Copy one key

- **WHEN** a user activates a key row's Copy control
- **THEN** the app copies only that key without toggling the card or causing adjacent layout movement

#### Scenario: Use dense action rows

- **WHEN** a user targets small icon controls beside fields, in a card summary, or in the compact detail header
- **THEN** each control has an expanded effective hit target, descriptive label or tooltip, and visible pressed/disabled affordance
