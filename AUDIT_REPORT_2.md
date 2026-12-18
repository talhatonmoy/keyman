# KeyMan — Second Audit Report (Post-Remediation Pass)

**Date:** 2026-12-18
**Scope:** Full re-audit of the entire application after all 25 issues in `AUDIT_REPORT.md` were remediated.
**Status:** ✅ All 10 issues (N1–N10) fixed and verified (2026-12-18).
**Methodology:** Microstep-by-microstep re-review of every source file, with emphasis on (a) defects not covered by the first audit, and (b) **regressions introduced by the remediation changes themselves**.
**Relation to first report:** `AUDIT_REPORT.md` documented 25 issues, all now marked solved. This report documents **10 new issues** found in the same code after those fixes. Nothing here duplicates an already-closed item.

---

## Executive Summary

| Severity | Count |
|----------|-------|
| Critical | 1 |
| High     | 3 |
| Medium   | 5 |
| Low      | 1 |
| **Total**| **10** |

**Three of the ten findings are regressions I introduced while fixing the first report's issues.** They are flagged explicitly below and should be treated as urgent, because the first report's "✅ SOLVED" status for those items is not accurate as shipped.

| ID | Title | Severity | Regression? |
|----|-------|----------|-------------|
| N1 | `atomic_write` temp filename collision can corrupt or destroy the vault | Critical | No |
| N2 | Swift unlock is now lock-out-able with no recovery path; wrong password leaks a lock | High | **Yes (M7 fix)** |
| N3 | `change_master_password` never re-wraps the recovery sidecar — phrase silently dies | High | No |
| N4 | Touch ID unlock can never trigger (guard reads an empty vault) | High | No |
| N5 | `cmd_unlock` swallows lock failure; no break-stale-lock UI despite documented promise | Medium | No |
| N6 | `createdAtDesc` sorts by `updatedAt` — duplicate of "Recently updated" | Medium | No |
| N7 | `mostUsed` never receives counts — degrades to alphabetical | Medium | No |
| N8 | Editor "Favorite" checkbox can never un-favorite | Medium | No |
| N9 | `test_model` reads an unbounded response body and allows plaintext HTTP | Medium | No |
| N10 | `recoverySeedHash` TypeScript type is now wrong for the base64 wire format | Low | **Yes (C3 fix)** |

---

## Remediation Summary (2026-12-18)

All 10 findings below are fixed. Key changes:

| ID | Fix | Verification |
|----|-----|--------------|
| N1 | `lockfile::atomic_write` now creates a unique `.name.<pid>.<seq>.tmp` via `create_new` and never uses `set_extension("tmp")`. | New `lockfile` unit test asserts sibling files with the same stem get distinct temp paths; full Rust suite passes. |
| N2 | `VaultStore.unlock` acquires the lock after successful decrypt (wrong password cannot leak it); `acquireLock` accepts the current process's own lock; `AppState` prompts to break stale locks before create/unlock/recovery and releases the lock on a failed attempt. | Swift `KeyManCore`, `KeyManApp`, `KeyManTests` build; Swift executable suite passes. |
| N3 | Recovery sidecar now also stores `wrappedSeed` encrypted under the current master password; `change_master_password` re-wraps the sidecar after re-keying. | New Rust test `recovery_phrase_still_works_after_master_password_change` passes. |
| N4 | `attemptBiometricUnlock` no longer reads `vault.settings.touchIDEnabled` (empty before unlock); it relies on the biometric Keychain entry's presence. | Swift app builds; existing Touch ID setup/delete paths unchanged. |
| N5 | `cmd_unlock` acquires the lock and releases it on failed unlock; new `cmd_break_stale_lock` + Tauri `break_stale_lock` command; `App.svelte` prompts to break a stale lock and retries unlock/recovery. | New Rust tests for stale-lock break and wrong-password lock release; new `tests-ui/stale-lock.test.ts` passes. |
| N6 | Projection now includes `createdAt`; `sortDetails("createdAtDesc")` sorts on it. | New ordering test asserts createdAt ordering distinct from updatedAt. |
| N7 | `sortDetails("mostUsed")` uses `viewCount + copyCount` directly; removed unused `counts` parameter. | New ordering test ranks a high-usage item above an alphabetically earlier item. |
| N8 | Rust editor save now uses `draft.is_favorite`; Swift `upsert` gained `preserveFavorite:` and `AppState.save` passes `false`. | New Rust editor test asserts un-favorite; Swift suite still passes its explicit upsert/favorite tests. |
| N9 | `test_model` reads at most 1 MiB via `take`; Editor warns for remote plaintext `http://` base URLs. | New editor UI test asserts warning for remote HTTP and none for loopback. |
| N10 | `VaultSettings.recoverySeedHash` TS type corrected to `string \| null`. | `svelte-check` clean. |

