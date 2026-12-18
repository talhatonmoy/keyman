# KeyMan — Third Audit Report (Post-N1..N10 Re-Audit)

**Date:** 2026-12-18
**Scope:** Fresh microstep-by-microstep audit of the entire app after all 10 issues in `AUDIT_REPORT_2.md` were fixed.
**Status:** ✅ All 8 issues (R1–R8) fixed and verified (2026-12-18). Re-audit after the fixes found no new defects.
**Methodology:** Verified each candidate against current source, with line numbers and exact code; checked for both pre-existing defects and regressions from the N1–N10 fixes.

---

## Summary (all resolved)

| Severity | Count |
|----------|-------|
| High     | 1 |
| Medium   | 5 |
| Low      | 2 |
| **Total**| **8** |

| ID | Title | Severity |
|----|-------|----------|
| R1 | Windows `open_base_url` uses `cmd /c start` with an unvalidated URL — command injection | High |
| R2 | Tauri clipboard re-arm: an old timer clears the *new* secret early | Medium |
| R3 | Swift lock file has no heartbeat — live session looks stale after 30 minutes | Medium |
| R4 | Tauri `create_vault` never acquires the single-writer lock | Medium |
| R5 | Swift `BreachService` treats partial network failure as "safe" for 24 h | Medium |
| R6 | Swift `ModelTestService` still reads an unbounded response (Tauri side fixed) | Medium |
| R7 | Settings concurrent saves can lose changes or roll back another operation | Medium |
| R8 | Recovery sidecar is not atomic with password setup/change and is stale after backup import | Low |

---

## Remediation Summary (2026-12-18)

| ID | Fix | Verification |
|----|-----|--------------|
| R1 | `open_base_url` now parses the URL with `reqwest::Url`, rejects whitespace/control characters and non-http(s) schemes; Windows opens via `ShellExecuteW` instead of `cmd /c start`; Unix still spawns the opener directly with the URL as a single argv entry. | `cargo test -p keyman-app` passes; no `cmd /c start` path remains. |
| R2 | Clipboard arming now mints a generation token; `clear_armed_now(generation)` ignores superseded wakes, so an old timer can neither clear a newer secret early nor consume the armed state. | New unit tests `superseded_timer_wake_is_ignored` and `never_clear_leaves_nothing_armed`; `keyman-app` suite passes. |
| R3 | Swift `VaultStore.refreshLockHeartbeat()` plus a 5-minute heartbeat timer started/stopped alongside the TOTP timer, so a live unlocked session no longer looks stale. | Swift `KeyManCore`/`KeyManApp`/`KeyManTests` build; Swift suite passes. |
| R4 | `cmd_create` acquires the single-writer lock before creating and releases it on failure. Rust `lockfile::acquire` now refreshes a lock owned by the current process instead of self-conflicting. | New tests `create_vault_holds_the_single_writer_lock`, `failed_create_does_not_leak_the_lock`, `own_lock_is_refreshed_not_a_conflict`, `foreign_live_writer_is_refused`. |
| R5 | `BreachService` gained `.unknown`; failed prefixes report `.unknown` instead of `.safe`, `lastCheck` only advances on a fully successful pass, and cached lookups no longer default to `.safe`. `AppState` only records a completed check when nothing is unknown. | Swift build and executable suite pass. |
| R6 | Swift `ModelTestService` rejects bodies over 1 MiB and gained `isRemotePlaintextHTTP`, surfaced as a warning in the Swift editor. | Swift build passes; behaviour mirrors the Tauri cap added in N9. |
| R7 | Settings mutations run through a single promise chain that re-reads the latest committed state, so concurrent saves cannot send stale snapshots or roll back a sibling change. | `pnpm test:ui` 27 files / 97 tests pass; `svelte-check` clean. |
| R8 | Recovery setup writes the sidecar before committing the settings hash and rolls the sidecar back on failure; backup import clears the stale sidecar; a legacy sidecar that cannot be re-wrapped now blocks the password change with an explicit error instead of silently killing recovery. | New tests `backup_import_clears_the_stale_recovery_sidecar` and `legacy_sidecar_blocks_password_change_until_a_phrase_is_regenerated`. |

**Post-fix verification:** `cargo test --workspace` green (13 suites), `pnpm check` 0 errors, `pnpm test:ui` 27 files / 97 tests, `pnpm build` succeeds, Swift `KeyManCore`/`KeyManApp`/`KeyManTests` build and the Swift executable suite passes.

