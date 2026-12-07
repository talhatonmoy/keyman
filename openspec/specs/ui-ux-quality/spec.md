# ui-ux-quality Specification

## Purpose

App-wide UI/UX quality standards for the KeyMan web frontend: accessible dialogs and feedback, modal focus management, motion and icon consistency, contrast and form-validation behavior, and empty states — applied across all views without changing existing view behaviors.

## Requirements

### Requirement: In-app confirmation for destructive and ambiguous actions
The system SHALL use themed in-app dialogs instead of native browser `confirm()` for destructive actions (credential delete) and ambiguous save outcomes (duplicate merge/add-anyway). Confirmation dialogs SHALL state the consequence, use destructive styling for the destructive action, and offer a clear cancel path.

#### Scenario: Delete a credential
- **WHEN** the user activates Delete on a credential and confirms in the dialog
- **THEN** the credential is deleted and a "Deleted" feedback toast appears

#### Scenario: Cancel delete
- **WHEN** the user activates Delete and then presses Cancel (or Escape) in the dialog
- **THEN** the credential remains and no deletion occurs

#### Scenario: Duplicate credential on save
- **WHEN** saving would create a duplicate name/account and the user chooses Merge or Add as new item
- **THEN** the corresponding resolution is applied without a native browser confirm dialog

### Requirement: Accessible transient feedback
Transient success/error feedback SHALL render as an in-app toast or inline message with `role="status"` (success) or `role="alert"` (error), SHALL NOT steal keyboard focus, SHALL auto-dismiss within 2.5–5 s, and error messages SHALL include a recovery path or next step.

#### Scenario: Copy action succeeds
- **WHEN** the user copies a key or secret
- **THEN** a status toast announces the copy and dismisses automatically without moving focus

#### Scenario: Unlock fails
- **WHEN** the master password does not open the vault
- **THEN** an inline error appears near the password field stating the problem and how to recover (use the recovery phrase)

### Requirement: Modal focus management in sheets
Editor and settings sheets SHALL trap keyboard focus inside the sheet while open, SHALL close on Escape when there are no unsaved changes, SHALL guard against unsaved-change loss with a confirmation when dirty, SHALL place initial focus on the first input, and SHALL restore focus to the invoking control on close.

#### Scenario: Open editor
- **WHEN** the user opens the credential editor
- **THEN** focus moves to the first field of the sheet and Tab cycles only within the sheet

#### Scenario: Escape with unsaved changes
- **WHEN** the user presses Escape after modifying fields
- **THEN** a discard-changes confirmation appears before the sheet closes

#### Scenario: Escape with no changes
- **WHEN** the user presses Escape in a freshly opened settings sheet
- **THEN** the sheet closes immediately and focus returns to the Settings button

### Requirement: Motion respects reduced-motion and timing limits
All micro-interactions SHALL complete within 150–300 ms using transform/opacity only, and SHALL be disabled or shortened when the OS reports `prefers-reduced-motion`.

#### Scenario: Card disclosure animation
- **WHEN** a credential card expands and the user has reduced motion enabled
- **THEN** the detail region appears without animation

### Requirement: Icon and glyph consistency
The system SHALL use a single inline-SVG icon set (stroke-consistent, tinted with the foreground color) for favorite, disclosure chevron, concealed-key indicator, and all icon-only buttons; emoji or text glyphs SHALL NOT serve as icons, and icon-only controls SHALL carry an accessible label.

#### Scenario: Icon-only control
- **WHEN** a remove-row icon button renders in the editor
- **THEN** it exposes an accessible label and is at least 44×44 px including padding

### Requirement: Contrast and focus visibility in both themes
All interactive elements SHALL show a visible focus indicator (2 px accent ring), all text SHALL meet 4.5:1 contrast (3:1 for large text and glyphs) in both light and dark themes, and status SHALL NOT be conveyed by color alone (test success/failure includes a glyph and text). The light-native theme SHALL be the design anchor: selection, focus, and primary actions use the single muted teal accent, and status colors remain distinct from it in the light theme.

#### Scenario: Keyboard navigation in light and dark themes
- **WHEN** the user tabs through the toolbar, filter bar, and an expanded card
- **THEN** every focused control shows a visible ring in both themes

#### Scenario: Model test fails
- **WHEN** a model test returns an error
- **THEN** the failure shows both a distinct color and a text/icon marker

#### Scenario: Accent is reserved for interaction in light theme
- **WHEN** the user views the light theme workspace
- **THEN** the teal accent appears only on selected credentials, focused controls, and the single primary action, not as a decorative wash

### Requirement: Spacing, typography, and numeric readability
The UI SHALL use a consistent spacing scale (4/8/12/16/24/32 px), a macOS-native system font stack (no network fonts), a 13px base body size with 1.45 line-height, type hierarchy expressed through weight and size steps (not decorative styles), and tabular numerals for TOTP codes, countdowns, and counters.

#### Scenario: TOTP countdown
- **WHEN** the TOTP remaining-seconds indicator ticks each second
- **THEN** its digits do not shift the surrounding layout

#### Scenario: Fonts load from the system
- **WHEN** the app renders in the development runtime
- **THEN** no network font request is made and text renders in the macOS system font stack

### Requirement: Form validation UX on setup, unlock, and editor forms
Forms SHALL validate on blur and on submit, show errors below the related field, mark required fields, auto-focus the first invalid field on failed submit, provide show/hide toggles on password inputs, and use appropriate autocomplete attributes.

#### Scenario: Mismatched confirmation password
- **WHEN** the confirm-password field blurs with a non-matching value
- **THEN** an inline "Passwords do not match" error appears below the field

#### Scenario: Editor submit without a name
- **WHEN** the user saves a credential with an empty name
- **THEN** the name field shows an inline error and receives focus

### Requirement: Actionable empty states
The empty vault state SHALL explain the situation and offer the primary action (add the first credential), and the filtered-empty state SHALL offer clearing the active filters.

#### Scenario: Empty vault
- **WHEN** the vault has no credentials
- **THEN** the list shows a message with an "Add your first credential" action

#### Scenario: Filters match nothing
- **WHEN** search or filters exclude every credential
- **THEN** the list shows a "No credentials match" message with a clear-filters action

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

#### Scenario: User opens credential details
- **WHEN** the user selects a credential summary
- **THEN** the dedicated detail surface presents its public information and actions while search, filters, list position, and selection remain synchronized

#### Scenario: User leaves credential details
- **WHEN** the user closes a narrow-window detail pane or changes the selected credential in a wide layout
- **THEN** the workspace preserves its prior filters and list position and keyboard focus moves to a meaningful summary or detail control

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
