## Why

KeyMan's UI is stuck in 2020: dark-mode only, hardcoded colors, trapped in a transient popover that closes the moment you look away, no close button, no quit affordance, and visual density that doesn't scale beyond a handful of items. The three pillars of this change are:

1. **Light theme + system auto-detect** — KeyMan should look good in any environment, not just dark mode.
2. **Container upgrade: NSPopover → NSPanel** — The popover's `.transient` behavior closes the app when the user clicks outside, which breaks the credential-manager workflow (open editor, copy something from another app, popover is gone). An NSPanel stays open until the user dismisses it, just like 1Password, Bitwarden, and every other credential manager.
3. **Visual overhaul** — Better spacing, hierarchy, empty states, transitions, and polish. The app should feel like a native macOS credential manager, not a prototype.

## What Changes

- **Container swap from NSPopover to NSPanel**: Replace the `NSPopover` in `AppDelegate` with a borderless floating `NSPanel`. The status-bar icon toggles the panel. The panel `canBecomeKey = true`, includes a standard title bar with close button, and stays open on deactivation (user can click elsewhere without losing their place). A "Quit KeyMan" item is added to the status-bar menu, and a quit button is added inside the Settings panel.
- **Dynamic theme system with light/dark/auto**: Replace the static `KeyManTheme` enum with a live `ThemeManager` that responds to `@Environment(\.colorScheme)`. Define light and dark color palettes as semantic tokens. A manual override in Settings lets the user pick Light / Dark / System. The change applies instantly without restart.
- **Visual hierarchy and spacing overhaul**: Apply a consistent 8px spacing rhythm. Add section headings, group related controls, reduce visual noise around search. Increase empty-state illustration quality. Add subtle hover states and transitions on credential rows.
- **Window close + quit affordance**: The NSPanel gains a standard traffic-light close button. The status-bar menu gets a "Quit KeyMan" option. Settings view adds a "Quit" button. ⌘Q works as a keyboard shortcut.
- **Persistent window position**: The panel remembers its position between opens (stored in `UserDefaults`). On open, it restores the last position. On close/move, it saves the new position.

## Capabilities

### New Capabilities

- `dynamic-theme-system`: Light, Dark, and System-auto themes with semantic color tokens and instant switching.
- `floating-panel-container`: NSPanel replaces NSPopover; the credential manager window stays open across app-switching and remembers its position.
- `window-close-and-quit`: Standard traffic-light close button, ⌘Q shortcut, "Quit" in status-bar menu and Settings.
- `visual-polish`: 8px spacing rhythm, improved empty states, hover transitions, section grouping, and overall macOS-native feel.

### Modified Capabilities

- `ui-state-persistence`: Editor drafts and revealed secrets continue to survive panel close/reopen (already in AppState). Window position is additionally persisted.
- `popover-focus-and-sizing`: Replaced by the panel container. The sizing constant is reused for the panel frame.
- `touch-id-unlock`: The biometric unlock prompt works the same regardless of container; no change needed.

## Impact

- **Code**: `KeyManApp.swift` (NSPanel replaces NSPopover, status bar menu replaces single-action button), `AppState.swift` (+ `themeMode`, `windowPosition`, `panelVisible`), `Views.swift` (extensive but mostly additive: new ThemeManager, light palette, spacing tokens, empty states, transitions), `Models.swift` (+ `ThemeMode` enum in settings), new `ThemeManager.swift` (semantic color resolution).
- **Data format**: `VaultSettings` gains `themeMode: ThemeMode` (Light / Dark / System, defaults to System). Existing `keyman.vault` files decode without this key → defaults to System. No version bump.
- **Security posture**: Unchanged. Panel is still keyed by master password. Auto-lock still clears all state. The panel closing does not lock the vault (only auto-lock or explicit lock do).
- **Dependencies**: None added. NSPanel is AppKit, already linked.
- **Tests**: Theme color resolution for light/dark, panel state persistence, `ThemeMode` encode/decode.
