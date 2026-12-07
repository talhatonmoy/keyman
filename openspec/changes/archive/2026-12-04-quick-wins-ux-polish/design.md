## Context

KeyMan is a personal macOS menu-bar app (SwiftUI in NSPopover, adhoc-signed). The current UX has rough edges that each take 5–50 lines of code to fix. This proposal bundles 8 independent low-effort improvements under one change to minimize planning overhead while delivering maximum UX impact. Each improvement is self-contained and can be implemented and tested in isolation.

## Goals / Non-Goals

**Goals:**
- Make KeyMan openable via a global keyboard shortcut without removing the menu bar icon.
- Protect vault data from corruption on crash or dual-instance writes.
- Let users generate strong passwords directly in the editor instead of using external tools.
- Enable one-keypress copying of frequently-used credentials.
- Make base URLs clickable in the credential rows.
- Give users real-time feedback on master-password and credential-secret strength.
- Allow users to organize credentials into their own categories beyond API Keys / Passwords.

**Non-Goals:**
- No configurable hotkey UI (single default shortcut for initial ship; config UI in a follow-up).
- No encrypted backup revision (the `.bak` files are plain copies of the already-encrypted blob — no new keys needed).
- No password generator strength calibration UI (single default: 24 chars, all character classes).
- No per-item shortcut assignment (⌘1–⌘9 are positional, fixed to visible list order).
- No category icons or colors (text-only categories for now).
- No change to the encryption scheme, vault format version, or iteration count.

## Decisions

### D1 — Global hotkey via `NSEvent.addGlobalMonitorForEvents`

Register a global key-down monitor for `⌘⇧K`. On match, call `togglePopover()`. Must check `isTrusted` or use the Accessibility permission path.

