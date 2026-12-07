# editor-scroll-layout Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Scrollable editor body
The credential editor SHALL wrap its form in a scrollable container so long content does not overflow the window.

#### Scenario: Short form
- **WHEN** editor content fits within the viewport
- **THEN** no scrollbar is shown

#### Scenario: Long form
- **WHEN** editor content exceeds the viewport
- **THEN** the user can scroll to reach all fields

### Requirement: Conditional grouping clarity
Conditional editor fields SHALL be visually grouped so users can distinguish always-visible fields from context-specific ones.

#### Scenario: API key form
- **WHEN** category is API key
- **THEN** Base URL and Model appear in a visually distinct group

#### Scenario: Existing item activity/history
- **WHEN** editing an existing credential with history
- **THEN** Activity and History sections are visually separated from the main form

### Requirement: TOTP row layout
The TOTP row SHALL keep the secret field and algorithm picker usable without tight horizontal crowding.

#### Scenario: TOTP field interaction
- **WHEN** user interacts with the TOTP secret or algorithm picker
- **THEN** both controls remain legible and tappable without layout compression
