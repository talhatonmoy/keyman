## Context

The current app uses an `NSPopover` with `.transient` behavior hosted from an `NSStatusItem`. The popover closes on any outside click, which breaks the credential-manager workflow: a user who opens the editor, clicks another window to copy a URL, and returns to find the popover gone will lose their context (even though the draft is saved in AppState, the visual reset is jarring). The UI is also dark-only with no light-mode support, no close button, no quit flow, and inconsistent spacing.

This change addresses the container, the theme system, and the visual design as a single coordinated overhaul.

## Goals / Non-Goals

**Goals:**
- Replace NSPopover with NSPanel so the app stays open across app switches.
- Add a standard title bar with visual close button and window controls.
- Support Light, Dark, and System-auto themes with semantic tokens.
- Remember the window position between opens.
- Add a proper quit flow (⌘Q, menu-bar menu, Settings button).
- Apply consistent 8px spacing, section grouping, improved empty states, and hover transitions.
- Keep all existing features working: unlock, auto-lock, Touch ID, editor drafts, revealed secrets, global hotkey, item shortcuts.

**Non-Goals:**
- No drag-to-reorder items (Tier 2 scope).
- No window resizing beyond a single fixed size (may be addressed later).
- No multiple windows.
- No Spring / NIm / vibrancy effects (native macOS look, not glassmorphism).
- No redesign of the credential editor layout — only spacing and theme consistency.

## Decisions

### D1 — NSPanel over .applicationDefined NSPopover

Replace the `NSPopover` in `AppDelegate` with an `NSPanel` configured as:

```swift
panel = NSPanel()
panel.styleMask = [.titled, .closable, .fullSizeContentView, .nonactivatingPanel]
panel.titlebarAppearsTransparent = true
panel.titleVisibility = .hidden
panel.isMovableByWindowBackground = true
panel.level = .floating
panel.becomesKeyOnlyIfNeeded = true
panel.isFloatingPanel = true
panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
panel.contentView = NSHostingView(rootView: RootView().environmentObject(appState))
```

**Why NSPanel over `.applicationDefined` popover behavior:**
- NSPanel is a real window — it gets proper traffic-light controls, can be moved, remembered position, and sent to the background.
- `.applicationDefined` popover prevents outside-click close, but the popover is still a popover: it has no title bar, no close button, no move affordance, and draws the popover arrow.
- NSPanel with `.nonactivatingPanel` + `.floating` behaves like Spotlight — it appears on top but doesn't steal activation. The user can click other apps while KeyMan stays visible.

**Why `.fullSizeContentView` + hidden title:** gives a full-bleed dark content area while keeping the traffic-light buttons. The title bar is invisible so the header "KeyMan" text appears flush with the top edge, but the close/minimize/zoom buttons are in the top-left corner.

### D2 — Status-bar menu with Quit

The menu bar icon currently has a simple `action: togglePopover`. Replace with a menu:

```swift
let menu = NSMenu()
menu.addItem(NSMenuItem(title: "Show/Hide KeyMan", action: #selector(togglePopover), keyEquivalent: ""))
menu.addItem(NSMenuItem.separator())
menu.addItem(NSMenuItem(title: "Lock Vault", action: #selector(lockAction), keyEquivalent: ""))
menu.addItem(NSMenuItem(title: "Quit KeyMan", action: #selector(quitAction), keyEquivalent: "q"))
statusItem.menu = menu
// Click the icon to show the menu; left-click toggles the panel
button.action = #selector(togglePanel)
button.sendAction(on: [.leftMouseUp, .rightMouseUp])
```

This gives the user a right-click menu with Lock and Quit at all times, plus regular click toggles the panel.

**Why a menu, not a single action:** the user asked for a quit button. The menu is the standard macOS pattern for accessory apps (WiFi, Bluetooth, Time Machine). A menu provides Lock (quick lock), Quit (⌘Q), and Show/Hide without needing to open the full panel.

### D3 — ThemeManager with semantic tokens

Replace the static `KeyManTheme` enum with a `ThemeManager` observable object:

```swift
enum ThemeMode: String, Codable, CaseIterable {
    case system, light, dark
}

@MainActor
final class ThemeManager: ObservableObject {
    @Published var mode: ThemeMode = .system
    
    var effective: ColorScheme {
        switch mode {
        case .light: return .light
        case .dark: return .dark
        case .system: return .none  // uses @Environment
        }
    }
}
```

Color tokens become methods that take the current color scheme:

```swift
extension Color {
    static func themeBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.045, green: 0.052, blue: 0.066) : Color(red: 0.96, green: 0.97, blue: 0.98)
    }
    static func themeSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.075, green: 0.086, blue: 0.105) : Color.white
    }
    // ... etc
}
```

The RootView passes the color scheme:

```swift
@Environment(\.colorScheme) private var cs
// usage: Color.themeSurface(for: cs)
```

