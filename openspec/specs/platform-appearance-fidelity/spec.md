# platform-appearance-fidelity Specification

## Purpose

Owns theme-faithful native presentation: native controls (selects, checkboxes, scrollbars, autofill) that render with OS chrome matching the active theme, reliable clipboard copy of the recovery phrase executed on the platform main thread, and the shipped application artwork as the brand mark in app chrome.

## Requirements

### Requirement: Native controls follow the active theme
The app SHALL declare `color-scheme: dark` when the dark theme is active and `color-scheme: light` when the light theme is active, so all native controls (select popups, checkboxes, scrollbars, autofill surfaces) render with OS chrome matching the theme on every screen.

#### Scenario: Dark theme renders dark native chrome
- **WHEN** the dark theme is active
- **THEN** select dropdowns, checkboxes, and scrollbars render with dark OS chrome on the workspace, editor sheet, settings, and auth screens

#### Scenario: Light theme renders light native chrome
- **WHEN** the light theme is active
- **THEN** native controls render with light OS chrome

### Requirement: Reliable recovery-phrase copy
The Recovery section's copy action SHALL place the full recovery phrase on the system clipboard when invoked, executing the clipboard write on the platform's main thread so it succeeds at runtime; a failed copy SHALL surface the existing error feedback instead of a success message.

#### Scenario: Copy puts the phrase on the clipboard
- **WHEN** the user activates "Copy phrase" in Settings → Recovery
- **THEN** the system clipboard contains the full phrase and the success feedback appears

#### Scenario: Copy failure is honest
- **WHEN** the clipboard write fails at runtime
- **THEN** the error feedback is shown and the success message is not

### Requirement: Real brand artwork in app chrome
The sidebar brand lockup and the auth screens (unlock, vault creation, recovery-phrase entry) SHALL present the shipped application icon (`src-tauri/icons/`) as the brand mark, instead of a generic lock glyph; the in-app action-icon system remains the existing SVG set.

#### Scenario: Sidebar shows the real mark
- **WHEN** the workspace sidebar renders
- **THEN** the brand lockup shows the shipped app icon artwork

#### Scenario: Auth screens show the real mark
- **WHEN** the unlock, create-vault, or recovery-phrase screen renders
- **THEN** the brand mark is the shipped app icon artwork
