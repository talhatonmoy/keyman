# Tasks

## 1. Editor field set

- [x] 1.1 Remove the TOTP section (secret input, algorithm select, keep-current checkbox) from `EditorView.svelte` markup, state, snapshot, and draft.
- [x] 1.2 Remove the Tags input from markup, state, snapshot, and draft (notes stay).

## 2. Name-only validation

- [x] 2.1 Remove the "at least one API key value" guard so zero-key API items save; keep the blank-new-row drop filter.
- [x] 2.2 Keep the Name guard (focus + inline error) and the filled-URL format check as the only validations.

## 3. Tests

- [x] 3.1 Update editor tests relying on the key guard or asserting TOTP/tags editor UI; assert no TOTP/tags testids render in the editor.
- [x] 3.2 Add tests: name-only save (create and edit) succeeds; stored TOTP secret/algorithm and tags are unchanged after an editor save of an item that has them.

## 4. Verification

- [x] 4.1 Run `pnpm run test:ui` and `pnpm run check`.
- [x] 4.2 Manual pass: save an item with only a Name (both types); edit an item having TOTP + tags and save — detail view still shows both; zero-key API item saves; duplicate dialog unaffected.
