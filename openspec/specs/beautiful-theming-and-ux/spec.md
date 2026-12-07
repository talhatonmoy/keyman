# beautiful-theming-and-ux Specification

## Purpose

TBD — the originating change did not author a purpose statement for this capability.

## Requirements

### Requirement: Floating panel replaces transient popover as the main container

The system SHALL replace the NSPopover with an NSPanel as the primary window container. The panel SHALL stay open when the user clicks outside it (does not close on deactivation). The panel SHALL include a standard macOS title bar with traffic-light close, minimize, and zoom buttons. The panel SHALL be toggled by clicking the menu bar icon or pressing the global hotkey ⌘⇧K.

#### Scenario: Panel stays open when clicking another application

- **WHEN** the user opens KeyMan, then clicks into another application
- **THEN** the KeyMan panel SHALL remain visible (it does not close)

#### Scenario: Panel can be closed with the close button

- **WHEN** the user clicks the red traffic-light close button
- **THEN** the panel SHALL close and the menu bar icon SHALL remain in the menu bar

#### Scenario: Menu bar icon toggles the panel

- **WHEN** the user clicks the KeyMan menu bar icon while the panel is hidden
- **THEN** the panel SHALL show at its last known position (or near the menu bar if first launch)

#### Scenario: Global hotkey ⌘⇧K toggles the panel

- **WHEN** the user presses ⌘⇧K while another app is frontmost
- **THEN** the panel SHALL show (or hide if already shown) without stealing focus from the active app

---

### Requirement: Status-bar menu provides Lock and Quit

The menu bar icon SHALL show an NSMenu on right-click (or ⌘-click) with: "Show/Hide KeyMan", separator, "Lock Vault", "Quit KeyMan". Regular left-click SHALL toggle the panel.

#### Scenario: Right-click shows menu with Lock and Quit

- **WHEN** the user right-clicks the menu bar icon
- **THEN** a menu SHALL appear with "Show/Hide KeyMan", "Lock Vault", and "Quit KeyMan"

#### Scenario: Lock from menu locks the vault

- **WHEN** the user selects "Lock Vault" from the menu
- **THEN** the vault SHALL lock and the panel SHALL transition to the unlock screen

#### Scenario: Quit from menu terminates the app

- **WHEN** the user selects "Quit KeyMan" from the menu (or presses ⌘Q)
- **THEN** the app SHALL terminate and the menu bar icon SHALL disappear

---

### Requirement: Light, Dark, and System-auto themes with semantic tokens

The system SHALL support three theme modes: Light, Dark, and System (follows the macOS appearance setting). Color values SHALL use semantic tokens that resolve to different hex values per theme. A manual override SHALL be available in Settings. The theme SHALL apply instantly without restart. The Light theme SHALL be the primary, default presentation: a light-native surface (white / near-white backgrounds, hairline borders, quiet muted-toned accent) that lets credential data be the dominant content. The Dark theme SHALL remain a supported secondary option. Neither theme SHALL rely on decorative gradients, hero glows, or heavy layered elevation for visual interest; separation SHALL come from borders, whitespace, and type contrast.

#### Scenario: System mode follows macOS appearance

- **WHEN** `themeMode` is set to `.system` and the user switches macOS appearance from Light to Dark
- **THEN** the app SHALL follow without requiring a restart

#### Scenario: Manual override forces Light theme

- **WHEN** the user selects "Light" in Settings
- **THEN** the app SHALL display in light colors regardless of the macOS appearance setting

#### Scenario: Manual override forces Dark theme

- **WHEN** the user selects "Dark" in Settings
- **THEN** the app SHALL display in dark colors regardless of the macOS appearance setting

#### Scenario: Light theme meets WCAG contrast

- **WHEN** the light theme is active
- **THEN** all primary text SHALL have ≥4.5:1 contrast against its background surface

#### Scenario: First launch presents the light-native theme
- **WHEN** a user launches KeyMan for the first time with no stored theme preference
- **THEN** the app renders in the light-native theme as the default

#### Scenario: No decorative gradient or hero surface
- **WHEN** the user views any screen in either theme
- **THEN** the surface is separated by borders, whitespace, and type rather than decorative gradients, glows, or brand-art panels

---

### Requirement: Window position is remembered between opens

The system SHALL save the panel's screen position when the user moves or closes it. On the next open, the panel SHALL appear at the saved position. If the saved position would place the panel offscreen, the system SHALL fall back to a position near the menu bar icon.

#### Scenario: Panel opens at last saved position

- **WHEN** the user moves the panel to a new position, closes it, then reopens it
- **THEN** the panel SHALL appear at the position it was moved to

#### Scenario: Saved position is validated against visible screens

- **WHEN** the panel's last saved position is on a now-disconnected display
- **THEN** the panel SHALL appear near the menu bar icon

---

### Requirement: Quit affordance exists in multiple locations

The system SHALL provide the ability to quit KeyMan from: the status-bar menu ("Quit KeyMan"), the keyboard shortcut ⌘Q, and a "Quit" button inside the Settings view.

#### Scenario: ⌘Q quits the app

- **WHEN** the panel is key and the user presses ⌘Q
- **THEN** the app SHALL terminate

#### Scenario: Quit button in Settings terminates the app

- **WHEN** the user is in the Settings view and clicks "Quit"
- **THEN** the app SHALL terminate

---

### Requirement: Visual spacing follows a consistent 8px grid

The system SHALL use a set of spacing constants (4, 8, 12, 16, 24, 32 px) instead of arbitrary hardcoded values. Section padding, row padding, inter-item gaps, and header margins SHALL use these constants consistently.

#### Scenario: Row padding uses consistent spacing token

- **WHEN** a credential row is rendered
- **THEN** its internal padding SHALL be `spacing_md` (16px) on all sides

#### Scenario: Section gaps are consistent

- **WHEN** two sections (e.g., search bar and credential list) are adjacent
- **THEN** the gap between them SHALL be `spacing_lg` (24px)

---

### Requirement: Empty states are visually improved

The system SHALL display a centered empty-state illustration with a descriptive message when the credential list is empty. The illustration SHALL use a large system symbol with themed colors.

#### Scenario: Empty category shows themed illustration

- **WHEN** a category is empty and the user has not typed a search query
- **THEN** a centered illustration SHALL appear with a message appropriate to the category

#### Scenario: Search with no results shows clear message

- **WHEN** the user types a search that matches no items
- **THEN** a message SHALL indicate "No results" with a muted icon
