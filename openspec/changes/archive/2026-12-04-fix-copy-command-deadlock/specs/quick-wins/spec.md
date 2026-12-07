# Spec Delta

## MODIFIED Requirements

### Requirement: Keyboard shortcuts copy visible item secrets
The system SHALL register local keyboard shortcuts ⌘1 through ⌘9 that copy the secret of the Nth visible credential item in the current filtered list. The shortcuts SHALL only be active when the popover is visible and the main vault view is displayed. Pressing a shortcut when fewer than N items are visible SHALL be a no-op. Secret-copy operations SHALL resolve clipboard-clear settings and secret material under a single vault-state lock scope and SHALL NOT deadlock or freeze the application while doing so.

#### Scenario: ⌘1 copies the first visible item's secret
- **WHEN** the popover is visible with at least one item and the user presses ⌘1
- **THEN** the first item's secret SHALL be copied to the clipboard with the configured auto-clear timer

#### Scenario: ⌘5 does nothing when only 3 items are visible
- **WHEN** the user presses ⌘5 while only 3 items are visible
- **THEN** nothing is copied and no error is shown

#### Scenario: Shortcuts do not fire when editor sheet is open
- **WHEN** the credential editor sheet is open and the user presses ⌘1
- **THEN** no secret is copied while the editor intercepts keyboard input

#### Scenario: Copy does not freeze the app
- **WHEN** the user triggers any secret-copy action (keyboard shortcut, detail action, or command invocation)
- **THEN** the operation completes and the application remains responsive
