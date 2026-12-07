# credential-editing-keyboard-input Specification

## Purpose

Restores predictable macOS keyboard editing throughout credential, note, and settings inputs while preventing application shortcuts and card gestures from stealing text-selection actions.

## Requirements

### Requirement: Standard text editing shortcuts
The app SHALL provide working macOS Copy, Cut, Paste, and Select All commands through the application’s normal menu and first-responder routing, including accessory/panel-based UI.

#### Scenario: Paste into an API-key editor
- **WHEN** an API-key input has keyboard focus and a user presses Command-V with text on the clipboard
- **THEN** that input receives the clipboard text and no card or panel shortcut intercepts the command

#### Scenario: Copy from a note editor
- **WHEN** a user selects text in a note and presses Command-C
- **THEN** the selected text is copied and the selected text remains in the note

#### Scenario: Cut and select all
- **WHEN** a user selects editable text and presses Command-X, or focuses a field and presses Command-A
- **THEN** the field performs the standard cut or select-all action

#### Scenario: Menu availability
- **WHEN** KeyMan is focused with a text input active
- **THEN** the application offers standard Edit commands with their familiar key equivalents, operating on the current responder

### Requirement: Field focus works in the custom panel
Tapping or keyboard-navigating to input fields SHALL establish and retain first-responder focus long enough for typing, selection, and editing commands.

#### Scenario: Edit a secure API-key field
- **WHEN** a user taps a new API-key secure field and begins typing or pasting
- **THEN** the field becomes the first responder, shows the insertion point, and accepts input without the window losing key status

#### Scenario: Edit from Settings
- **WHEN** a user enters a settings or credential sheet and focuses a field
- **THEN** host-panel focus and application-specific shortcuts do not steal the insertion point or disable system commands

### Requirement: Text selection does not toggle card details
Credential card navigation SHALL NOT activate when a user selects text or uses a field-specific copy action.

#### Scenario: Copy a long model name with the keyboard
- **WHEN** a user selects a portion of a model name or URL and copies it using Command-C or the context menu
- **THEN** the selection is copied without expanding, collapsing, or scrolling the credential card

#### Scenario: Select a note preview
- **WHEN** a user drags to select text within a credential card
- **THEN** the drag is interpreted as text selection rather than a click on the card background

### Requirement: Discoverable app-specific copy shortcuts
Shortcut-based credential copying SHALL operate at the intended credential and SHALL NOT intercept unrelated system-edit commands or text-field input.

#### Scenario: View copy actions
- **WHEN** a user views a key, note, or other copyable field
- **THEN** applicable keyboard shortcuts are discoverable in a visible label, tooltip, or documented shortcut help

#### Scenario: Quick copy from the list
- **WHEN** the list—not a text editor or sheet—has focus and the user invokes a documented item shortcut
- **THEN** the intended item is copied with non-secret display, actionable success/error feedback, and the existing secret clipboard behavior

#### Scenario: Cursor in an input
- **WHEN** a user types in any editable field with numeric key equivalents previously used for item copying
- **THEN** those shortcuts do not copy background credentials or change clipboard content unless text has no input focus
