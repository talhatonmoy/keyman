# Tasks

## 1. Fix the lock nesting

- [x] 1.1 Change `clipboard_clear_seconds` in `src-tauri/src/main.rs` to accept `&keyman_core::store::VaultStore` instead of `&tauri::State<AppState>`, and update `copy_item_secret` and `copy_key` so each acquires the store lock exactly once per invocation.
- [x] 1.2 Add a regression guard test that fails when a clipboard command function body contains more than one `store.lock()` acquisition, and verify `cargo test` passes with the new test.
- [ ] 1.3 Verify in the dev runtime that primary-secret and per-key copy actions complete without freezing the app.