---

## CRITICAL

### N1. ✅ SOLVED — `atomic_write` temp filename collision can corrupt or destroy the vault

**File:** `crates/keyman-core/src/lockfile.rs:184-196`
**Severity:** Critical
**Type:** Pre-existing (not a regression)

**Code:**
```rust
pub fn atomic_write(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    use std::io::Write;
    let mut tmp = path.to_path_buf();
    tmp.set_extension("tmp");          // <-- collision source
    {
        let mut f = fs::File::create(&tmp)?;   // truncates any in-flight sibling write
        f.write_all(bytes)?;
        f.sync_all()?;
    }
    fs::rename(&tmp, path)
}
```

**The microstep that is wrong:** `Path::set_extension("tmp")` **replaces** the existing extension rather than appending. It derives the temp name from the file stem only, so every file sharing a stem maps to the same temp path.

All three of the app's core files live in one directory and share the stem `keyman`:

| Target path | `set_extension("tmp")` result |
|---|---|
| `keyman.vault` | `keyman.tmp` |
| `keyman.lock` | `keyman.tmp` |
| `keyman.recovery` | `keyman.tmp` |

Verified empirically with a standalone Rust reproduction of the exact function: all three resolve to `keyman.tmp`.

**What actually happens:** two writers that target different files interleave on one shared temp path.

1. Writer A (vault save) creates `keyman.tmp` and writes the encrypted vault bytes.
2. Writer B (lock write) calls `File::create("keyman.tmp")`, **truncating A's bytes**, and writes `pid=…\ntimestamp=…`.
3. Writer A renames `keyman.tmp` → `keyman.vault`. **The vault file now contains lock-file text.**
4. Writer B's rename fails with `ENOENT` because the temp file is gone.

A second observed variant: B renames first, so A's rename fails and the vault file is never written at all.

**Trigger scenario:** The repository explicitly supports running the Swift app and the Tauri app against one vault ("Side-by-side coexistence with the Swift app (distinct bundle ids, one-writer lock)" — `docs/parity-checklist.md:25`). The Swift app writes `keyman.lock` via its own `writeLockFile()`; the Tauri app writes `keyman.vault` via this `atomic_write`. Both use the same `keyman.tmp` name in the same directory, with no cross-process mutex. Any overlapping write pair corrupts the vault. Within a single Tauri process the store mutex serializes writes, so this is a cross-process hazard only — which is precisely the supported scenario.

**Impact:** Vault corruption or silent loss of the most recent save. The corrupted `keyman.vault` will not decrypt (`envelope::decrypt` fails authentication), and the user has no in-app signal that the file is now lock-file text. Recovery depends on the `.vault.bak` rotation, which may itself be stale.

**Fix:** Make the temp name unique per target and per process, and never derive it by replacing the extension:

```rust
pub fn atomic_write(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    use std::io::Write;
    let mut tmp = path.as_os_str().to_owned();
    tmp.push(format!(".{}.{}.tmp", std::process::id(), NEXT_TMP.fetch_add(1, Ordering::Relaxed)));
    let tmp = PathBuf::from(tmp);
    {
        let mut f = fs::File::create(&tmp)?;
        f.write_all(bytes)?;
        f.sync_all()?;
    }
    fs::rename(&tmp, path)
}
```

This matches the approach already used correctly in `src-tauri/src/app_preferences.rs:131-164`, which builds a unique `.app-preferences.<pid>.<n>.tmp` name in the destination directory.

---

## HIGH

### N2. ✅ SOLVED — Swift unlock is now lock-out-able with no recovery path; wrong password leaks a lock

