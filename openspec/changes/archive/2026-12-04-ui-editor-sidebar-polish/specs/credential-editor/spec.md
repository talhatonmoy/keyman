# credential-editor Delta

## MODIFIED Requirements

### Requirement: Explicit close button
The editor SHALL provide an explicit ✕ close button in its header that dismisses the editor without saving. The close button SHALL live in a persistent (sticky) header region that remains visible while the form body scrolls, alongside the editor title ("Edit credential" / "New credential").

#### Scenario: Close with ✕
- **WHEN** the user clicks the ✕ button in the editor header
- **THEN** the editor dismisses and no item is created or modified

#### Scenario: Close guards unsaved changes
- **WHEN** the user activates the ✕ close button while the editor has unsaved changes
- **THEN** the unsaved-changes confirmation dialog is shown before the editor dismisses

#### Scenario: Close affordance stays reachable
- **WHEN** the user scrolls anywhere within the editor form body
- **THEN** the ✕ close button and the editor title remain visible in the sticky header

## ADDED Requirements

### Requirement: Grouped sections with persistent action footer
The editor SHALL organize its fields into visually grouped sections (Item, Models, API Keys, TOTP, Notes & Tags) with consistent section rhythm, and SHALL present its action row (Save credential as the single primary action; Cancel subordinate) in a persistent footer region that remains visible while the form body scrolls.

#### Scenario: Persistent save affordance
- **WHEN** the user scrolls within the editor sheet
- **THEN** the Save credential button remains visible and operable in the footer without scrolling to the bottom of the form

#### Scenario: Save behavior unchanged
- **WHEN** the user activates Save
- **THEN** all existing validation, duplicate-resolution, and data-preservation semantics apply exactly as before this change
