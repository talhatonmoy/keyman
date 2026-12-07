# settings-navigation Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Settings list descriptions
The Settings list SHALL show a one-line description under each row title so users can understand the section contents before opening it.

#### Scenario: User scans settings list
- **WHEN** user opens Settings
- **THEN** each row shows title plus descriptive subtitle

### Requirement: Settings back navigation
Settings detail views SHALL provide an explicit back control that returns to the settings list without dismissing the sheet.

#### Scenario: Navigate into a section
- **WHEN** user opens a settings section
- **THEN** a back button is available to return to the list

#### Scenario: Back preserves sheet
- **WHEN** user taps back in a settings detail
- **THEN** the Settings sheet remains open on the list view

### Requirement: Settings content never clips
Settings SHALL use scrollable detail content and flexible sizing so no controls are hidden by a fixed window height.

#### Scenario: Tall section content
- **WHEN** a settings section has many controls
- **THEN** the detail view scrolls internally instead of clipping

#### Scenario: Window sizing
- **WHEN** Settings opens
- **THEN** the sheet width/height adapt to content within reasonable min/max bounds