---

## R1. ✅ SOLVED — Windows `open_base_url` command injection

**File:** `src-tauri/src/main.rs:482-499` (line 494)
**Severity:** High

**Code:**
```rust
#[tauri::command]
fn open_base_url(url: String) -> CmdResult<()> {
    let trimmed = url.trim().to_string();
    if !(trimmed.starts_with("http://") || trimmed.starts_with("https://")) {
        return Err("Only http(s) URLs can be opened.".to_string());
    }
    ...
    #[cfg(windows)]
    let program = "cmd";
    #[cfg(windows)]
    let arg = format!("/c start {trimmed}");
    ...
    std::process::Command::new(program).arg(&arg).spawn()
}
```

**The microstep that is wrong:** `cmd.exe /c` parses its whole argument as a command line. `start <url>` is only safe if the URL contains no shell metacharacters. The only validation is a prefix check, so `&`, `|`, `^`, `>` and `"` pass. A base URL such as `https://example.test&calc` becomes `/c start https://example.test&calc` — `cmd` treats `&` as a command separator and spawns `calc`.

**Trigger:** On Windows, click **Open** on a credential whose base URL contains a command separator. Base URLs are user-entered and can arrive via an imported vault or backup, so a malicious shared vault can execute a command when the victim clicks Open.

**Impact:** Arbitrary command execution under the user's account on Windows.

**Fix:** Do not use `cmd /c start` for URLs. Use the shell API directly, e.g. `ShellExecuteW` with `SW_SHOWNORMAL`, or validate strictly (`url::Url` parse + scheme + no whitespace/control/metacharacters) and pass the URL as a separate quoted argument. At minimum reject whitespace and control characters; strict URL parsing is safer.

---

## R2. ✅ SOLVED — Tauri clipboard: an old clear timer clears the new secret early

**File:** `src-tauri/src/os.rs:111-136` (especially 114-115); callback wired in `src-tauri/src/main.rs:188-197` and `secret_clear_wake`
**Severity:** Medium

**Code:**
```rust
fn arm(&mut self, text: String, seconds: u64, wake_main_thread: Box<dyn FnOnce() + Send + 'static>) {
    // Any previous timer becomes harmless: it only clears content equal to
    // what it armed, and a newer copy has replaced that content.
    self.armed = None;
    self.timer = None; // detach; the old timer no-ops on wake
    if seconds == 0 { return; }
    self.timer = Some(std::thread::spawn(move || {
        std::thread::sleep(std::time::Duration::from_secs(seconds));
        wake_main_thread();
    }));
    self.armed = Some(text);
}

pub fn clear_armed_now(&mut self) {
    if let Some(expected) = self.armed.take() {
        if let Some(board) = self.clipboard.as_mut() {
            if let Ok(current) = board.get_text() {
                if current == expected { let _ = board.set_text(String::new()); }
            }
        }
    }
}
```

**The microstep that is wrong:** the old thread is detached and its wake closure calls `clear_armed_now()` with no identity. `clear_armed_now` reads the shared `self.armed`, which now holds the newest secret. So the old timer cannot distinguish "my secret" from "the replacement secret".

**Trigger:**
1. Copy secret A with a 30 s timer. `armed = A`, timer T1 sleeps 30 s.
2. 10 s later copy secret B. `armed = B`; T2 sleeps 30 s (due at t=40 s).
3. T1 wakes at t=30 s, calls `clear_armed_now()`, takes `armed = B`, and the clipboard currently equals B → **B is cleared at t=30 s**, 10 s too early.
   If the clipboard was replaced by a non-secret in between, T1 still consumes `armed = B` without clearing, and T2 later becomes a no-op.

