# Spec Delta

## ADDED Requirements

### Requirement: Closing the window preserves background operation
Closing or hiding KeyMan’s main window SHALL leave the process and tray status item running, retain the current vault session subject to existing auto-lock rules, and allow the same window to reopen intact.

#### Scenario: Close an unlocked window
- **WHEN** the user activates the main window’s Close control
- **THEN** the window hides, the tray status item remains available, and KeyMan does not terminate or lock solely because the window closed

#### Scenario: Reopen after close
- **WHEN** the user invokes the tray or configured shortcut after closing the window
- **THEN** the same populated window returns with its current unlocked or locked screen and no duplicate window appears

### Requirement: Explicit quit terminates background operation
KeyMan SHALL terminate only through an explicit Quit command or platform quit behavior and SHALL distinguish Quit from window Close in user-facing labels and menus.

#### Scenario: Quit from tray
- **WHEN** the user selects Quit KeyMan from the tray menu
- **THEN** the process exits, global shortcuts unregister, and the tray status item disappears

#### Scenario: Quit from Settings
- **WHEN** the user selects Quit KeyMan in Settings
- **THEN** the app clearly identifies termination as distinct from Done or Close and exits without requiring another window

### Requirement: Active shortcut is durably represented
The shortcut shown in Settings SHALL be the active user-selected binding, or a visible fallback/error state when registration failed, and SHALL survive app relaunch independently of unlocked vault data.

#### Scenario: Relaunch with a custom shortcut
- **WHEN** the user has saved a valid custom shortcut and relaunches KeyMan while its main window stays hidden
- **THEN** the saved binding registers before user activation and Settings displays that binding

#### Scenario: Stored shortcut cannot register at launch
- **WHEN** the previously saved shortcut is unavailable on relaunch
- **THEN** the app keeps running, shows a registration warning when Settings opens, and offers a working fallback or re-recording path

### Requirement: Failed shortcut changes preserve the working binding
A shortcut change SHALL be atomic from the user’s perspective: registration errors SHALL leave the previous active binding and displayed preference intact.

#### Scenario: New shortcut conflicts
- **WHEN** registration of a newly recorded shortcut fails
- **THEN** the previous shortcut still toggles KeyMan, the saved preference is unchanged, and Settings shows a corrective error

#### Scenario: New shortcut succeeds
- **WHEN** registration of a newly recorded shortcut succeeds
- **THEN** the new binding immediately becomes the only saved toggle binding and the old binding no longer toggles KeyMan

### Requirement: Shortcut recorder validates intentional safe chords
Recording SHALL require a supported non-modifier key, reject reserved platform quit chords, ignore pure modifier or lock-key presses, and provide a clear way to cancel recording without changing the active binding.

#### Scenario: Record Control Q on a supported platform
- **WHEN** the user records Ctrl+Q where that chord is available and permitted
- **THEN** Settings displays the normalized binding and it immediately toggles KeyMan globally

#### Scenario: Reject Command Q on macOS
- **WHEN** the user attempts to record the platform-reserved Cmd+Q chord on macOS
- **THEN** the app explains that Quit is reserved and retains the previous binding

#### Scenario: Cancel recording
- **WHEN** the user cancels shortcut recording or presses Escape
- **THEN** recording ends and the active and displayed shortcuts remain unchanged

## MODIFIED Requirements

### Requirement: Global open and close shortcut
The configured shortcut SHALL show the panel when hidden and hide it when visible, both while another app is active and while KeyMan owns keyboard focus. Hiding SHALL preserve background operation and existing session state.

#### Scenario: Open from another app
- **WHEN** KeyMan is hidden and the user presses the configured shortcut while another app is active
- **THEN** KeyMan's panel becomes visible and available for interaction

#### Scenario: Close while KeyMan is focused
- **WHEN** the panel is visible and focused and the user presses the configured shortcut
- **THEN** the same panel hides without terminating KeyMan or requiring the status item or close button

#### Scenario: Close with a sheet open
- **WHEN** Settings, the credential editor, or another app modal sheet is presented from the panel and the configured shortcut is pressed
- **THEN** the shortcut closes or dismisses the active KeyMan presentation without leaving a blank host window behind

#### Scenario: Ignore unrelated lock keys
- **WHEN** Caps Lock is enabled and all configured command keys are pressed
- **THEN** the shortcut still toggles once; unrelated extra command modifiers still prevent a match

### Requirement: Shortcut changes take effect immediately
Saving a newly recorded shortcut SHALL retire the old registration only after the new registration succeeds and make the new combination available without restarting KeyMan.

#### Scenario: Replace the default shortcut
- **WHEN** a user records and saves a new unused shortcut
- **THEN** the new shortcut toggles the panel immediately, the old shortcut no longer does, and the displayed active binding updates

#### Scenario: Registration conflict
- **WHEN** macOS cannot register the requested global shortcut
- **THEN** the app retains the previous active registration, its saved preference, and a visible error identifying that the new shortcut could not be activated