**Files:** `Sources/KeyMan/AppState.swift:298-306`, `Sources/KeyManCore/VaultStore.swift:142-149`
**Severity:** High
**Type:** **REGRESSION introduced by the M7 fix in `AUDIT_REPORT.md`**

**Code I added:**
```swift
// Sources/KeyMan/AppState.swift — AppState.unlock
runBusy("Unlocking vault...") {
    try store.acquireLock()                                  // <-- added
    let payload = try store.unlock(masterPassword: masterPassword)
    ...
}
```

**What should happen:** The single-writer lock should prevent two instances writing at once, while a stale lock left by a crashed instance should be breakable after user confirmation — the behaviour `VaultStore.breakStaleLock()` exists to provide.

**What actually happens — two distinct defects:**

**(a) Permanent lock-out after a crash.** `acquireLock()` throws `VaultStoreError.staleLockFile` when it finds a lock whose process is dead or whose timestamp is older than 30 minutes (`VaultStore.swift:94-105`). I added this as a hard `try` inside `unlock`. Searching all of `Sources/` and `Tests/` for `breakStaleLock`, `staleLockFile`, or `vaultInUse` returns **only the definitions in `VaultStore.swift` — there is no caller anywhere in the app.** So a user whose previous session crashed is permanently blocked at the unlock screen with an error message and no way to proceed.

**(b) A wrong password leaks the lock.** `acquireLock()` now runs *before* `store.unlock(masterPassword:)`. If the password is wrong, `store.unlock` throws and `runBusy`'s failure path only sets `errorMessage` — it never calls `releaseLock()`. The only `releaseLock()` call in the app is in `applicationWillTerminate` (`KeyManApp.swift:76`). So one mistyped password leaves a live lock file that no unlocked session owns. A second instance is refused; if the process then exits, it leaves a stale lock — which, per (a), is unbreakable.

**Trigger:** (a) Force-quit or crash the app while unlocked, relaunch, try to unlock. (b) Type a wrong password once, then try to open a second instance or relaunch.

**Impact:** Users can be permanently locked out of their vault with no in-app recovery, including when they know the correct master password. This is a worse outcome than the M7 issue it replaced (concurrent writers, which the `.vault.bak` rotation partially mitigated).

**Fix:** Restore best-effort acquisition and add a real break path:

```swift
// AppState.unlock
runBusy("Unlocking vault...") {
    let payload = try store.unlock(masterPassword: masterPassword)
    try store.acquireLock()          // after successful decrypt
    return payload
}
```

On `VaultStoreError.staleLockFile`, present a confirmation alert and call `store.breakStaleLock()`. On any failure after acquiring, call `store.releaseLock()` before propagating the error.

Note also that `VaultStore.unlock` now calls `try? acquireLock()` (`VaultStore.swift:148`), which swallows the error and is therefore a no-op — it should be removed to avoid implying protection that does not exist.

---

### N3. ✅ SOLVED — `change_master_password` never re-wraps the recovery sidecar — the phrase silently dies

**Files:** `crates/keyman-core/src/store.rs:210-219, 320-334`, `crates/keyman-core/src/commands.rs:116-120, 135-148`
**Severity:** High
**Type:** Pre-existing

**The microstep that is wrong:** `write_recovery_sidecar(seed)` wraps `self.password` under the recovery-seed key and writes it to `keyman.recovery`. It is called from exactly one place — `cmd_setup_recovery_phrase` (`commands.rs:144`):

```rust
// crates/keyman-core/src/commands.rs
pub fn cmd_change_master_password(store: &mut VaultStore, new_password: &str)
    -> Result<(), CommandError> {
    store.change_master_password(new_password).map_err(CommandError::from)
}
```

`change_master_password` re-derives a key from the **new** password, re-encrypts the vault, and sets `self.password = new_password` — but it never touches the sidecar. The sidecar keeps the **old** password wrapped under the same seed.

**What actually happens:** After a password change, recovery unlock unwraps the stale sidecar, obtains the *old* password, and passes it to `read_vault_payload`. The vault is now sealed under the new password, so decryption fails and the command returns `InvalidIdentity`. The seed-derived fallback credential also fails, because it was never the vault password for a password-created vault.

**Trigger:** Settings → Security → Change master password. The UI reports success. Later, the user forgets the new password and enters their 12-word phrase — it is rejected as not matching the vault.