**Impact:** The configured clear timeout is not honored; the most recent secret can be wiped early (breaking the user's paste) or the armed timer state can be consumed by a stale timer. Also every re-copy leaves an old sleeping thread.

**Fix:** Give each arm a monotonically increasing generation/token; the wake closure must carry it and `clear_armed_now(generation)` must only clear when the token still matches the current generation. Example: store `armed_generation: u64`, increment on arm; pass the generation into the wake closure; ignore the wake when `generation != self.armed_generation`.

---

## R3. ✅ SOLVED — Swift lock file has no heartbeat — a live session looks stale after 30 minutes

**Files:** `Sources/KeyManCore/VaultStore.swift:76-145` (`acquireLock`, `writeLockFile`), `Sources/KeyMan/AppState.swift` (lock timer around 1065)
**Severity:** Medium

**Evidence:** `writeLockFile()` is called only from `acquireLock()` (lines 84 and 98; `breakStaleLock` calls it at 134). There is no periodic refresh while the vault is unlocked. The Tauri shell has `start_auto_lock_watchdog` refreshing the lock every 300 s, but Swift does not.

**What happens:** A lock created at unlock carries that timestamp forever. After 30 minutes another Swift or Tauri instance sees `Date().timeIntervalSince(timestamp) > 1800` and treats the lock as stale (`hasStaleLock()`/`acquireLock` both use this), then allows a stale-lock break even though the first instance is still alive and unlocked.

**Trigger:** Keep the Swift app unlocked for more than 30 minutes; start a second instance. It reports a stale lock, and if the user confirms breaking it, two writers can operate on one vault.

**Impact:** Single-writer protection weakens after 30 minutes; concurrent writes and vault corruption become possible.

**Fix:** Add a heartbeat timer while unlocked (e.g. every 5 minutes) that rewrites/refreshes the lock timestamp, mirroring the Tauri watchdog; or treat a live PID as in-use regardless of timestamp (less robust if PID is reused).

---

## R4. ✅ SOLVED — Tauri `create_vault` never acquires the single-writer lock

**Files:** `crates/keyman-core/src/commands.rs:47-52`, `crates/keyman-core/src/store.rs:248`, `src-tauri/src/main.rs:93-97`
**Severity:** Medium

**Code:**
```rust
pub fn cmd_create(store: &mut VaultStore, master_password: &str) -> Result<(), CommandError> {
    store.create(master_password).map_err(CommandError::from)?;
    Ok(())
}
```
`VaultStore::create` writes the vault and sets the session but never calls `acquire_lock()`. `AppState.createVault` in Swift *does* acquire a lock, but the Tauri path does not.

**What happens:** After first-run vault creation in the Tauri app, no `keyman.lock` is held by the creating instance. A second instance can unlock and acquire the lock while the first instance is still writing.

**Trigger:** Create a vault in the Tauri app (first run), then launch/use a second instance or another writer.

**Impact:** Concurrent vault writes, the exact hazard the single-writer lock exists to prevent.

**Fix:** Acquire the lock before creating (or immediately after successful creation) and release on failure, mirroring `cmd_unlock`. E.g. acquire before `store.create`, release and return error if `create` fails.

---

## R5. ✅ SOLVED — Swift `BreachService` treats partial network failure as "safe" for 24 hours

**File:** `Sources/KeyManCore/BreachService.swift:30-71`
**Severity:** Medium

**Code:**
```swift
for prefix in prefixSet {
    ...
    do {
        let (data, _) = try await session.data(from: url)
        ...
        for (itemID, suffix) in entries { ... cache[...] = status }
    } catch {
        // Network error — leave results empty for this prefix
    }
}
self.lastCheck = Date()
return results
```

**What happens:** A failing prefix adds nothing to `cache`, but `lastCheck` is set anyway. On the next check within 24 h:
```swift
if let lastCheck, Date().timeIntervalSince(lastCheck) < cacheTTL, !cache.isEmpty {
    return mapResults(from: cache, items: items)
}
```
`mapResults` returns `cache[key] ?? .safe`, so items from the failed prefix are reported **safe** even though the check never succeeded, and the failure is suppressed for 24 hours. If *all* prefixes fail, `cache` is empty so the next call retries (good), but as soon as any prefix succeeds the failed ones are silently classified safe.

**Trigger:** Network glitch or provider outage for one HIBP range during a check with multiple prefixes.

**Impact:** False "no passwords found in breaches" result and no retry for failed prefixes, for up to 24 hours.

**Fix:** Track per-prefix success; only set `lastCheck` when all prefixes succeeded, or store failures so `mapResults` returns an unknown/error state instead of `.safe` and retries failed prefixes next time.

---

## R6. ✅ SOLVED — Swift `ModelTestService` still reads an unbounded response (Tauri side fixed)

**Files:** `Sources/KeyManCore/ModelTestService.swift:133-160` (line 139), `isValidBaseURL` lines 62-71; Swift editor `Sources/KeyMan/Views.swift` base URL field
**Severity:** Medium

**Code:**
```swift
(data, response) = try await session.data(for: request)   // no size cap
```
The Tauri `test_model` was capped at 1 MiB in the N9 fix, but the Swift implementation uses `URLSession.data(for:)` and buffers the whole body. The extracted provider message is truncated to 1200 characters only after buffering.

Also, Swift `ModelTestService.isValidBaseURL` accepts `http://` (same as Rust), but the Swift editor has no warning for a remote plaintext base URL (the Tauri editor got one in N9).

**Trigger:** (a) A provider/proxy returns a very large response body; (b) user enters a remote `http://` base URL in the Swift app.

**Impact:** (a) Memory exhaustion / UI stall in the app; (b) API key sent in cleartext without warning.

**Fix:** Use a byte-limited read (e.g. `URLSession.bytes(for:)` loop with a 1 MiB cap) and add the same non-loopback `http://` warning in the Swift editor.

---

## R7. ✅ SOLVED — Settings concurrent saves can lose changes or roll back another operation

**File:** `src/features/settings/SettingsView.svelte:239-263`
**Severity:** Medium

**Code:**
```ts
async function persistSetting(operation, changes, successMessage) {
  if (!settings || pending(operation)) return;
  const previous = settings;
  const next = { ...settings, ...changes };
  pendingOperations[operation] = true;
  settings = next;
  try {
    await updateSettings(next);
    operationSuccess(operation, successMessage);
  } catch (cause) {
    settings = previous;
    ...
  } finally {
    pendingOperations[operation] = false;
  }
}
```

**What happens:** The pending guard is per-operation key (`theme`, `autolock`, `clipboard`, `categories`, `backup-folder`). Two *different* settings changes can run concurrently. Both send complete `VaultSettings` objects. Because each call captures `previous`/`next` at its own start, interleaved requests can reach the backend out of order (last writer wins with an older snapshot), and if one fails it restores `previous`, potentially discarding a successful change made by the other operation.

**Trigger:** Change Auto-lock and Clear clipboard (or theme/categories) quickly while the first save is still in flight.

**Impact:** One of the two user changes can be silently lost, or a failed save can revert the other successful change.

**Fix:** Serialize all settings mutations through a single queue/mutex, or merge the response of each update only for its own field and send a patch (not the whole object) to the backend.

---

## R8. ✅ SOLVED — Recovery sidecar is not atomic with password setup/change and is stale after backup import

**Files:** `crates/keyman-core/src/commands.rs:152-166`, `crates/keyman-core/src/store.rs:210-242, 336-360, 558-...`
**Severity:** Low

**Issues:**
1. `cmd_setup_recovery_phrase` persists the new `recovery_seed_hash` via `update_settings` **before** writing the sidecar. If the sidecar write fails (disk full, permissions), the vault now claims a recovery phrase exists while `keyman.recovery` is missing or old; the operation reports an error but state is inconsistent.
2. `VaultStore.import_backup` replaces the vault (and its recovery hash) but never updates/removes the recovery sidecar. The old sidecar still wraps the old master password under the old seed, so any recovery phrase for the imported vault cannot work, and a stale phrase for the old vault is left behind.
3. Legacy sidecars written before the N3 fix contain only `wrappedMasterPassword` and no `wrappedSeed`. `change_master_password` cannot re-wrap them and leaves the stale sidecar untouched, so the N3 fix does not cover upgraded users with a pre-existing sidecar.

**Trigger:** Sidecar write failure during setup; importing a backup into a vault that had a recovery phrase; changing the master password on a vault whose sidecar predates the `wrappedSeed` field.

**Impact:** Recovery phrase silently stops working after those operations.

**Fix:** Write sidecar first (or roll back settings hash) for setup; update/clear sidecar on backup import; for legacy sidecars, either migrate them by requiring the phrase to be regenerated or return an explicit error when re-wrapping is impossible.

---

## Verification

- R1/R2/R3/R4/R5/R6/R7/R8 checked against current source with line numbers shown.
- Suite status at this audit: `cargo test --workspace` green, `pnpm check` clean, `pnpm test:ui` 27 files / 97 tests passed, Swift `KeyManCore`/`KeyManApp`/`KeyManTests` build, Swift executable suite passes. These issues are in untested or platform-specific paths.