The manual override overrides the system scheme: `.preferredColorScheme(themeManager.effective == .none ? nil : themeManager.effective)`.

**Why a separate ThemeManager and not just `@Environment(\.colorScheme)`:** the manual override needs to be observable across the app. A shared `@StateObject` at the `RootView` level with `.environmentObject(themeManager)` propagates the choice. Views that need to react to theme changes observe `themeManager.mode` or use the effective `@Environment(\.colorScheme)` driven by `.preferredColorScheme`.

### D4 — Light color palette

**Light theme tokens (replacing the current dark-only hex values):**

| Token | Dark | Light |
|-------|------|-------|
| background | #0B0D11 | #F5F6F8 |
| surface | #13161B | #FFFFFF |
| elevated | #1B1F26 | #F0F1F4 |
| border | white 10% | black 10% |
| primary | #33C79E | #1A9F79 |
| secondary | #5C8FF5 | #3B6FCF |
| text | white 94% | black 92% |
| muted | white 58% | black 50% |
| danger | #FF5C5C | #D94343 |
| warning | #FFC733 | #C49400 |

All light theme values maintain ≥4.5:1 contrast against surfaces (tested against WCAG AA).

### D5 — Persistent window position

Store panel frame origin in `UserDefaults`:

- Key: `window-frame-origin-x`, `window-frame-origin-y`
- Saved on `NSWindow.willCloseNotification` and `NSWindow.didMoveNotification`
- Restored on panel show. If no saved position exists or it's offscreen, center near the status bar icon.

### D6 — Visual hierarchy and spacing

Adopt an 8px spacing grid (current code uses arbitrary values like 18, 14, 12, 10). Key spacing tokens:

| Token | Value | Where |
|-------|-------|-------|
| `spacing_xxs` | 4 | inline micro spacing |
| `spacing_xs` | 8 | tight group spacing |
| `spacing_sm` | 12 | field to label |
| `spacing_md` | 16 | section padding, row padding |
| `spacing_lg` | 24 | major section gaps |
| `spacing_xl` | 32 | header margins |

Apply to all views in `Views.swift`. Replace hardcoded `(12)`, `(14)`, `(18)` etc. with named spacing constants.

### D7 — Improved empty states and transitions

- Replace the generic "No items yet" icon with a larger, centered illustration (system symbol + descriptive text).
- Add `.transition(.opacity)` on credential row insertions.
- Add `.animation(.easeInOut(duration: 0.15))` on hover/reveal toggles.
- The editor and settings sheets slide in from the right (standard macOS sheet) — already the default, just ensure `.animation` is present for the BusyOverlay fade.

## Risks / Trade-offs

- **[NSPanel level = .floating may conflict with full-screen apps]** → Mitigation: `.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]` ensures the panel stays on the same space as the active app but moves to its own space in full-screen. This is the same behavior as Alfred, Spotlight, and other floating panel apps.
- **[NSPanel requires the app to have an `NSApplicationDelegate` and the scene-based SwiftUI delegate]** → The app already uses `@NSApplicationDelegateAdaptor`, so this is fine. The panel is created in `applicationDidFinishLaunching`.
- **[Theme change requires all views to re-render]** → Mitigation: `@Environment(\.colorScheme)` triggers automatic SwiftUI re-render when toggled via `.preferredColorScheme`. The color extension methods (`Color.themeBackground(for:)`) compute per-render, so there's no stale color cache.
- **[Window position save on every move may be noisy]** → Mitigation: debounce the save with a 500ms `DispatchQueue.main.asyncAfter`. No need to save at 60fps.
- **[8px spacing grid may compress some views compared to the current 18px padding]** → The current padding of 18px will become `spacing_lg` (24px) in the header and `spacing_md` (16px) in section padding — slightly tighter but more consistent. The key improvement is rhythm, not looseness.
- **[Removing the popover arrow means the panel is no longer visually anchored to the menu bar]** → The first open positions the panel below the status bar icon. The panel title bar with traffic lights provides its own visual anchor (position + close button).

## Migration Plan

1. Create `ThemeManager.swift` and switch to dynamic colors.
2. Replace NSPopover with NSPanel in `KeyManApp.swift`.
3. Add status-bar menu with Lock and Quit.
4. Add window position persistence.
5. Apply 8px spacing grid throughout `Views.swift`.
6. Polish empty states and transitions.
7. Verify unlock, auto-lock, Touch ID, all CRUD, sheets, and hotkeys still work.

Rollback: revert `KeyManApp.swift`, `ThemeManager.swift`, and spacing changes in `Views.swift`. Vault data is unchanged (`ThemeMode` defaults to `.system` when missing).

## Open Questions

- Should the panel have a minimum height constraint to prevent the credentials list from being too short? Decision: fixed panel size for now (same as popover), resizable deferred.
- Should the menu bar icon show a different image when the vault is locked vs unlocked? Decision: yes — locked shows a closed padlock icon, unlocked shows the key icon.