**Impact:** The recovery phrase becomes silently non-functional immediately after a master-password change, and the user receives no warning at the moment the guarantee is broken. If they then forget the new password, the vault is unrecoverable. The only fix requires being *already unlocked* to generate a new phrase, which is exactly the state the user is not in.

**Fix:** Re-wrap the sidecar whenever the master password changes. Either hold the current recovery seed in settings and rewrite on change, or reject the operation:

```rust
pub fn change_master_password(&mut self, new_password: &str) -> Result<(), StoreError> {
    // ... existing length/session checks and re-key ...
    self.password = Some(new_password.to_string());
    self.cached_salt = Some(salt);
    self.cached_key = Some(key);
    self.save()?;
    self.refresh_recovery_sidecar()   // re-wrap under stored seed, or delete if absent
}
```

At minimum, surface a warning in the UI that the existing recovery phrase must be regenerated.

---

### N4. ✅ SOLVED — Touch ID unlock can never trigger

**Files:** `Sources/KeyMan/AppState.swift:796-807`, `Sources/KeyMan/KeyManApp.swift:110-115`
**Severity:** High
**Type:** Pre-existing

**Code:**
```swift
// AppState.swift:796
func attemptBiometricUnlock(account: String) async {
    guard vault.settings.touchIDEnabled, BiometricAuth.isAvailable() else { return }
    guard let password = await BiometricAuth.readBiometricSecret(account: account) else { return }
    await MainActor.run { self.unlock(masterPassword: password) }
}
```

**The microstep that is wrong:** the guard reads `vault.settings.touchIDEnabled`, but `vault` is `@Published var vault = VaultPayload.empty()` (`AppState.swift:24`). Before unlock, `vault` is the empty default, whose `settings` are `VaultSettings.defaults` with `touchIDEnabled: false`. The real setting lives in the encrypted vault, which by definition is not loaded yet.

**What actually happens:** `attemptBiometricUnlockIfNeeded()` runs from `applicationDidFinishLaunching` (`KeyManApp.swift:110-115`), i.e. before any unlock. The guard therefore always sees `false` and returns immediately.

**Verification:** `touchIDEnabled` is read at exactly one site in `Sources/KeyMan/` — this guard at line 796. Its only writes are inside `setTouchIDEnabled`, which requires `store.password` to be non-nil, i.e. an already-unlocked vault.

**Trigger:** Enable Touch ID in Settings → Security, lock the vault, relaunch the app. The Touch ID prompt never appears; the app falls through to the password screen.

**Impact:** The Touch ID unlock feature is entirely non-functional. Users who enabled it believe their vault opens biometrically and are silently given a password prompt instead.

**Fix:** Persist the flag outside the encrypted vault (e.g. `UserDefaults`, alongside `unlockAutomatically`) and read it in the guard, or read it from the Keychain item's presence:

```swift
guard UserDefaults.standard.bool(forKey: "touchIDEnabled"),
      BiometricAuth.isAvailable() else { return }
```

---

## MEDIUM

### N5. ✅ SOLVED — `cmd_unlock` swallows lock failure; no break-stale-lock UI despite the documented promise

**Files:** `crates/keyman-core/src/commands.rs:54-58`, `docs/keyman-tauri-guide.md:24-25`
**Severity:** Medium

**Code:**
```rust
pub fn cmd_unlock(store: &mut VaultStore, master_password: &str) -> Result<(), CommandError> {
    store.unlock(master_password).map_err(CommandError::from)?;
    store.acquire_lock().ok();   // best-effort; error discarded
    Ok(())
}
```

**What happens:** `.ok()` discards `VaultInUse` and `StaleLockFile` alike. The store ends up unlocked with no lock held, so a second instance that acquires the lock can write concurrently — the exact condition the lock exists to prevent.

Compounding this, `VaultStore::break_stale_lock()` (`store.rs:191`) has **no caller anywhere in `src-tauri/`**, and no UI surfaces a stale-lock prompt. The user guide nonetheless states: *"A stale lock from a crashed instance is detected and requires confirmation before it is broken."* That confirmation flow does not exist.

**Trigger:** Crash the Tauri app while unlocked, relaunch. Unlock succeeds silently without holding the lock; a second instance can then acquire it and both write.

