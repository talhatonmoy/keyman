# Design

## Context

The credential editor save path flows through three layers: Svelte `EditorView.svelte` builds an `EditorDraft`, sends it via Tauri IPC to `cmd_save_editor` in `crates/keyman-core/src/commands.rs`, which mutates state through `VaultStore::upsert` in `crates/keyman-core/src/store.rs`. Six bugs span all three layers. See proposal.md for the full motivation and bug inventory.

Key architectural constraints:
- The frontend never holds secret material; `CredentialPublicDetails` is secret-free.
- `store.upsert(item, secret)` takes the secret as a separate `String` argument, not from `item.secret`.
- `cmd_save_editor` resolves "leave empty to keep" by reading existing items from the locked session before mutating.
- The `DuplicateResolution::Merge` path builds a new item from scratch rather than overlaying onto the existing one.

## Goals / Non-Goals

**Goals:**
- Eliminate all six identified bugs with minimal changes to the existing architecture.
- Keep the fix scoped to the editor save path and the favorite toggle — no refactoring of unrelated commands.
- Maintain backward compatibility with existing vault files (no schema migration needed).

**Non-Goals:**
- Redesigning the `store.upsert` signature (the dual `item` + `secret` parameter is intentional for the typed boundary).
- Adding new IPC commands beyond `toggle_favorite`.
- Changing the envelope encryption or lock file coordination.

## Decisions

### Decision 1: Empty string normalization at the command layer, not the store layer

**Choice:** Normalize `Some("")` to `None` in `cmd_save_editor` before calling `store.upsert`, rather than adding a guard inside `VaultStore::upsert`.

**Rationale:** `store.upsert` is a low-level primitive used by multiple callers (import, direct upsert, editor). The semantic rule "empty secret means absent" belongs to the editor's contract, not the storage engine. Other callers may intentionally pass empty strings during migration.

**Alternative considered:** Adding an empty-secret rejection to `store.upsert`. Rejected because it would break import paths that legitimately create items without secrets.

### Decision 2: Dedicated `toggle_favorite` command vs reusing `save_credential_editor`

**Choice:** Introduce a new `cmd_toggle_favorite(store, item_id) -> Result<(), CommandError>` command with its own Tauri wrapper, rather than fixing the frontend's current approach of building a partial `EditorDraft`.

**Rationale:**

```
CURRENT FLOW (broken):
  MainView.handleFavorite()
    --> builds EditorDraft with ALL fields from public details
    --> saveCredentialEditor(draft, "ask")
    --> cmd_save_editor reads existing, merges
    --> BUG: api_key_rows=[] overwrites keys on API items

NEW FLOW:
  MainView.handleFavorite()
    --> toggleFavorite(itemId)
    --> cmd_toggle_favorite flips the bool
    --> store.save()
    --> No secret/key merging involved
```

A dedicated command is simpler, safer, and matches the principle that read-modify-write operations on a single boolean should not require reconstructing the entire item. It also avoids triggering duplicate detection for what is purely a metadata toggle.

**Alternative considered:** Fixing `handleFavorite` to pass correct `apiKeyRows`. Rejected because it still routes a simple toggle through the full editor merge logic, risking future regressions whenever `cmd_save_editor` changes.

### Decision 3: Merge path uses targeted field overlay instead of full reconstruction

**Choice:** In the `DuplicateResolution::Merge` branch, start from the existing target item and selectively apply draft fields, rather than building from `DefaultItem` and cherry-picking from the target.

**Rationale:** The current code at `crates/keyman-core/src/commands.rs:370-398` constructs `merged` from the duplicate target but then overwrites `api_keys` unconditionally with the draft's `api_keys` vector (which is empty when the user did not add key rows). The fix is straightforward: only overwrite fields that the draft explicitly provides. For API keys specifically, if `draft.api_key_rows` is empty, retain the target's existing keys.

**Alternative considered:** Deep-merging every field generically. Rejected because different fields have different merge semantics (e.g., tags should replace, not union; history should be preserved).

### Decision 4: Frontend TOTP clearing uses explicit sentinel

**Choice:** Add a `totp_clear_requested: bool` field to `EditorDraft` (Rust side) and bind it to a checkbox/toggle in the Svelte editor. When true and `totpSecret` is empty, the backend sets `totp_secret = None`. When false and `totpSecret` is empty, the backend keeps the stored value.

**Rationale:** The current "leave empty to keep" pattern works well for secrets (where you rarely want to clear them), but TOTP has a legitimate "I no longer use 2FA for this" workflow. Without an explicit signal, the backend cannot distinguish "user did not touch the field" from "user wants to remove it."

**Alternative considered:** Using a special string like `"__CLEAR__"` as the totpSecret value. Rejected because it leaks into the type system and could collide with actual input.

### Decision 5: Base URL trimming happens in the frontend draft builder

**Choice:** Apply `.trim()` to `baseUrl` in `EditorView.svelte`'s `save()` function before constructing the draft object, matching the existing pattern used for `title` and `tagsText`.

**Rationale:** This is a presentation-layer concern. The backend should receive clean data. The frontend already trims models (`EditorView.svelte:180`), so base URL was simply missed.

## Risks / Trade-offs

- **[Risk] Adding `toggle_favorite` command requires updating both Rust and TypeScript boundaries.** Mitigation: The command is trivially small (find item, flip bool, save). Add it alongside the existing `delete_credential` pattern in `main.rs` and `api.ts`.
- **[Risk] Merge path change could affect existing users who rely on the current (buggy) behavior where merge clears keys.** Mitigation: No user relies on losing their keys during merge. The current behavior is universally a bug. Add regression tests.
- **[Risk] `totp_clear_requested` adds a field to the IPC contract.** Mitigation: It defaults to `false` via `#[serde(default)]`, so older frontends sending drafts without it get the safe "keep" behavior automatically.

## Migration Plan

No vault file migration needed. All fixes are behavioral corrections in the code paths. Existing vault data is unaffected because:
- Bug 1 fix prevents new empty secrets; existing ones can be cleaned up by editing and re-saving.
- Bug 3 fix preserves more data during merge, never less.
- Bug 5 fix introduces a new command that does not alter stored formats.

Rollback: revert the change branch. No data migration to undo.


## Implementation Notes (post-apply)

Two adjustments were made during implementation, both within the spirit of the decisions above:

1. **Public projection extended (secret-free).** To make the TOTP clear/keep flow (Decision 4) reachable and to stop the stored algorithm from being silently reset to SHA-1 on every edit, `CredentialPublicDetails` gained two non-secret fields — `hasTotp: bool` and `totpAlgorithm: String` (backed by a new `TotpAlgorithm::as_str`). The base32 TOTP secret still never crosses IPC. The editor now initializes its TOTP algorithm from the stored item and shows a "Keep current TOTP secret" checkbox (shown only when the stored item has a TOTP), which is what flips `totp_clear_requested`.
2. **`store.upsert` normalization placement.** The Bug 1 empty-secret normalization for non-API-Key items must run *after* the secret/history bookkeeping and *before* the payload move, implemented as a single `secret_value: Option<String>` used by both match arms (a move in mutually exclusive arms). It was initially placed too early (overridden) and then post-match (borrow-after-move); the final form avoids both.
3. **UI test fixtures updated.** Eight test files build `CredentialPublicDetails` literals; all were extended with the two new fields, and the new-API-Key editor tests now supply a key value so the mandatory zero-key validation (spec: input validation) does not block the save path under test. The favorite test now asserts the dedicated `toggle_favorite` command.