**Why `NSEvent` over `CGEvent` tap or `HotKey` package:** `NSEvent.addGlobalMonitorForEvents` is the simplest API that works for an accessory app. No Accessibility permission needed for the global monitor itself (it's the `addGlobalMonitor` variant that listens to all apps). Zero external dependencies.

**Edge case:** if the user has ⌘⇧K bound to another system shortcut, it won't fire for KeyMan. This is acceptable for v1; document the conflict in Settings.

**Implementation:** register in `applicationDidFinishLaunching`, deregister in `applicationWillTerminate`. The handler posts to `DispatchQueue.main.async` to call the AppDelegate's toggle.

### D2 — Vault backup revisions in `VaultStore.save()`

Before `encrypted.write(to: vaultURL, options: [.atomic])`, copy existing `vaultURL` to `vaultURL.appendingPathExtension("bak")`. Rotate: `.bak` → `.bak.1`, `.bak.1` → `.bak.2`, `.bak.2` → deleted. Use `FileManager.moveItem` (atomic rename) for rotation to avoid partial copies.

**Why atomic rename rotation:** if the app crashes during the `.bak` copy, the original is intact (no move yet). If it crashes during rotation, old `.bak.N` files may be stale but the current `.bak` (just written) is the most recent.

**Why not tar/snapshot/time-machine:** overengineered for a personal app. Plain file copies of the encrypted blob are the simplest recovery path: user can drag any `.bak` file back and rename to `keyman.vault`.

### D3 — Password generator in editor

Add a "Generate" button next to the secret field in `CredentialEditorView`. On tap, generate a random password, set the `draft.secret` binding, and show a temporary status. Generation uses `SecRandomCopyBytes` to get random bytes, then map to a configurable character set.

**Default parameters (non-configurable for v1):**
- Length: 24 characters
- Character classes: lowercase (a–z), uppercase (A–Z), digits (0–9), symbols (!@#$%^&*-_+=)

**UX:** the generate button replaces the current secret field content. If a secret was already typed, show a confirmation: "Replace current secret?" — cancel leaves the field unchanged.

**Why `SecRandomCopyBytes` over Swift `SystemRandomNumberGenerator`:** `SecRandomCopyBytes` is a CSPRNG backed by the kernel's entropy pool. `SystemRandomNumberGenerator` is also CSPRNG on Apple platforms but `SecRandomCopyBytes` makes the intent explicit and is the canonical API for cryptographic randomness on macOS.

### D4 — Item quick-copy shortcuts via `NSEvent.addLocalMonitorForEvents`

Register a local event monitor in `AppDelegate` when the popover is shown, remove it when hidden. The monitor matches `⌘1`–`⌘9` (keyCode 18–26, modifier `.command`). On match, find the Nth visible item in `appState.filteredItems` and call `appState.copySecret(for:)`.

**Why local monitor, not global:** local monitors only fire when the app's own windows are key. These shortcuts should only work when the popover is visible — exactly what we want. No risk of intercepting another app's ⌘1.

**Why positional, not assignable:** simplicity. The user's mental model is "most recently updated at the top → ⌘1 copies the top one." This matches the existing sort order. Favorites (Tier 2) will pin items to the top, making the shortcuts effectively "⌘1 = my pinned item."

**Edge case:** if fewer than N items are visible, ⌘N is a no-op. No feedback needed (silent no-op is better than a beep).

### D5 — Clickable base URL

In `CredentialRow`, replace the `FieldLine` for `baseURL` with a `Button` that calls `NSWorkspace.shared.open(url)`. The URL must pass `URL(string:)` validation; invalid or empty URLs render as the existing non-clickable label fallback.

**Why a Button, not a Link:** `Link` in SwiftUI opens in the default handler, but for a popover-hosted view the interaction can be unreliable. `NSWorkspace.shared.open` is explicit and works regardless of the hosting context.

### D6 — Advisory lock file

On `unlock()` and `create()`, before reading/creating the vault, check for `keyman.lock` in the app support directory. If it exists:
- Read the PID and timestamp from it.
- If the PID is running (`kill(pid, 0) == 0`) and the lock is less than 30 minutes old → show alert: "KeyMan is already running. Close the other instance first." Block unlock.
- If the PID is not running OR the lock is stale (>30 min) → show alert: "A stale lock file was found (previous instance may have crashed). Break lock and continue?" On confirm, delete the lock file and proceed.

Write the lock file immediately after the check passes (current PID + timestamp). Delete it in `lock()`, `applicationWillTerminate`, and `createVault` (vault creation replaces any existing state).

**Format:** `keyman.lock` is a text file: `pid=<PID>\ntimestamp=<ISO8601>\n`.

**Why advisory, not mandatory (`flock`):** `flock` on a `keyman.vault` fd would be cleaner but interacts poorly with the atomic-write pattern (the file is replaced, not opened for writing). A separate lock file is simpler and sufficient for a single-user personal app.

### D7 — Password strength meter

Add a computed property `passwordStrength` on the views that display password fields. The heuristic:
- **Weak** (red): length < 8, OR length < 12 and only one character class.
- **Medium** (yellow): length ≥ 12 with 2–3 character classes.
- **Strong** (green): length ≥ 16 with all 4 character classes.

Display as a horizontal bar below the password field with color-coded segments. The bar animates width changes.

**Why heuristic, not zxcvbn:** zxcvbn is a ~400KB JS library. A simple heuristic covers the 80/20 use case without a dependency. Can be replaced later without changing the UI contract.

**Character class detection:** lowercase (a–z), uppercase (A–Z), digits (0–9), symbols (everything else). Unicode-aware via `CharacterSet`.

### D8 — Custom categories

Replace `CredentialKind` enum with a dynamic approach:
- `CredentialItem.kind` changes from `CredentialKind` to `String`.
- `VaultSettings` gains `customCategories: [String]` (defaults to `["API Keys", "Passwords"]` on first vault creation, populated from existing items on migration).
- `CredentialItem.searchableText` includes the category name.
- The category picker in the editor becomes a `TextField` with autocomplete (from `VaultSettings.customCategories`), fallback to `Picker` if the list is short.
- Settings UI: a list of categories with "Add" / "Delete" buttons. Deleting a category that has items prompts: "Move items to…" with a category picker.
- Migration: on first unlock after upgrade, scan all items' `kind` values; collect unique values; populate `VaultSettings.customCategories`. Existing items keep their kind string; it already matches since `CredentialKind.rawValue` is the stored string.

**Why `String`, not a struct with id/name/icon:** keeps it simple. The UI can grow richer fields (icon, color) later without a data migration — just add optional fields and decode `nil` defaults.

**Why stored in `VaultSettings`, not a separate file:** single source of truth. The vault file is the complete state. Backups carry categories automatically.

## Risks / Trade-offs

- **[Global hotkey conflicts]** → Mitigation: user-facing documentation of the default shortcut. The conflict is harmless (shortcut simply doesn't fire). No error state.
- **[Backup rotation edge case: crash during rotation]** → Mitigation: rotate before writing the new `.bak`, so the current `.bak` is always the most recently successfully written version. The window for data loss is tiny (the atomic write itself).
- **[Lock file stale detection false positive]** → Mitigation: 30-minute timeout is conservative. A long-running unlock session doesn't hold the lock across auto-lock (lock file is removed on `lock()`, recreated on next `unlock()`).
- **[Category migration: user renames a category outside of KeyMan]** → N/A: categories only exist inside the vault. No external source of truth.
- **[⌘N shortcuts conflict with editor Save (⌘↵)]** → ⌘⌫? No conflict: the local monitor only fires in the main vault view, not during editor sheets. The sheet is a separate window that takes key focus; local monitors are per-window.
- **[Password generator produces a secret that doesn't meet a service's requirements]** → Mitigation: the user can edit the generated password. The generator provides a strong default, not an enforced constraint.

## Migration Plan

1. Ship the change. Existing vaults decode with `CredentialItem.kind` as a `String` that happens to match the old `rawValue` (no migration). `VaultSettings.customCategories` defaults to `["API Keys", "Passwords"]` if not present. The old `CredentialKind` enum can remain as a compatibility alias or be removed.
2. If removing the enum entirely: compile-time check that no code references `CredentialKind` (the enum cases). This is a breaking source change but not a data change.
3. Rollback: revert to prior build. Vaults written with custom categories have `kind: "SomeCustomCategory"` in JSON. The old enum-based decoder will fail for unrecognized `kind` values if using `init(from:)` with enum decoding. **Mitigation:** keep the old `CredentialKind` enum as a fallback decoder: if `String` decode doesn't match a known rawValue, default to `.apiKey` (or store as a catch-all case). This ensures old builds can at least open the vault, even if custom categories show as "API Keys."
   - **Decision:** keep `CredentialKind` enum with `case other(String)` for backward compat. New builds use the `String` directly; old builds decode unknown kinds as `.other(value)` and display gracefully.

## Open Questions

- Should the global hotkey be configurable in Settings v1, or just hardcoded? Decision: hardcoded for now; document the shortcut. Add config UI later.
- Should the password generator have a "copy generated password" separate from "fill and save"? Decision: generate fills the field; user can then save or copy. Two-step is clearer.
- Should custom categories support nesting (subcategories)? Decision: no. Flat list for now. Nesting adds complexity with marginal value for a personal app.
