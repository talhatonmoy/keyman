# Spec Delta

## Purpose

App-wide UI/UX quality standards for the KeyMan web frontend: accessible dialogs and feedback, modal focus management, motion and icon consistency, contrast and form-validation behavior, and empty states — applied across all views without changing existing view behaviors.

## ADDED Requirements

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
All interactive elements SHALL show a visible focus indicator (2 px accent ring), all text SHALL meet 4.5:1 contrast (3:1 for large text and glyphs) in both light and dark themes, and status SHALL NOT be conveyed by color alone (test success/failure includes a glyph and text).

#### Scenario: Keyboard navigation in light and dark themes
- **WHEN** the user tabs through the toolbar, filter bar, and an expanded card
- **THEN** every focused control shows a visible ring in both themes

#### Scenario: Model test fails
- **WHEN** a model test returns an error
- **THEN** the failure shows both a distinct color and a text/icon marker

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

### Requirement: Spacing, typography, and numeric readability
The UI SHALL use a consistent spacing scale (4/8/12/16/24/32 px), a base body size of at least 14px with 1.5 line-height, and tabular numerals for TOTP codes, countdowns, and counters.

#### Scenario: TOTP countdown
- **WHEN** the TOTP remaining-seconds indicator ticks each second
- **THEN** its digits do not shift the surrounding layout