**Impact:** Documented safety guarantee is not implemented; concurrent-writer window.

**Fix:** Propagate `StaleLockFile` to the frontend and add a confirmation dialog that calls a new `break_stale_lock` Tauri command. For `VaultInUse`, return the error so the UI can explain that another instance holds the vault.

---

### N6. ✅ SOLVED — `createdAtDesc` sorts by `updatedAt` — duplicates "Recently updated"

**File:** `src/lib/api.ts:141-142`
**Severity:** Medium

**Code:**
```typescript
case "createdAtDesc":
  return b.updatedAt.localeCompare(a.updatedAt);
```

**What happens:** The "Recently created" option compares `updatedAt`, making it byte-for-byte identical to `updatedAtDesc`. The root cause is that `CredentialPublicDetails` (`crates/keyman-core/src/projection.rs:25-43`) exposes `updated_at` but not `created_at`, so the frontend has nothing correct to sort by.

The Swift app sorts this case by `$0.createdAt > $1.createdAt` (`AppState.swift:246-247`), so the two implementations disagree.

**Why the existing test misses it:** `tests-ui/ordering.test.ts` never asserts the `createdAtDesc` result — the "favorites float to top" loop only checks position 0, and the explicit expectations cover `updatedAtDesc`, `nameAsc`, `nameDesc`, and `mostUsed`.

**Trigger:** Select "Recently created" in the Tauri sort menu.

**Impact:** A sort option that silently does something else; cross-implementation parity break.

**Fix:** Add `createdAt` to the projection and sort on it; add an explicit `createdAtDesc` assertion to the ordering test.

---

### N7. ✅ SOLVED — `mostUsed` never receives counts — degrades to alphabetical

**Files:** `src/lib/api.ts:129-148`, `src/features/credentials/MainView.svelte:60`
**Severity:** Medium

**Code:**
```typescript
export function sortDetails(details, order, counts?: Map<string, {view:number; copy:number}>) {
  ...
  case "mostUsed": {
    const ua = counts?.get(a.id);      // counts is always undefined here
    const useA = (ua?.view ?? 0) + (ua?.copy ?? 0);
```

**Call site:**
```typescript
// MainView.svelte:60 — only two arguments passed
const visible = $derived(sortDetails(filterDetails(details, {...}), sortOrder));
```

**What happens:** `counts` is optional and never supplied, so every item scores `0 + 0 = 0`. The comparator falls through to `nameCmp`, making "Most used" identical to "Name A–Z".

This is avoidable: `CredentialPublicDetails` already carries `viewCount` and `copyCount` (`projection.rs:37-38`), which `cmd_list_public_details` populates. The `counts` parameter is redundant and misleading.

**Why the existing test passes anyway:** the fixture's alphabetical order and popularity order happen to coincide, so `["Alpha","Middle","Note One","Zebra"]` is asserted without distinguishing the two modes.

**Trigger:** Select "Most used" in the Tauri sort menu.

**Impact:** A sort option that does not sort by usage.

**Fix:** Drop the `counts` parameter and read `a.viewCount + a.copyCount` directly; add a test where popularity order differs from alphabetical order.

---

### N8. ✅ SOLVED — Editor "Favorite" checkbox can never un-favorite

**Files:** `crates/keyman-core/src/commands.rs:473`, `Sources/KeyManCore/VaultStore.swift:298`
**Severity:** Medium

**Code:**
```rust
item.is_favorite = draft.is_favorite || item.is_favorite;
```
```swift
updated.isFavorite = item.isFavorite || existing.isFavorite
```

**What happens:** The editor exposes a Favorite checkbox (`EditorView.svelte:391`). Unchecking it sends `isFavorite: false`. The OR with the existing value keeps `true`. The same OR exists in Swift, so this is a cross-implementation bug rather than a port error.

The `cmd_toggle_favorite` command does invert correctly, so un-favoriting is only possible from the detail view's star button.

**Trigger:** Open a favorited credential in the editor, uncheck "Favorite", save. The item stays favorited.

**Impact:** The editor checkbox is misleading; users must discover the separate star control.

**Fix:** Honour the draft value for an explicit edit (`item.is_favorite = draft.is_favorite`) and keep the OR only on the merge path, or drop the checkbox from the editor in favour of the star.

