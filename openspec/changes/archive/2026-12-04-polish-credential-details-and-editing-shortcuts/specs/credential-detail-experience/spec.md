# Spec Delta

## Purpose

Makes credential details coherent and easy to operate in a compact macOS utility by separating summary, grouped public information, actions, and accessible feedback.

## ADDED Requirements

### Requirement: Full-width grouped detail region
Expanded details SHALL use the card width below its summary, rather than being confined to the summary text column, and SHALL group related content predictably.

#### Scenario: Expand an API credential
- **WHEN** a user expands an API-key card with a base URL, named keys, two models, notes, and tags
- **THEN** the card summary remains compact above full-width Connection, API Keys, Models, and Notes/Tags groups

#### Scenario: Detail widths remain stable
- **WHEN** a user inspects long values in expanded details at the app’s default dimensions
- **THEN** fields use the available detail region and do not squeeze against the card-level action controls

### Requirement: Clear and consistent details disclosure
API-key details SHALL use a disclosure chevron and explicit expand/collapse language; an eye or reveal icon SHALL NOT imply that public metadata discloses a secret.

#### Scenario: Toggle details from the disclosure control
- **WHEN** a user activates the chevron button on an API-key card
- **THEN** the chevron rotates to match the expanded state and accessible activation text reads Show details or Hide details

#### Scenario: Keyboard use
- **WHEN** a keyboard user tabs through credential controls
- **THEN** every disclosure, favorite, copy, test, and menu control has a logical focus order, visible focus state, descriptive label, and one activation outcome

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
Credential actions SHALL provide adequate hit areas, clear hover/pressed/disabled feedback, and action-specific outcomes without interfering with neighboring controls.

#### Scenario: Copy one key
- **WHEN** a user activates a key row’s Copy control
- **THEN** the app copies only that key without toggling the card or causing adjacent layout movement

#### Scenario: Use dense action rows
- **WHEN** a user targets small icon controls beside fields or in a card summary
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
