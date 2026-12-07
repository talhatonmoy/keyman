# Tasks

## 1. Backend: Empty secret normalization (Bug 1)

- [x] 1.1 In `crates/keyman-core/src/commands.rs` `cmd_save_editor`, add a guard before calling `store.upsert`: for non-API-Key items, if the resolved `secret_arg` is an empty string, pass it as-is but ensure `item.secret` is set to `None` rather than `Some("")`. Verify by adding a test in `crates/keyman-core/tests/editor_save.rs` that creates a Password item with no primary secret and asserts `payload.items[0].secret.is_none()` after save.
- [x] 1.2 In `crates/keyman-core/src/store.rs` `upsert()`, add a defensive normalization: if `item.kind != KIND_API_KEY && secret.is_empty()`, set `item.secret = None` before persisting. Verify by running `cargo test -p keyman-core` and confirming all existing tests still pass plus the new test from 1.1 passes.

## 2. Backend: TOTP clearing support (Bug 2)

- [x] 2.1 Add `totp_clear_requested: bool` field (with `#[serde(default)]`) to `EditorDraft` in `crates/keyman-core/src/commands.rs`. Verify the struct compiles and deserializes correctly when the field is absent (defaults to false).
- [x] 2.2 In `cmd_save_editor`, update the TOTP merge logic (both the normal path around line 425 and the merge path around line 393): when `draft.totp_secret` is `None` or empty AND `draft.totp_clear_requested` is true, set `item.totp_secret = None`; otherwise keep the existing "leave empty to keep" behavior. Verify by adding a test in `editor_save.rs` that creates an item with a TOTP secret, then edits it with `totp_clear_requested: true` and empty `totp_secret`, asserting the saved item has `totp_secret == None`.
- [x] 2.3 Add a second test verifying that editing with `totp_clear_requested: false` and empty `totp_secret` preserves the stored TOTP value. Run `cargo test -p keyman-core` to confirm both pass.

## 3. Backend: Merge path API key preservation (Bug 3)

- [x] 3.1 In `crates/keyman-core/src/commands.rs` `cmd_save_editor`, locate the merge branch (around lines 370-398). Change the API key assignment so that when `draft.api_key_rows` is empty, the merged item retains `merge_target.api_keys` and `merge_target.secret` instead of overwriting them with the empty `api_keys` vector. Verify by adding a test in `editor_save.rs` that creates an API Key item with two keys, triggers a duplicate save with `DuplicateResolution::Merge` and zero `api_key_rows`, and asserts the merged result still has both original keys.
- [x] 3.2 Apply the same fix to the non-merge edit path: when editing an existing API Key item and `draft.api_key_rows` is empty, preserve the existing keys rather than replacing them with an empty vec. Verify by extending the existing `edit_keeps_unspecified_stored_values` test or adding a new one that explicitly saves with zero rows and checks key preservation.

## 4. Backend + Frontend: Dedicated toggle_favorite command (Bug 5)

- [x] 4.1 Add `pub fn cmd_toggle_favorite(store: &mut VaultStore, item_id: Uuid) -> Result<(), CommandError>` in `crates/keyman-core/src/commands.rs`. The function finds the item by ID, flips `is_favorite`, calls `store.save()`, and returns. Verify with a unit test in `editor_save.rs` that toggles favorite on an API Key item and confirms the secret and api_keys remain unchanged.
- [x] 4.2 Add the `#[tauri::command] fn toggle_favorite` wrapper in `src-tauri/src/main.rs` following the same pattern as `delete_credential`, and register it in the `invoke_handler!` macro. Verify the app compiles with `cargo check`.
- [x] 4.3 Export `toggleFavorite` in `src/lib/api.ts` as `invoke<void>("toggle_favorite", { itemId })`. Verify TypeScript compilation succeeds.
- [x] 4.4 In `src/features/credentials/MainView.svelte`, replace the `handleFavorite` function body: instead of building a full `EditorDraft` and calling `saveCredentialEditor`, call `toggleFavorite(item.id)` directly, then `reload()`. Verify by running the frontend dev server and confirming the star toggle works without errors on API Key items.

## 5. Frontend: Base URL trimming (Bug 4)

- [x] 5.1 In `src/features/credentials/EditorView.svelte`, in the `save()` function where the draft object is constructed (around line 179), change `baseUrl: baseUrl.trim() === "" ? null : baseUrl` to `baseUrl: baseUrl.trim() === "" ? null : baseUrl.trim()`. Verify by manually testing: enter a URL with trailing spaces, save, reopen the editor, and confirm the spaces are gone.

## 6. Frontend: Zero-key validation (Bug 6)

- [x] 6.1 In `src/features/credentials/EditorView.svelte`, in the `save()` function, add a client-side check before calling `saveCredentialEditor`: when `isApiKey` is true, verify that at least one row in `keyRows` has a non-empty `replacementSecret` OR a non-null `existingId` (meaning it references a stored key). If not, set `error` to a user-friendly message like "Add at least one API key value." and return early. Verify by attempting to save an API Key credential with all key values empty and confirming the inline error appears.

## 7. Integration verification

- [x] 7.1 Run the full Rust test suite: `cargo test --workspace`. Verify all tests pass including the new ones added in tasks 1-4.
- [x] 7.2 Run the frontend type check: `npx tsc --noEmit` (or the project's equivalent). Verify no type errors from the `api.ts` and `EditorView.svelte` changes.
- [x] 7.3 Run `openspec validate --change fix-credential-editor-bugs` to confirm the change artifacts are coherent. Verify validation passes with no errors.

## Workflow follow-up

- Archive the change after implementation and verification are complete.
- Verify the archived result updates the main `credential-editor` spec with the modified requirements.


## 8. Implementation adjustments (recorded during apply)

During implementation two adjustments beyond the original task list were needed:

- [x] 8.1 Extend the secret-free public projection with `hasTotp` and `totpAlgorithm` (plus `TotpAlgorithm::as_str`) so the editor can initialize TOTP state from the stored item — without this, the TOTP keep/clear control and the stored-algorithm round-trip are unreachable. Verified by full workspace tests passing.
- [x] 8.2 Add the "Keep current TOTP secret" checkbox (editor-totp-keep) in EditorView and initialize `totpAlgorithm` from `editing.totpAlgorithm`; placeholder adapts to keep/clear mode. Verified by vitest (all 68 pass) and svelte-check.
- [x] 8.3 Update UI test fixtures for the new behaviors: zero-key validation now requires a key value in new-API-Key tests (editor-duplicate, editor-reliability), the favorite test now expects `toggle_favorite`, and all 15 `CredentialPublicDetails` fixture literals carry `hasTotp`/`totpAlgorithm`. Verified by `vitest run` — 68/68 pass.
