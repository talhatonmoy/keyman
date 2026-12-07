# popover-focus-and-sizing Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Popover accepts keyboard focus on every open

The system SHALL make the popover's content window key and accept keyboard input on every open, regardless of whether another app was frontmost when the menu-bar icon was clicked. The system SHALL NOT use a global activation call that races window ordering.

#### Scenario: Text field accepts typing immediately after open from another app

- **WHEN** another application is frontmost and the user clicks the KeyMan menu-bar icon
- **THEN** the popover SHALL open and the search field (or other focused control) SHALL accept keyboard input without requiring a second click

#### Scenario: Repeated open and close remains responsive

- **WHEN** the user opens and closes the popover several times in succession
- **THEN** every open SHALL produce a popover that accepts keyboard input

### Requirement: Outside click closes the popover via standard transient behavior

The system SHALL close the popover when the user clicks outside it using the popover's built-in transient behavior, without a custom global mouse-down event monitor.

#### Scenario: Click outside closes popover

- **WHEN** the popover is open and the user clicks elsewhere on screen
- **THEN** the popover SHALL close

#### Scenario: No double-handling during show animation

- **WHEN** the user clicks the menu-bar icon to show the popover
- **THEN** the popover SHALL open and remain open (not open then immediately close due to a monitor race)

### Requirement: Popover size is consistent and single-sourced

The popover's content size SHALL match the hosted root view's frame exactly, and both SHALL be derived from a single shared size constant. The two SHALL NOT disagree.

#### Scenario: Host size matches content size

- **WHEN** the app is built and the popover is shown
- **THEN** the popover's `contentSize` SHALL equal the root view's frame width and height
- **AND** the popover SHALL be larger than the prior 480×560 default

### Requirement: Slow operations show a blocking overlay; fast operations do not

The system SHALL show a full-screen blocking busy overlay only for operations that are genuinely slow (vault create, vault unlock, backup export, backup import, and auto-backup when a backup folder is configured). Credential save/delete, settings toggles, secret copy, secret reveal, and base-URL/model copy SHALL NOT show the full-screen blocking overlay.

#### Scenario: Settings toggle does not block the UI

- **WHEN** the user changes an auto-lock or clipboard-clear setting
- **THEN** the change SHALL apply without showing the full-screen blocking overlay

#### Scenario: Credential save does not block the UI

- **WHEN** the user saves a credential and no auto-backup folder is configured
- **THEN** the save SHALL apply without showing the full-screen blocking overlay

#### Scenario: Auto-backup remains behind the overlay

- **WHEN** the user saves or deletes a credential and an auto-backup folder is configured
- **THEN** the full-screen blocking overlay MAY be shown for the auto-backup portion
