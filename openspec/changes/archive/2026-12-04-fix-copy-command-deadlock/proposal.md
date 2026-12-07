# Proposal

## Why

Every clipboard-secret command (`copy_item_secret`, `copy_key`) double-locks the shared `VaultStore` mutex on the main thread: the command body takes `state.store.lock()` and then calls `clipboard_clear_seconds(&state)`, which locks the same non-reentrant `std::sync::Mutex` again. The thread blocks on itself forever, the main/UI thread freezes, and the entire app hangs irrecoverably on the first copy action. A process sample of the hanging app confirmed the stack: `copy_key` → `clipboard_clear_seconds` → `pthread_mutex_firstfit_lock_wait`.

## What Changes

- Refactor `clipboard_clear_seconds` to read settings from an already-locked store (accept `&VaultStore` or return the value before locking) so nested locking becomes structurally impossible.
- Fix `copy_item_secret` and `copy_key` in `src-tauri/src/main.rs` to lock the store exactly once per invocation.
- Add a regression guard: an audit test/pattern check that clipboard commands never nest `store.lock()` calls, so the deadlock cannot silently return.
- Verify copy actions work in the dev runtime and that the hang is gone.

## Capabilities

### New Capabilities

- `command-lock-safety`: Native Tauri command handlers must never re-enter or nest locks on shared state (the `VaultStore` mutex) from the same thread; clipboard and other commands that need both settings and secrets take the lock once and pass the guarded reference inward.

### Modified Capabilities

- `quick-wins`: The existing "primary secret copy" / clipboard-safe copy behavior requirement now carries the added constraint that copy operations must not deadlock the main thread when resolving settings alongside secrets.

## Impact

- `src-tauri/src/main.rs`: `clipboard_clear_seconds`, `copy_item_secret`, `copy_key` — lock-nesting refactor only; no behavior, API shape, or clipboard-clearing policy changes.
- Rust test coverage for lock discipline; no frontend changes, no vault schema changes.
- Fixes the app-hanging defect observed in both `pnpm tauri dev` and the built KeyMan.app.
