## 1. Global hotkey

- [x] 1.1 Register `NSEvent.addGlobalMonitorForEvents(matching: .keyDown)` in `AppDelegate.applicationDidFinishLaunching`, matching ⌘⇧K
- [x] 1.2 Handler calls `togglePopover()` on `DispatchQueue.main.async`; handle `isTrusted` check
- [x] 1.3 Deregister global monitor in `applicationWillTerminate`
- [x] 1.4 Document shortcut in Settings UI ("Global shortcut: ⌘⇧K")

## 2. Vault corruption protection

- [x] 2.1 Add `rotateBackups()` to `VaultStore`: before save, copy `keyman.vault` → `.bak`, rotate `.bak`→`.bak.1`, `.bak.1`→`.bak.2`
- [x] 2.2 Use `FileManager.moveItem` for rotation (atomic rename)
- [x] 2.3 Call `rotateBackups()` at the top of `VaultStore.save()` before `encrypted.write`
- [x] 2.4 Ignore rotation errors (log only — don't block save)

## 3. Password generator

- [x] 3.1 Add `PasswordGenerator.generate(length: 24, characterSets: [.lower, .upper, .digit, .symbol]) -> String` using `SecRandomCopyBytes`
- [x] 3.2 Add "Generate" button next to secret field in `CredentialEditorView`
- [x] 3.3 On tap, if secret field is non-empty, show confirmation alert; on confirm (or if empty), fill with generated password
- [x] 3.4 Show brief status "Password generated" after generation

## 4. Item quick-copy shortcuts

- [x] 4.1 In `AppDelegate.togglePopover`, when showing: register `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` matching ⌘1–⌘9
- [x] 4.2 When hiding: remove the local monitor
- [x] 4.3 Monitor handler: extract digit N (1–9), get `appState.filteredItems[N-1]` if exists, call `appState.copySecret(for:)`
- [x] 4.4 Guard: shortcuts fire only when main vault view is active (not during editor sheet or settings)

## 5. Clickable base URL

- [x] 5.1 In `CredentialRow`, when `kind == .apiKey` and `baseURL` is non-empty, render as a `Button` instead of `FieldLine`
- [x] 5.2 `Button` action: validate `URL(string:)`, if valid call `NSWorkspace.shared.open(url)`
- [x] 5.3 Visually distinguish: add a small arrow/globe icon to indicate clickability
- [x] 5.4 Keep the copy button (copy to clipboard still works alongside click-to-open)

## 6. Vault file locking

- [x] 6.1 Add `lockFileURL` computed property to `VaultStore` → `appSupportDirectory.appendingPathComponent("keyman.lock")`
- [x] 6.2 Add `acquireLock() throws` → check for existing lock, validate PID + timestamp, create or throw
- [x] 6.3 Add `releaseLock()` → delete the lock file if owned by current PID
- [x] 6.4 Call `acquireLock()` in `unlock()` and `create()`; call `releaseLock()` in `lock()`, `createVault` (before overwriting), and `applicationWillTerminate`
- [x] 6.5 Show alert for valid lock ("already running") and for stale lock ("break lock?")

## 7. Password strength meter

- [x] 7.1 Add `PasswordStrength` enum (weak, medium, strong) with a static `evaluate(_ password: String) -> PasswordStrength` method
- [x] 7.2 Add a `PasswordStrengthBar` SwiftUI view: horizontal bar with color-coded segments + label
- [x] 7.3 Embed `PasswordStrengthBar` in `SetupView` (below password fields), `UnlockView` (below password field), and `CredentialEditorView` (below secret field)
- [x] 7.4 Update strength in real-time as the user types (`.onChange(of: password)`)

## 8. Custom categories

- [x] 8.1 Change `CredentialItem.kind` from `CredentialKind` enum to `String`; keep `CredentialKind` as a compat typealias or remove
- [x] 8.2 Add `var customCategories: [String]` to `VaultSettings` (defaults: `["API Keys", "Passwords"]`)
- [x] 8.3 On first unlock, if `customCategories` is nil/empty, populate from existing items' `kind` values
- [x] 8.4 Replace `Picker` in `CredentialEditorView` with a category picker that supports selection + free-text new category
- [x] 8.5 Replace `CategoryCard` in `MainVaultView` with a dynamic list from `vault.settings.customCategories`
- [x] 8.6 Add category management UI in `SettingsView`: list with Add / Delete buttons; delete prompts reassignment
- [x] 8.7 Update `filteredItems` and search to handle any category string

## 9. Build, test, validate

- [x] 9.1 Add tests: `PasswordStrength` heuristic, `PasswordGenerator` output shape, custom category encode/decode, lock file staleness
- [x] 9.2 Run `./test.sh` — all tests pass
- [x] 9.3 Run `./build.sh` — app builds clean
- [ ] 9.4 Manual: hotkey toggles popover from another app, backup files appear after saves, generate fills secret, ⌘1–⌘9 copy items, base URL opens browser, lock file prevents dual-unlock, strength bar updates, custom categories work end-to-end
- [x] 9.5 Run `openspec validate quick-wins-ux-polish` and fix any issues