---

### N9. ✅ SOLVED — `test_model` reads an unbounded response body and allows plaintext HTTP

**Files:** `src-tauri/src/main.rs:406-409`, `crates/keyman-core/src/modeltest.rs:45-64`
**Severity:** Medium

**Code:**
```rust
let body = response
    .bytes()                       // no size cap
    .map_err(|_| mt::ModelTestError::InvalidResponse.to_string())?;
```

**What happens (a) — unbounded read:** `response.bytes()` buffers the entire response with no limit. `provider_error_message` caps the *extracted message* at 1200 characters (`modeltest.rs:141`), but only after the whole body is in memory. The 30-second resource timeout bounds duration, not size.

**What happens (b) — plaintext HTTP:** `is_valid_base_url` accepts both `http://` and `https://`. A base URL using `http://` sends `Authorization: Bearer <key>` in cleartext. This is intentional for local gateways (`http://127.0.0.1:11434/v1` is an explicit test case), but nothing warns the user when a *remote* host is used over plaintext.

Redirect handling itself is acceptable: reqwest's default policy strips `Authorization` on cross-host redirects (verified in `reqwest-0.12.28/src/redirect.rs:239-252`).

**Trigger:** (a) A misconfigured or hostile endpoint returns a very large body. (b) A user pastes an `http://` provider URL.

**Impact:** (a) Potential memory exhaustion / UI freeze in the app process. (b) API key exposure on the network path.

**Fix:** Stream with a byte cap (e.g. 1 MiB) before buffering, and warn in the editor when a non-loopback base URL uses `http://`.

---

## LOW

### N10. ✅ SOLVED — `recoverySeedHash` TypeScript type is now wrong for the base64 wire format

**File:** `src/lib/api.ts:38`
**Severity:** Low
**Type:** **REGRESSION introduced by the C3 fix in `AUDIT_REPORT.md`**

**Code:**
```typescript
export interface VaultSettings {
  ...
  recoverySeedHash: number[] | null;   // <-- stale
  ...
}
```

**What happens:** The C3 fix changed the Rust wire format for `recoverySeedHash` from a JSON integer array to a base64 **string**, matching Swift's `Data` encoding. The TypeScript interface still declares `number[] | null`.

No runtime failure occurs today: nothing in the frontend reads the field, and `persistSetting` (`SettingsView.svelte:236-252`) round-trips whatever Rust returned, which the Rust `base64_opt` decoder accepts. The type is simply a lie that will produce a confusing runtime value for the next developer who touches it.

**Impact:** Type-correctness defect; latent source of a future bug.

**Fix:** `recoverySeedHash: string | null;`

---

## Verification Performed

All findings above were checked against the working tree, not from memory:

- **N1** — reproduced with a standalone Rust program using a verbatim copy of `atomic_write`; confirmed all three paths collapse to `keyman.tmp`, and that concurrent writes produce either a missing vault file or lock text inside `keyman.vault`.
- **N2** — confirmed by exhaustive search that `breakStaleLock` / `staleLockFile` / `vaultInUse` have no callers in `Sources/KeyMan/`, and that `releaseLock()` appears only in `applicationWillTerminate`.
- **N3** — confirmed `write_recovery_sidecar` has exactly one call site (`cmd_setup_recovery_phrase`).
- **N4** — confirmed `touchIDEnabled` has exactly one read site (the guard) and that `vault` is `VaultPayload.empty()` at launch.
- **N5** — confirmed `break_stale_lock` has no caller in `src-tauri/`.
- **N6 / N7** — confirmed the comparator bodies and the two-argument call site; confirmed the existing ordering test never asserts `createdAtDesc` and cannot distinguish `mostUsed` from alphabetical.
- **N8** — confirmed both the Rust and Swift OR expressions.
- **N9** — confirmed the `.bytes()` call has no cap; verified reqwest's cross-host `Authorization` stripping in the vendored source.
- **N10** — confirmed the interface field against the Rust `base64_opt` encoder.

Test suites at the time of this audit were green (`cargo test --workspace`, `pnpm test:ui` 26 files / 94 tests, `pnpm check` clean, Swift executable suite passing), which is consistent with these defects living in untested paths.
