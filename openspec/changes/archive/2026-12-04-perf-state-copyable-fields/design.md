## Context

KeyMan is a macOS menu-bar accessory (`LSUIElement`, `.accessory` activation policy) built with SwiftUI hosted in an `NSPopover` over an `NSStatusItem`. State lives in `AppState` (an `ObservableObject` held by `AppDelegate`), which already survives popover close/reopen. Secrets are stored in the macOS Keychain by `secretID`; the vault metadata (items + settings) is encrypted with AES-GCM keyed by a PBKDF2-derived `SymmetricKey` and written to `~/Library/Application Support/KeyMan/keyman.vault`.

Current pain points, confirmed by reading the code:

- `VaultStore.save()` ([VaultStore.swift:65](Sources/KeyMan/VaultStore.swift#L65)) re-derives the PBKDF2 key on every call. With 210,000 iterations this is ~100–300 ms per write. `upsert`/`delete`/`updateSettings` all call `save()`, and `upsert`/`delete` additionally call `autoBackupIfEnabled()` which performs a *second* full encrypt. All run behind the full-screen `BusyOverlay` via `runBusy`, so even a settings dropdown toggle visibly freezes the UI.
- `AppDelegate.togglePopover` ([KeyManApp.swift:61](Sources/KeyMan/KeyManApp.swift#L61)) calls `NSApp.activate(ignoringOtherApps: true)` then `makeKey()` on the popover's window. For an accessory app this activation path races the system — sometimes the popover's window never becomes key, so text fields and buttons are unresponsive ("stuck/dead"). A redundant global mouse-down monitor ([KeyManApp.swift:55](Sources/KeyMan/KeyManApp.swift#L55)) duplicates `.transient` behavior and can cause open-then-close flicker.
- `CredentialRow` keeps `revealedSecret` in view-local `@State` ([Views.swift:363](Sources/KeyMan/Views.swift#L363)). Closing the popover tears down the SwiftUI view graph, so reopening shows secrets hidden again — the "UI resets" symptom. `AppState`-level state (`searchText`, `selectedKind`, `isUnlocked`) already persists, which is why the reset is partial.
- Only the secret is copyable. Base URL and model — the other two values needed to call an LLM endpoint — are not stored at all.
- `popover.contentSize` is 480×560 but `RootView` frames itself at 520×620 — the host and content disagree.

## Goals / Non-Goals

**Goals:**
- Make vault writes non-blocking-cheap after unlock by caching the derived key for the session.
- Eliminate the full-screen blocking overlay for operations that are no longer slow.
- Make the popover reliably accept keyboard focus on every open.
- Hold revealed-secret state and in-progress editor draft across popover close/reopen, bounded by `lock()`.
- Add optional base URL/model metadata to API-key items, copyable independently of the secret, without breaking existing vault/backup files.

**Non-Goals:**
- No change to the encryption scheme (still PBKDF2-HMAC-SHA256 + AES-GCM), iteration count, or blob format.
- No version bump to `VaultPayload.version`; no explicit migration step. Backward compatibility is achieved structurally via optional Codable fields.
- No new external dependencies.
- No change to the auto-lock security model — auto-lock still clears all in-memory state including the cached key.
- No copyable base URL/model for password-kind items (fields exist in the model only if future need arises, but UI surfaces them for API keys only).
- No sync, no cloud, no multi-window.

## Decisions

### D1 — Cache the derived `SymmetricKey` in `VaultStore` while unlocked

Derive the key once in `unlock(masterPassword:)` and `create(masterPassword:)` and store it on `VaultStore` alongside the already-cached `password`. `save()` and `exportBackup(to:)` use the cached key directly; `decrypt` (import path) derives per call as today since the import password may differ from the session password.

**Why not re-derive per save (today):** ~100–300 ms × 2 on every edit/delete + busy overlay = janky.
**Why not keep a derived-key cache in the OS keychain / on disk:** the password is already held in memory by `VaultStore` for the unlock session; caching the *derived* key adds no new exposure surface. Persisting it would.
**Why not lower iterations:** 210k is the security budget; speed is recovered by not re-deriving, not by weakening KDF.

Lifecycle: `lock()` clears `password`, `payload`, **and** the cached key. `importBackup(from:)` that succeeds sets a new password+key pair. On `unlock`/`create`, set the key atomically with `payload`.

### D2 — Two execution paths: blocking `runBusy` (slow) vs. non-blocking `run` (fast)

Keep `runBusy` (offloads to `DispatchQueue.global(.userInitiated)`, shows `BusyOverlay`, sets `isWorking`) but reserve it for genuinely slow ops: `exportBackup`, `importBackup`, `createVault`, `unlock`, and the auto-backup portion of `upsert`/`delete` if it runs. For operations that become cheap after D1 — settings toggles, copy, reveal, single credential save — run inline on the main actor via the existing `run(_:)` path (no overlay, no `isWorking`).

Credential `save`/`delete` still write to disk + Keychain. With a cached key the encrypt is single-digit ms, so the main-actor path is fine and the brief atomic write does not warrant a blocking overlay. Auto-backup, when enabled, remains the one slow tail of a save; gate it behind `runBusy` only if a backup folder is set, otherwise the save is fully non-blocking.

**Alternative considered:** always-background with a non-blocking spinner in the footer. Rejected — adds cancellation/error-marshaling complexity for ops that are now <10 ms.

### D3 — Fix popover focus without replacing NSPopover

In `togglePopover`, replace `NSApp.activate(ignoringOtherApps: true)` with the lighter, ordering-correct sequence:
```
popover.show(relativeTo:of:preferredEdge:)
popover.contentViewController?.view.window?.makeKey()
NSApp.activate(ignoringOtherApps: false)   // or omit for .accessory
```
Order matters: show first, makeKey the popover's panel, then (optionally) nudge activation. `ignoringOtherApps: true` on an accessory app is the flaky call — it can yank focus and lose it. Dropping it (or passing `false`) lets the popover become key without a global activation fight.

Remove the global `NSEvent.addGlobalMonitorForEvents` mouse-down monitor entirely. `NSPopover.behavior = .transient` already closes the popover on outside clicks; the custom monitor double-handles and can race the show/close during animation.

If focus is still flaky on a given macOS release, the documented fallback is `NSApp.activate()` in a short `DispatchQueue.main.async` after `show`. Keep that as the only conditional fallback, not the primary path.

**Alternative considered:** replace `NSPopover` with a borderless `NSPanel` (`canBecomeKey` true). More robust focus but larger change and a different close behavior. User chose to keep NSPopover. Revisit only if the patched sequence proves insufficient on their machine.

### D4 — Enlarge popover and make size single-source

Lift the popover size and make `RootView` the single source of truth. `AppDelegate` sets `popover.contentSize` to match `RootView`'s frame (e.g. 560×660), and `RootView` keeps its explicit `.frame(width:height:)`. One constant, referenced from both, so they cannot drift again.

### D5 — Hoist held state into `AppState`

Move revealed-secret and editor-draft state from view `@State` to `AppState`:

- `revealedSecrets: [UUID: String]` — keyed by `CredentialItem.id`. `CredentialRow` reads/writes via `app.revealedSecrets[item.id]`. Toggled by the eye button; populated by `app.revealSecret(for:)` which already centralizes Keychain reads.
- `editorDraft: CredentialDraft?` — a lightweight struct (kind, title, account, secret, notes, tags, baseURL, model, and the `editingItemID` if editing). `CredentialEditorView` binds to `app.editorDraft` instead of its own `@State`. Opening the editor initializes the draft from the item (or blanks); saving applies it; `dismiss()` does *not* clear the draft, so reopening mid-edit restores the in-progress fields.

Both are cleared in `lock()` (alongside `searchText`, `editingItem`, `showingEditor`). `revealedSecrets` is also cleared on `lock`. Auto-lock therefore remains the security boundary: stepping away past `autoLockSeconds` clears everything exactly as today.

**Why store drafts in `AppState` and not just keep the sheet open:** the popover closing destroys the sheet regardless; the only way to survive is to live above the view graph. `AppState` is that place.

**Draft secret handling:** a draft may hold a typed secret not yet saved. It lives in memory in `AppState`, same memory class as the cached key and the revealed secrets already are. Cleared on `lock`. Not persisted, not written to Keychain until Save.

### D6 — Optional base URL/model on `CredentialItem`, API-key UI only

Add to `CredentialItem`:
```swift
var baseURL: String?
var model: String?
```
Both `Optional`, both decoded as `nil` when absent — so existing vault and backup files load unchanged. Stored in the encrypted vault JSON (non-secret metadata), not the Keychain. The Keychain continues to hold only the secret by `secretID`.

UI: `CredentialEditorView` shows base URL / model fields **only when `kind == .apiKey`**. `CredentialRow` shows base URL/model lines with inline copy buttons **only for API-key items** and only when the field is non-empty (empty fields render nothing, preserving the compact look for keys that don't use them).

Copy path: new `AppState.copyField(_ value: String)` (or extend `copySecret`) that calls `ClipboardManager.shared.copy(value, clearAfter: clipboardClearSeconds)` with the same clipboard-clear timer as secrets. base URL/model are not secrets, but routing them through the same clear timer is harmless and consistent; alternatively pass `clearAfter: 0` (no clear) since they are non-secret. **Decision: clear-after = 0 for base URL/model** — they are public endpoint identifiers, not secrets, so they should not auto-clear and should not evict a just-copied secret's clear timer. Ensure `ClipboardManager.copy` with `seconds == 0` skips timer setup (it already does) and does not touch any prior timer — *correction:* the current `copy` always invalidates the prior timer. For non-secret copies we must not kill a pending secret-clear timer. Add an `isSecret: Bool` (or `clears: Bool`) parameter; secret copies invalidate + arm the timer, non-secret copies only set the pasteboard without disturbing an armed secret timer.

### D7 — Minor perf: cache `searchableText`, compute counts once

`searchableText` is computed (join + lowercase) per item per keystroke. Make it a stored `lazy`/computed-once property set at decode/construct time. Header category counts (`vault.items.filter{...}.count` ×2 per render) compute into two `let`s in the view body before the `HStack`.

## Risks / Trade-offs

- **[Cached key kept in memory longer]** → Mitigation: clear it in `lock()` alongside `password`/`payload` exactly as today; auto-lock unchanged. Net exposure unchanged because the password (from which the key is derived) is already resident.
- **[Activation change reintroduces a different focus quirk on some macOS version]** → Mitigation: keep the `DispatchQueue.main.async { NSApp.activate() }` fallback as a documented second line; user chose to keep NSPopover, so we accept one more patch round if needed rather than swapping to NSPanel now.
- **[Removing the global mouse monitor changes outside-click behavior]** → Mitigation: `.transient` is the documented mechanism for exactly this and was already set; the custom monitor was redundant. Verify on build that clicking outside still closes the popover.
- **[Draft secret held in `AppState` after popover close]** → Mitigation: cleared on `lock()` and on successful Save; same in-memory class as already-resident secrets. Not persisted.
- **[Non-secret copy must not cancel a pending secret-clear timer]** → Mitigation: D6 adds an `isSecret` flag so non-secret copies leave the secret timer intact. Unit-test this path.
- **[Codable optional fields and existing files]** → Mitigation: structurally safe — missing keys decode to `nil`. Add a test decoding a pre-change payload JSON (no baseURL/model keys) and assert `nil`. Confirm `.keymanbackup` import still works.
- **[Popover size change may reveal layout issues in existing views]** → Mitigation: single source of truth + test on build; views use `Spacer`/`maxWidth: .infinity` so larger frame should not break layout.

## Migration Plan

No data migration step. Deploy = build + replace `KeyMan.app`. Existing users:
- First launch after upgrade: vault unlocks normally (optional fields decode as `nil`); nothing visible changes until they edit/add an API-key item and fill base URL/model.
- Backups created by the new app still import into the old app (old Codable ignores unknown keys) — *verify*, but Swift's default decoder ignores unknown keys, so this holds.

Rollback: replace `KeyMan.app` with the prior build. New vaults written with optional fields set still load in the old app (unknown keys ignored). No downgrade hazard.

## Open Questions

- Confirm the patched activation sequence is sufficient on the user's macOS (Darwin 25.4). If not, escalate to the `async` fallback or revisit NSPanel.
- Exact new popover dimensions — propose 560×660; finalize during implementation after visual check.
