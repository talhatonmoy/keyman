# Tasks

## 1. Draft assembly drops blank new key rows

- [x] 1.1 In `EditorView.svelte`, filter submitted `apiKeyRows`: drop new rows (no `existingId`) whose value is blank (including reference-only rows); existing rows always submit.
- [x] 1.2 Update/add UI test: saving with a filled row plus a blank extra new row succeeds and the item has exactly the non-blank keys.

## 2. Honest error highlighting

- [x] 2.1 Add key-row invalid state (`aria-invalid` + inline message under the API Keys section) and focus the first blank value input when the "at least one key" guard fires.
- [x] 2.2 Remove the unconditional "— check the highlighted fields…" suffix from the catch-all handler; append it only where highlight state is actually set.
- [x] 2.3 Update/add UI test: zero-key save marks the value fields invalid, focuses the first, and shows the inline message; no stale test asserts the removed dead-end message.

## 3. Verification

- [x] 3.1 Run `pnpm run test:ui` and `pnpm run check`.
- [x] 3.2 Manual pass in the running app: create an API Keys item with one filled + one blank row (saves, one key stored); edit an existing item adding a blank row (keeps stored value); zero-keys save highlights and focuses the key field; duplicate-dialog and TOTP paths unaffected.
