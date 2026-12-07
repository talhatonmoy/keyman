## 1. ThemeManager + dynamic colors

- [ ] 1.1 Create `ThemeManager.swift` with `@Published var mode: ThemeMode` and `effectiveColorScheme`
- [ ] 1.2 Define light and dark color palettes as semantic token methods on `Color` extension
- [ ] 1.3 Add `ThemeMode` enum to Models.swift and `themeMode` field to `VaultSettings` (default `.system`)
- [ ] 1.4 Inject `ThemeManager` as `@StateObject` in `RootView`, pass via `.environmentObject()`
- [ ] 1.5 Wire `.preferredColorScheme(themeManager.effective)` in `RootView`
- [ ] 1.6 Replace all `KeyManTheme.xxx` references with `Color.themeXXX(for: cs)` using `@Environment(\.colorScheme)`
- [ ] 1.7 Add theme picker (Light / Dark / System) in Settings view

## 2. NSPanel container

- [ ] 2.1 Replace `NSPopover` with `NSPanel` in `AppDelegate`
- [ ] 2.2 Configure panel style: `.titled`, `.closable`, `.fullSizeContentView`, `.nonactivatingPanel`, `.floating`
- [ ] 2.3 Replace `popover.contentViewController` with `panel.contentView = NSHostingView(...)`
- [ ] 2.4 Update `togglePopover()` → `togglePanel()`
- [ ] 2.5 Make `RootView` frame use the panel's content size (same as popover size constant)
- [ ] 2.6 Remove `NSPopoverDelegate` conformance; add `NSWindowDelegate`

## 3. Status-bar menu with Lock and Quit

- [ ] 3.1 Create `NSMenu` for the status item with: Show/Hide, Lock, Quit items
- [ ] 3.2 Wire `button.action = #selector(togglePanel)` for left-click
- [ ] 3.3 Wire menu items: Lock → `appState.lock()`, Quit → `NSApp.terminate(nil)`
- [ ] 3.4 Add ⌘Q key equivalent to the Quit menu item
- [ ] 3.5 Update status bar icon: key icon when unlocked, lock icon when locked

## 4. Window position persistence

- [ ] 4.1 Save panel frame origin to `UserDefaults` on `NSWindow.didMoveNotification` (debounced 500ms)
- [ ] 4.2 Restore panel frame origin on show; fall back to centered near menu bar
- [ ] 4.3 Validate saved position against `NSScreen.screens`; invalid → use fallback

## 5. Visual hierarchy and spacing

- [ ] 5.1 Define spacing constants at the top of `Views.swift` (or in a shared enum)
- [ ] 5.2 Apply `spacing_md` (16) to all credential row paddings
- [ ] 5.3 Apply `spacing_lg` (24) to all section gaps in header and settings
- [ ] 5.4 Apply `spacing_xs` (8) to all inter-item gaps in rows
- [ ] 5.5 Replace hardcoded padding/spacing values (14, 18, 20, 10, etc.) with named constants
- [ ] 5.6 Add `.listRowSeparator(.hidden)` equivalent (none; rows use overlay border)
- [ ] 5.7 Ensure BusyOverlay respects theme colors

## 6. Improved empty states and transitions

- [ ] 6.1 Replace "No items yet" empty state with larger centered illustration + category-aware message
- [ ] 6.2 Add search-no-results empty state distinct from category-no-items
- [ ] 6.3 Add `.transition(.opacity)` on credential list items
- [ ] 6.4 Add `.animation(.easeInOut(duration: 0.15))` on reveal/copy button toggles

## 7. Build, test, validate

- [ ] 7.1 Add tests: ThemeMode encode/decode, color token resolution
- [ ] 7.2 Run `./test.sh` — all tests pass
- [ ] 7.3 Run `./build.sh` — app bundle builds clean
- [ ] 7.4 Manual: toggle theme, verify light/dark/system modes, close/reopen panel (position remembered), menu bar Lock and Quit work, ⌘Q quits, no visible regressions in CRUD flow
- [ ] 7.5 Run `openspec validate beautiful-theming-and-ux` and fix any issues
