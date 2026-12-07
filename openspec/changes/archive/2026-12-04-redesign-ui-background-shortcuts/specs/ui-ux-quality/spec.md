# Spec Delta

## ADDED Requirements

### Requirement: Coherent credential workspace hierarchy
The app SHALL present one visually dominant Add action, prominent search, clearly labeled navigation and filters, scannable credential summaries, and a dedicated credential detail surface without exposing secrets in summaries.

#### Scenario: User scans an unlocked vault
- **WHEN** the credential workspace contains multiple credential types
- **THEN** search, filters, primary creation, item identity, type, and secondary metadata are visually distinct and secrets remain concealed

#### Scenario: User opens credential details
- **WHEN** the user selects a credential summary
- **THEN** the dedicated detail surface presents its public information and actions while search, filters, list position, and selection remain synchronized

#### Scenario: User leaves credential details
- **WHEN** the user closes a narrow-window detail pane or changes the selected credential in a wide layout
- **THEN** the workspace preserves its prior filters and list position and keyboard focus moves to a meaningful summary or detail control

### Requirement: Consistent shared visual system
Every view SHALL use shared semantic surface, foreground, accent, danger, border, spacing, typography, focus, elevation, and motion tokens in both light and dark themes rather than view-specific ad-hoc styling.

#### Scenario: User moves between primary views
- **WHEN** the user moves among unlock, workspace, editor, Settings, confirmation, and recovery views
- **THEN** equivalent controls and states retain consistent appearance, hierarchy, iconography, and interaction feedback

#### Scenario: User switches theme
- **WHEN** the user selects Light, Dark, or System appearance
- **THEN** all views update without restart and text, controls, status markers, and dialogs preserve required contrast

### Requirement: Section-based Settings navigation
Settings SHALL open to a list of labeled, described sections and provide explicit back navigation from each detail without dismissing Settings or losing previously persisted values.

#### Scenario: User opens a Settings section
- **WHEN** the user selects Appearance, Shortcut & Behavior, Security, Categories, Backups, or Recovery
- **THEN** the corresponding controls appear with a section heading, explanatory copy, and a Back control

#### Scenario: User returns from a Settings detail
- **WHEN** the user activates Back
- **THEN** the Settings section list reappears and previously saved settings retain their values

### Requirement: Responsive usable control density
Interactive controls SHALL remain visible and operable from the supported minimum window through large desktop sizes, with no horizontal page scrolling and no controls obscured by fixed regions.

#### Scenario: Small supported window
- **WHEN** the app is resized to its minimum supported width and height
- **THEN** navigation and forms reflow, long content scrolls, and every action remains reachable without horizontal page scrolling

#### Scenario: Dense credential details
- **WHEN** an item contains long labels, tags, notes, models, and multiple keys
- **THEN** content wraps or scrolls within its intended region and adjacent actions remain separated and usable

### Requirement: Dependable command-backed actions
Every visible user action SHALL invoke an available command or local behavior and report pending, success, unavailable, or failure state without claiming success before completion.

#### Scenario: Primary secret copy
- **WHEN** the user copies an item’s primary secret
- **THEN** the clipboard-safe copy operation succeeds, the configured clearing timer applies, and no secret value is returned to frontend state

#### Scenario: Command failure
- **WHEN** a command rejects or is unavailable
- **THEN** the initiating control recovers, an actionable error identifies the failed action, and stale success state is not displayed

### Requirement: Single-flight asynchronous actions
Save, delete, import, export, password change, connection test, and shortcut registration SHALL prevent duplicate submissions and provide immediate pending feedback while allowing safe cancellation where applicable.

#### Scenario: Repeated activation during a request
- **WHEN** the user activates an asynchronous action again before its first request finishes
- **THEN** no duplicate mutation or request is submitted and the pending state remains clear

#### Scenario: Request completes
- **WHEN** an asynchronous action succeeds or fails
- **THEN** its control leaves the pending state, refreshed data reflects the result, and feedback is announced without stealing focus

### Requirement: Full keyboard workflow
All primary workflows SHALL be completable with a keyboard, with logical focus order, visible focus, and restored focus after dialogs, sheets, and asynchronous refreshes.

#### Scenario: Create and edit by keyboard
- **WHEN** the user adds, edits, saves, or deletes a credential without a pointer
- **THEN** every required field and confirmation is reachable in visual order and focus returns to a meaningful invoking or surviving control
