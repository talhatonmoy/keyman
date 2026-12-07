# credential-public-details Specification

## Purpose

Provides predictable whole-card access to non-secret credential information while keeping explicit actions independent and preventing accidental API-key disclosure.

## Requirements

### Requirement: Whole-card public details navigation
Activating any non-interactive area of a credential card SHALL toggle that card's public details, with equivalent keyboard accessibility and a clear expanded/collapsed state.

#### Scenario: Click provider title
- **WHEN** a user clicks the title area of a collapsed API-key card
- **THEN** that card expands to show public details and no API-key secret is loaded for display

#### Scenario: Click card background
- **WHEN** a user clicks empty card space outside explicit controls
- **THEN** the same public-details toggle occurs

#### Scenario: Navigate another credential type
- **WHEN** a user activates the non-interactive area of a password or note card
- **THEN** its public details open without implicitly revealing a stored password or other protected secret

#### Scenario: Keyboard activation
- **WHEN** the card's details control has keyboard focus and the user activates it
- **THEN** public details toggle and assistive technology receives the updated expanded state

### Requirement: Independent explicit card controls
Favorite, copy, edit/delete menu, key selection, model-test, URL, and field-copy controls SHALL perform only their own actions and SHALL NOT also toggle card details.

#### Scenario: Favorite a credential
- **WHEN** a user clicks the favorite control on a collapsed card
- **THEN** favorite state changes and the card remains collapsed

#### Scenario: Test a model
- **WHEN** a user activates Test Model beside a model in expanded details
- **THEN** only that test action starts and the card remains expanded

#### Scenario: Use the overflow menu
- **WHEN** a user opens the menu and chooses Edit
- **THEN** the editor opens without an additional background click changing details state

### Requirement: API-key values never appear in public details
Public details SHALL render API-key metadata and fixed concealed-value indicators only; actual key values SHALL NOT appear as text, selectable content, accessibility values, or reveal-state content.

#### Scenario: Use the details eye action
- **WHEN** a user activates the eye/details action on an API-key card
- **THEN** metadata expands while every API-key value remains concealed

#### Scenario: Expand an already revealed legacy card state
- **WHEN** public details are presented under the new behavior
- **THEN** legacy per-item API-key reveal state is neither used nor rendered in that view

#### Scenario: Copy while details are open
- **WHEN** a user copies any key from expanded details
- **THEN** the clipboard receives the key but all key values remain visually and accessibly concealed

### Requirement: Public API-key metadata
Expanded API-key details SHALL show available key references or positional labels, base URL, models, notes, tags, and update information, together with relevant explicit copy and model-test controls.

#### Scenario: Named and unnamed keys are displayed
- **WHEN** a credential has a key named "Production" and a second unnamed key
- **THEN** public details identify them as "Production" and a positional label such as "Key 2", each with its own copy action

#### Scenario: Missing optional metadata
- **WHEN** optional notes, tags, models, or base URL are absent
- **THEN** remaining public details render without blank secret-like values or exposing internal storage identifiers

### Requirement: Single expanded credential
Opening one credential's public details SHALL collapse any previously expanded credential so the list has at most one expanded card.

#### Scenario: Open a second card
- **WHEN** card A is expanded and the user activates card B's public-details area
- **THEN** card A collapses and card B expands without transferring transient state between them
