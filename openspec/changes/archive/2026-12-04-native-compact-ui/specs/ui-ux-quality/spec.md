# Spec Delta

## MODIFIED Requirements

### Requirement: Consistent shared visual system
Every view SHALL use shared semantic surface, foreground, accent, danger, border, spacing, typography, focus, elevation, and motion tokens in both light and dark themes rather than view-specific ad-hoc styling. The type and control system SHALL provide a compact native desktop tier: 13px base body text, 11px secondary text, control heights of approximately 32px, compact list rows of approximately 28px, and a reduced radius scale, applied consistently across all screens.

#### Scenario: User moves between primary views
- **WHEN** the user moves among unlock, workspace, editor, Settings, confirmation, and recovery views
- **THEN** equivalent controls and states retain consistent appearance, hierarchy, iconography, and interaction feedback at the compact native density

#### Scenario: User switches theme
- **WHEN** the user selects Light, Dark, or System appearance
- **THEN** all views update without restart and text, controls, status markers, and dialogs preserve required contrast in the compact tier

### Requirement: Section-based Settings navigation
Settings SHALL open as a full-window preferences view with a navigable list of labeled, described sections and a detail pane, without a modal backdrop, and provide explicit back or reselection behavior from each detail without losing previously persisted values.

#### Scenario: User opens a Settings section
- **WHEN** the user selects Appearance, Shortcut & Behavior, Security, Categories, Backups, or Recovery
- **THEN** the corresponding controls appear in the detail pane with a section heading and explanatory copy, and the section list remains visible or reachable without a modal overlay

#### Scenario: User returns from a Settings detail
- **WHEN** the user activates Back or selects another section
- **THEN** the previously saved settings retain their values and no modal dismissal is required

### Requirement: Responsive usable control density
Interactive controls SHALL remain visible and operable from the supported minimum window through large desktop sizes, with no horizontal page scrolling and no controls obscured by fixed regions. Controls SHALL be sized for pointer interaction at the compact native tier rather than touch-first dimensions.

#### Scenario: Small supported window
- **WHEN** the app is resized to its minimum supported width and height (approximately 640×440)
- **THEN** navigation and forms reflow, long content scrolls, and every action remains reachable without horizontal page scrolling

#### Scenario: Dense credential details
- **WHEN** an item contains long labels, tags, notes, models, and multiple keys
- **THEN** content wraps or scrolls within its intended region and adjacent actions remain separated and usable

### Requirement: Coherent credential workspace hierarchy
The app SHALL present one visually dominant Add action, prominent search, clearly labeled navigation and filters, scannable credential summaries, and a dedicated credential detail surface without exposing secrets in summaries, at a compact density appropriate to the window size.

#### Scenario: User scans an unlocked vault
- **WHEN** the credential workspace contains multiple credential types
- **THEN** search, filters, primary creation, item identity, type, and secondary metadata are visually distinct, list rows are compact, and secrets remain concealed

### Requirement: Dependable command-backed actions
Every visible user action SHALL invoke an available command or local behavior and report pending, success, unavailable, or failure state without claiming success before completion.

#### Scenario: Primary secret copy
- **WHEN** the user copies an item's primary secret
- **THEN** the clipboard-safe copy operation succeeds, the configured clearing timer applies, and no secret value is returned to frontend state
