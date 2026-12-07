# Design

## Context

`copy_item_secret` and `copy_key` in `src-tauri/src/main.rs` acquire `state.store.lock()` and then call `clipboard_clear_seconds(&state)`, which acquires the same non-reentrant `std::sync::Mutex` again on the same thread. The main/UI thread runs IPC handlers, so the first copy action freezes the entire app permanently. A process sample confirmed the blocked stack at `pthread_mutex_firstfit_lock_wait` under `clipboard_clear_seconds`.

## Goals / Non-Goals

**Goals:**
- Single lock acquisition per clipboard command invocation.
- Structural prevention: make nested locking unrepresentable at the call sites rather than relying on discipline alone.
- Automated regression guard.

**Non-Goals:**
- No change to clipboard-clear timing, policy, or the `copy_*` IPC contracts.
- No change to other commands that already lock correctly (e.g. `test_model`).

## Decisions

### 1. Make `clipboard_clear_seconds` take the already-locked store

Change its signature from `(&tauri::State<AppState>) -> u64` to `(&VaultStore) -> u64`. Callers that already hold the lock pass `&store`; nothing else changes. This removes the only way a copy command could re-enter the lock.

**Alternative considered:** read the seconds before locking in each command. Rejected because the lock would then be taken twice sequentially (two separate acquisitions), which is racy under concurrent commands and relies on per-call-site discipline; passing the guarded reference makes double locking a type error.

### 2. Scope the lock tightly around secret resolution + settings read

Keep the existing single `{ let store = ...lock(); ... }` block, now calling `clipboard_clear_seconds(&store)` inside it. This preserves the invariant that secret resolution and the clear-timer read are atomic with respect to lock/other commands.

### 3. Regression guard as a source-pattern Rust test

Add a test in `main.rs`'s test module (or a small integration test) that asserts the clipboard command bodies contain exactly one `store.lock()` occurrence each — implemented as a source-text scan of `main.rs` restricted to the copy command functions. Full call-path analysis is out of scope; the structural change (signatures taking `&VaultStore`) makes remaining nesting impossible for these commands.

**Alternative considered:** a try-lock-based runtime deadlock detector. Rejected as heavyweight; the source scan plus the signature change covers the observed failure mode.

## Risks / Trade-offs

- **Source-scan test is text-based** → brittle to renames, but it fails loudly rather than silently passing; acceptable for a targeted guard.

## Migration Plan

1. Change `clipboard_clear_seconds` signature; update both callers.
2. `cargo test` + add guard test; run app and verify copy works.
