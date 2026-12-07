# Proposal

## Why

The credential editor's create and edit paths contain six bugs that cause unexpected errors, silent data loss, and spec violations. Users encounter save failures when toggling favorites, cannot clear TOTP secrets once set, lose API keys during merge operations, and end up with zombie empty secrets that break copy-to-clipboard. These issues span both the Rust command boundary (`keyman-core::commands`) and the Svelte frontend (`EditorView.svelte`, `MainView.svelte`), and several directly violate the existing `credential-editor` spec's "Data-preserving save" requirement.

## What Changes

- **Fix empty-secret zombie on non-API-Key items (Bug 1):** When a Password or Note is saved with an empty `primarySecret`, `cmd_save_editor` currently stores `Some("")` via `store.upsert`. This creates a secret entry that fails resolution in `session::secret_for_item` (which treats empty strings as missing). The fix normalizes empty-string secrets to `None` before calling `upsert`, so the item correctly has no secret rather than a broken one.

- **Preserve unrepresented API keys during edit and merge (Bug 3):** `cmd_save_editor` builds the final `api_keys` vector exclusively from `draft.api_key_rows`. Any stored key whose `existing_id` is not present in the draft rows is silently dropped. The fix carries forward stored keys that are absent from the draft, appending them after the draft-specified keys so the user's explicit row ordering is preserved while nothing is lost.

- **Allow clearing TOTP secret and algorithm on edit (Bug 4):** The current `.or()` pattern (`draft.totp_secret.clone().or(item.totp_secret.clone())`) makes it impossible to remove a TOTP secret once set — `None` always falls through to the stored value. The fix introduces an explicit sentinel: when the frontend sends `totpSecret: ""` (empty string rather than null), the backend clears the TOTP fields. A null/absent value continues to mean "keep stored".

- **Guard favorite toggle against vault-lock race (Bug 5):** `MainView.handleFavorite` reconstructs a full `EditorDraft` from public details and calls `saveCredentialEditor`. If the vault locks between list load and the invoke, the `editingItemId` lookup in `cmd_save_editor` finds no existing item, every key row becomes a "new row without value", and the command rejects with "A new key row needs a value." The fix adds a dedicated `toggle_favorite` command that flips the boolean directly on the stored item without routing through the editor save path.

- **Trim baseUrl before sending from frontend (Bug 6):** `EditorView.svelte` sends the raw untrimmed `baseUrl` value when non-empty but uses the trimmed value for the dirty-check snapshot. This mismatch causes phantom dirty states. The fix trims `baseUrl` consistently in the draft construction.

- **Warn or prevent zero-key API Key creation (Bug 2):** Creating an API Keys credential with no key values succeeds but produces an item where copy and model-test actions always fail. The fix adds frontend validation that requires at least one non-empty key value before allowing save when the kind is "API Keys".

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `credential-editor`: The "Data-preserving save" requirement is extended to cover API key preservation during edits (Bug 3) and TOTP clearing semantics (Bug 4). A new requirement is added for the favorite-toggle operation being independent of the editor save path (Bug 5).

## Impact

**Rust (keyman-core):**
- `crates/keyman-core/src/commands.rs`: `cmd_save_editor` logic for secret normalization, key preservation, TOTP clearing, and potentially a new `cmd_toggle_favorite` function.
- `crates/keyman-core/src/store.rs`: `upsert` normalizes empty secrets to `None` for non-API-Key items after secret/history bookkeeping.
- `crates/keyman-core/src/projection.rs`: secret-free extension — `CredentialPublicDetails` gains `hasTotp` and `totpAlgorithm` so the editor can initialize TOTP state from the stored item.
- `crates/keyman-core/src/session.rs`: No changes expected.

**Tauri commands:**
- `src-tauri/src/main.rs`: Register any new command (e.g., `toggle_favorite`).

**Frontend (Svelte):**
- `src/features/credentials/EditorView.svelte`: Base URL trimming, zero-key validation, TOTP clearing sentinel.
- `src/features/credentials/MainView.svelte`: Replace `handleFavorite` to use the new dedicated command instead of `saveCredentialEditor`.
- `src/lib/api.ts`: Add `toggleFavorite` wrapper if a new command is introduced.

**Tests:**
- `crates/keyman-core/tests/editor_save.rs`: New test cases for each bug fix.
