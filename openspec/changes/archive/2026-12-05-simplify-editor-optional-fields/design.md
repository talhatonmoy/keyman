# Design

## Context

`EditorView.svelte` currently hard-requires a Name (blocks save + focuses), requires at least one key value for API Keys items, and renders a TOTP section (secret, algorithm select, keep-current checkbox) and a Tags input. Drafts already normalize empties to null; the backend (`cmd_save_editor`) accepts empty optionals. Stored TOTP/tags live in the vault item schema and are used by the detail view and list filters — removal is editor-UI-only, so no schema or storage change.

## Goals / Non-Goals

**Goals:**
1. Name is the only required field, create and edit alike.
2. TOTP and Tags sections gone from the editor; stored values survive every save untouched.
3. Zero-key API items and secret-less password items save fine.

**Non-Goals:**
- No data-model or storage changes; stored TOTP/tags remain functional elsewhere.
- No changes to the detail view, list filters, or TOTP display/copy behavior.
- No changes to duplicate resolution.

## Decisions

### D1: Drop TOTP/tags at draft assembly, remove the UI sections
- Delete the TOTP and Notes & Tags sections from the markup and remove `totpSecret`, `totpAlgorithm`, `totpKeep`, `tagsText` from the draft and dirty-tracking snapshot.
- Because the draft no longer carries these fields, the backend receives none of them: `cmd_save_editor`'s merge path keeps existing stored values for absent fields (verified: absent optional fields preserve stored data), so TOTP/tags survive saves without backend changes.
- Alternative considered: keep hidden inputs carrying existing values. Rejected — invisible round-tripping hides the contract; absence is the honest signal.

### D2: Name-only validation
- Remove the `isApiKey` "at least one key" guard entirely (zero-key saves are now legal). The empty-key-row drop filter from fix-editor-empty-key-row stays.
- Keep the Name guard (focus + inline error) — a list needs some label. All other inline validation except the malformed-URL check on a *filled* URL is removed.
- The error-highlighting machinery from the previous change narrows to the Name field and the URL-format check.

### D3: Tests reflect the new contract
- Update editor tests that fill a key value purely to satisfy the old guard — they can now save with a name only, but keeping key-value inputs exercises the non-empty path too.
- Add: name-only save (create + edit); TOTP/tags preserved across edit (seed via a fixture item carrying TOTP/tags, assert untouched after save); no TOTP/tags testids present in the editor DOM.

## Risks / Trade-offs

- Users with TOTP credentials lose in-editor ability to *rotate* the TOTP secret — mitigated by data staying intact; re-adding TOTP editing later is a small, additive change.
- Tag values become effectively frozen for existing items (no way to add/remove tags in-app) — accepted per removal decision; filters still work with stored tags.
- A credential saved with only a name is low-value but valid; the duplicate-merge path already handles sparse drafts.

## Migration Plan

1. `EditorView.svelte`: remove TOTP/tags markup + state + draft fields; remove the key guard; keep Name guard + URL-format check.
2. Tests: update stale assertions; add preservation and name-only cases.
3. `pnpm run test:ui`, `pnpm run check`, manual editor pass before archive.
