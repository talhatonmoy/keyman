# lifecycle-screen-presentation Specification

## Purpose

Vault lifecycle screens (create vault, unlock, recovery-phrase input) present credential access as focused, single-column task forms without marketing art, so the user moves from window to vault as quickly as possible.

## Requirements

### Requirement: Lifecycle screens present as functional task forms
The vault creation, unlock, and recovery-phrase input screens SHALL render a single compact form containing only the task heading, the fields and controls needed for the task, and functional feedback (hints, errors). These screens SHALL NOT render brand art panels, multi-column story layouts, hero headlines, eyebrow labels, marketing reinsurance copy, or gradient/glow decorative effects.

#### Scenario: First launch shows a creation form, not a brand panel
- **WHEN** the user opens KeyMan on a machine with no existing vault
- **THEN** the screen shows a compact create form (title, password fields, creation action) without a brand art column, hero headline, or reassurance row

#### Scenario: Unlock shows a compact form
- **WHEN** the user opens KeyMan with an existing vault
- **THEN** the screen shows a compact unlock form and every visible text element is functional (title, field label, hint, error, or action)

#### Scenario: Recovery input shows a compact form
- **WHEN** the user is entering a recovery phrase to restore access
- **THEN** the screen shows a compact input form for the phrase without marketing decoration

### Requirement: Lifecycle screen copy is functional
Lifecycle screens SHALL use plain task headings and SHALL NOT contain slogans, eyebrow labels, or multi-line explanatory copy that does not help the user complete the task. Field-level hints and error messages SHALL remain.

#### Scenario: Headline names the task
- **WHEN** the user views the unlock screen
- **THEN** the heading is a plain task name (such as "Unlock KeyMan") and no slogan text appears on the screen

#### Scenario: Hints still help
- **WHEN** the user hovers or tabs to a lifecycle field with helper text
- **THEN** the helper text remains and reads functionally (e.g., what to enter or what happens)
