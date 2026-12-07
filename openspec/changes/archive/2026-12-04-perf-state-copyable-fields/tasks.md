## 1. Vault performance: cache derived key

- [x] 1.1 Add a private `cachedKey: SymmetricKey?` property to `VaultStore`; derive and set it in `create(masterPassword:)` and `unlock(masterPassword:)` right after `payload` is assigned
- [x] 1.2 Clear `cachedKey` in `lock()` alongside `password` and `payload`
- [x] 1.3 In `importBackup(from:)`, set `password` and re-derive + set `cachedKey` from the import password after successful decode
- [x] 1.4 Change `save()` to use `cachedKey` when available instead of calling `deriveKey` via `CryptoBox.encrypt`; keep a fallback derive-from-password path only if `cachedKey` is nil (defensive, should not happen while unlocked)
- [x] 1.5 Add a `CryptoBox.encrypt(_ data:, using key: SymmetricKey)` overload that skips salt/derive and produces an `EncryptedBlob` (new random salt stored for decrypt of the on-disk file, but reuses the supplied key); keep the password-based API for backup export/import
- [x] 1.6 Confirm `decrypt` on the next load still derives from the stored salt+iterations and matches the cached-key-encrypted blob (round-trip)

## 2. Busy-overlay gating

- [x] 2.1 Audit every `runBusy` call site; classify slow vs fast per design D2
- [x] 2.2 Move settings toggles (`updateAutoLock`, `updateClipboardClear`, `clearBackupFolder`, `setUnlockAutomatically`) from `runBusy` to the inline `run(_:)` path; set `statusMessage` on success, `errorMessage` on failure
- [x] 2.3 Move credential `save(item:secret:)` and `delete(item:)` to the inline path when no auto-backup folder is configured (write to disk + Keychain inline)
- [x] 2.4 Keep `runBusy` only for `createVault`, `unlock`, `attemptAutomaticUnlock`, `exportBackup`, `importBackup`, and the auto-backup tail of save/delete when a backup folder is set
- [x] 2.5 Ensure `isWorking` is only true during the slow ops above; verify the full-screen `BusyOverlay` does not flash for settings toggles or copy/reveal

## 3. Popover focus and sizing

- [x] 3.1 In `AppDelegate.togglePopover`, reorder to: `popover.show(...)`, `makeKey()`, then `NSApp.activate(ignoringOtherApps: false)` (or omit activation). Remove `ignoringOtherApps: true`
- [x] 3.2 Remove the `configureEventMonitor()` global mouse-down monitor and the `eventMonitor` property; delete the removal in `applicationWillTerminate`
- [x] 3.3 Add a shared `KeyManPopoverSize` (width/height, e.g. 560×660) constant; use it for both `popover.contentSize` and `RootView`'s `.frame(width:height:)`
- [x] 3.4 Remove the conflicting literals (480×560 in AppDelegate, 520×620 in RootView)
- [ ] 3.5 Verify focus on build: open from another frontmost app, type in search field immediately

## 4. UI state persistence

- [x] 4.1 Add `@Published var revealedSecrets: [UUID: String] = [:]` to `AppState`
- [x] 4.2 Add `AppState.revealSecret(for:) -> String?` returning the cached value if present, else Keychain read and store; toggle method `toggleReveal(for:)` that adds/removes the entry
- [x] 4.3 Clear `revealedSecrets` in `lock()`
- [x] 4.4 Update `CredentialRow` to use `app.revealedSecrets[item.id]` instead of local `@State revealedSecret`; wire the eye button to `app.toggleReveal(for: item)`
- [x] 4.5 Define a `CredentialDraft` struct (kind, title, account, secret, notes, tags, baseURL, model, editingItemID: UUID?) in `Models.swift`
- [x] 4.6 Add `@Published var editorDraft: CredentialDraft?` to `AppState`; add `beginEditor(for item: CredentialItem?, defaultKind: CredentialKind)` that initializes the draft from the item or blank
- [x] 4.7 Clear `editorDraft` in `lock()` and after a successful `save(item:secret:)`
- [x] 4.8 Refactor `CredentialEditorView` to bind to `app.editorDraft` (two-way) instead of own `@State` fields; remove the local `@State` storage
- [x] 4.9 Wire `MainVaultView` Add button and row Edit menu to `app.beginEditor(...)` then `app.showingEditor = true`

## 5. Credential metadata: base URL and model

- [x] 5.1 Add `var baseURL: String?` and `var model: String?` to `CredentialItem` (after `tags`)
- [x] 5.2 Add a test in `Tests/CoreTests.swift` decoding a JSON `CredentialItem` with no `baseURL`/`model` keys and assert both are `nil`; add a round-trip test that set values persist
- [x] 5.3 Update `CredentialItem.searchableText` to include `baseURL`/`model` (or leave out — decide; recommended: include so search finds by endpoint/model)
- [x] 5.4 Cache `searchableText` so it is computed once per item, not per keystroke
- [x] 5.5 In `CredentialEditorView`, add `baseURL` and `model` text fields shown only when `kind == .apiKey`; bind to `editorDraft.baseURL`/`editorDraft.model`
- [x] 5.6 In `CredentialRow`, render `baseURL` and `model` lines with inline copy buttons only when `kind == .apiKey` and the field is non-empty

## 6. Clipboard: non-secret copy that does not disturb secret timer

- [x] 6.1 Add an `isSecret: Bool` parameter (or `clears: Bool`) to `ClipboardManager.copy(_:clearAfter:isSecret:)`
- [x] 6.2 When `isSecret == false`, set the pasteboard only; do NOT invalidate an existing timer and do NOT arm a new one
- [x] 6.3 When `isSecret == true`, keep current behavior (invalidate + arm)
- [x] 6.4 Add `AppState.copyField(_ value: String)` that calls `ClipboardManager.shared.copy(value, clearAfter: 0, isSecret: false)`
- [x] 6.5 Wire `CredentialRow` base-URL/model copy buttons to `app.copyField(...)`
- [x] 6.6 Add a test or manual verification that copying a secret then a base URL does not cancel the secret-clear timer

## 7. Minor perf and cleanup

- [x] 7.1 In `MainVaultView.header`, compute `apiKeyCount` and `passwordCount` once into local `let`s and pass to both `CategoryCard`s
- [x] 7.2 Audit `filteredItems` for any per-call recomputation that can be cached given the search query; keep correctness over micro-opt

## 8. Build, test, validate

- [x] 8.1 Run `./test.sh` — core tests pass including new metadata decode tests
- [x] 8.2 Run `./build.sh` — app builds clean
- [ ] 8.3 Manual smoke: unlock, add API-key with base URL + model, copy each field, toggle settings without overlay flash, close/reopen popover with revealed secret and mid-edit draft intact, lock and confirm state cleared
- [ ] 8.4 Manual compat: with an existing `keyman.vault` from the old build, unlock and confirm items load with `nil` base URL/model
- [x] 8.5 Run `openspec validate perf-state-copyable-fields` and fix any issues
