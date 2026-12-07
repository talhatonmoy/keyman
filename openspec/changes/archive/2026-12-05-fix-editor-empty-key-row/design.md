# Design

## Context

`EditorView.svelte` builds `apiKeyRows` from every on-screen key row and submits them all; `cmd_save_editor` (keyman-core commands.rs) errors on any new row (no `existing_id`) whose resolved secret is empty. The editor's own guard (`hasKey`) only checks that *some* row has a value, so a valid-looking form with one filled row plus one blank "Add key" row fails at the backend with "A new key row needs a value." The catch-all error handler appends "— check the highlighted fields and try saving again.", but the editor only ever highlights Name and Base URL; key rows have no invalid state, no per-row message, and no focus routing.

## Goals / Non-Goals

**Goals:**
1. Blank new key rows are dropped at draft assembly; they can never fail a save.
2. A save that still fails for key reasons highlights the offending field (`aria-invalid` + inline message) and focuses the first offender.
3. The generic error suffix stops claiming highlighted fields when nothing is highlighted.

**Non-Goals:**
- No backend behavior change — `cmd_save_editor`'s strict check stays as a safety net.
- No changes to duplicate-resolution dialogs or the empty-body `if` lint nit in commands.rs.
- No redesign of the editor's section layout.

## Decisions

### D1: Drop blank new rows in the editor, not the backend
- Draft assembly in `EditorView.svelte` maps key rows to submissions; filter there: keep a *new* row only when `replacementSecret.trim() !== ""`. (A reference-only new row is dropped too — a reference without a value is not a key; keeping it would re-create the same backend error.)
- Existing rows are always submitted with `replacementSecret: null` when blank — "leave empty to keep" is untouched.
- Alternative considered: relax the backend match arm to skip empty new rows. Rejected: silent server-side data discard is a smell, and the check is correct as a safety net for non-editor callers.
- Edge: if every row is dropped and the kind is API Keys, the existing client guard (`hasKey`) fires first with its dedicated message, so behavior for "no keys at all" is unchanged.

### D2: Per-row invalid state driven by a `rowErrors` map
- Add `keyRowError: string | null` state plus a `firstKeyRowTestId` derivation; on save failure where the message indicates a key problem (or the client `hasKey` guard fires), set the invalid flag on the offending row(s), render a per-row `field-error`, and `focus()` the first offending value input via its existing `data-testid`.
- Simplest honest version: since after D1 the only reachable key-row failure is "at least one key needs a value" (client-side), mark **all** currently-empty value fields invalid, focus the first, and show one inline message under the API Keys section. Backend-originated errors keep the plain message without the highlighting claim.
- The catch-all handler drops the " — check the highlighted fields…" suffix; that suffix is appended only by paths that actually set highlight state (today: the key-row path).

## Risks / Trade-offs

- Dropping reference-only rows could surprise a user who typed a reference intending to fill the value later — mitigated because the row simply remains on screen (unsaved), and the save succeeds for the rows that are complete.
- Marking all empty value fields (rather than a specific one) is slightly broad, but after D1 there is no backend signal naming a row; the message stays accurate ("at least one key needs a value").
- UI tests that type nothing into extra rows now save successfully — existing tests assert failure paths that no longer trigger, so the failure-path tests must target the zero-keys case instead.

## Migration Plan

1. `EditorView.svelte`: draft filter (D1) + `rowErrors` highlighting/focus (D2) + suffix fix.
2. `tests-ui`: add "blank extra new row saves fine" and "zero keys highlights and focuses the first value field"; adjust any test asserting the old dead-end error.
3. `pnpm run test:ui`, `pnpm run check`, then a manual editor pass (create + edit) before archive.
