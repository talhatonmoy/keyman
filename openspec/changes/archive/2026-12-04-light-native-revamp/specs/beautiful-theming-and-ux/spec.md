# Spec Delta

## MODIFIED Requirements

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
