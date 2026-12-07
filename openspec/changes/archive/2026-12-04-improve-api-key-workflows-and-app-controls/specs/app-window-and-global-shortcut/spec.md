# Spec Delta

## Purpose

Ensures KeyMan starts as a menu-bar-only app and gives users a dependable configurable shortcut for showing and hiding its single custom panel.

## ADDED Requirements

### Requirement: No unintended launch window
On first or subsequent launch, the app SHALL NOT present a blank or contentless window and SHALL keep its custom KeyMan panel hidden until the user explicitly opens it.

#### Scenario: First launch
- **WHEN** a user opens KeyMan for the first time with no prior window state
- **THEN** the menu-bar item is available and no blank application window remains on screen awaiting manual closure

#### Scenario: Relaunch after closing the panel
- **WHEN** a user quits and relaunches KeyMan after closing its panel
- **THEN** launch does not reopen the panel or create another visible content window

### Requirement: Single intentional panel surface
Status-item and shortcut activation SHALL operate on the same custom KeyMan panel rather than creating additional blank or duplicate windows.

#### Scenario: Alternate open methods
- **WHEN** a user alternates between the status item's Show/Hide action and the configured shortcut
- **THEN** each action shows or hides the same populated panel with the expected vault content

### Requirement: Global open and close shortcut
The configured shortcut SHALL show the panel when hidden and hide it when visible, both while another app is active and while KeyMan owns keyboard focus.

#### Scenario: Open from another app
- **WHEN** KeyMan is hidden and the user presses the configured shortcut while another app is active
- **THEN** KeyMan's panel becomes visible and available for interaction

#### Scenario: Close while KeyMan is focused
- **WHEN** the panel is visible and focused and the user presses the configured shortcut
- **THEN** the same panel hides without requiring the status item or close button

#### Scenario: Close with a sheet open
- **WHEN** Settings, the credential editor, or another app modal sheet is presented from the panel and the configured shortcut is pressed
- **THEN** the shortcut closes or dismisses the active KeyMan presentation without leaving a blank host window behind

#### Scenario: Ignore unrelated lock keys
- **WHEN** Caps Lock is enabled and all configured command keys are pressed
- **THEN** the shortcut still toggles once; unrelated extra command modifiers still prevent a match

### Requirement: Shortcut changes take effect immediately
Saving a newly recorded shortcut SHALL retire the old registration and make the new combination available without restarting KeyMan.

#### Scenario: Replace the default shortcut
- **WHEN** a user records and saves a new unused shortcut
- **THEN** the new shortcut toggles the panel immediately and the old shortcut no longer does

#### Scenario: Registration conflict
- **WHEN** macOS cannot register the requested global shortcut
- **THEN** the app retains a visible registration error identifying that the shortcut could not be activated and does not report it as successfully saved

### Requirement: Shortcut delivery and panel state remain synchronized
Every accepted shortcut event SHALL cause exactly one visibility transition and route through the same visibility state used by status-item and close actions.

#### Scenario: Repeated shortcut presses
- **WHEN** a user presses the configured shortcut twice while KeyMan is focused
- **THEN** the first press hides and the second press shows the panel, with no double-toggle from duplicate event delivery

#### Scenario: Shortcut after manual close
- **WHEN** the user closes the panel with its close control and then presses the configured shortcut
- **THEN** the panel opens normally and local shortcut handling is restored
