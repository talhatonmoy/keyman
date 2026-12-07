# Spec Delta

## MODIFIED Requirements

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
