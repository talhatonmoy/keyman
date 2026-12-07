# opening-screen-interaction Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Sort control clarity
The main vault header sort control SHALL present the current sort order as visible text and SHALL allow activation by tapping anywhere on the control, not only a small icon.

#### Scenario: Current sort is visible
- **WHEN** user views the main vault screen
- **THEN** the sort control shows the active sort label instead of a static "Sort" label

#### Scenario: Whole control is tappable
- **WHEN** user clicks the sort control area
- **THEN** the sort menu opens

### Requirement: Scrollbar visibility on long lists
The credential list SHALL show vertical scroll indicators automatically when content overflows the visible area.

#### Scenario: Short list
- **WHEN** the credential list fits within the window
- **THEN** no scrollbar is shown

#### Scenario: Long list
- **WHEN** the credential list exceeds the visible area
- **THEN** a vertical scrollbar appears and the user can scroll

### Requirement: Row action discoverability
Credential row action buttons SHALL expose accessible labels/tooltips so icon-only controls are discoverable without memorization.

#### Scenario: Hover reveals intent
- **WHEN** user hovers over a row action icon
- **THEN** a tooltip describes the action

#### Scenario: Screen reader announces action
- **WHEN** a screen reader focuses a row action button
- **THEN** the button is announced with its accessibility label

### Requirement: Empty state guidance
The empty state SHALL include the primary keyboard shortcut for adding a credential so first-time users have an obvious next step.

#### Scenario: Empty vault
- **WHEN** the vault contains no credentials
- **THEN** the empty state subtitle mentions ⌘N as the add shortcut

### Requirement: Header icon shortcut hints
Header icon-only buttons SHALL expose their keyboard shortcut in tooltips or adjacent hint text.

#### Scenario: Settings icon tooltip
- **WHEN** user hovers over the Settings icon
- **THEN** the tooltip mentions the available shortcut if one exists
