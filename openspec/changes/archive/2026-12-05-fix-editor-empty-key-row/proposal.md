# Proposal

## Why

Users saving a credential in the editor hit a dead-end error: "A new key row needs a value. — check the highlighted fields and try saving again." Nothing is highlighted. Two defects stack:

1. **Contract mismatch.** The editor requires only that *at least one* key row has a value, but `cmd_save_editor` (keyman-core commands.rs) rejects *every* new key row whose value is blank. Filling one row and leaving an extra "Add key" row empty — a leftover affordance, not data — guarantees a failed save. The same happens when editing an existing credential and adding a new row that is left blank.
2. **Dishonest error affordance.** The generic error suffix promises highlighted fields, but the editor only ever highlights the Name and Base URL fields. Key rows never get `aria-invalid`, a per-row message, or focus, so backend validation failures leave the user with no path to fix the problem.

## What Changes

- **Blank new key rows are not data.** When building the save draft, the editor drops *new* key rows (no existing id) that have neither a value nor a reference. "Add key" rows left empty simply don't get saved; existing rows keep their "leave empty to keep" semantics unchanged.
- **Honest per-field errors.** When a save fails on key-row validation (or any backend validation error), the editor marks the offending key row with `aria-invalid`, shows a per-row field error, and moves focus to the first offending field — making "check the highlighted fields" true.
- The backend's strict check stays as a safety net; no clipboard, vault, or storage logic changes.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `credential-editor` — the save draft rules (what rows the editor submits) and the error affordance contract (which fields get highlighted and focused on a failed save) are specified there.

## Impact

- `src/features/credentials/EditorView.svelte` — draft assembly drops blank new key rows; per-row validation state (`aria-invalid`, row error, focus on first offending field); error suffix no longer promises highlighting that doesn't happen.
- `crates/keyman-core/src/commands.rs` — unchanged in behavior (the strict check remains as a safety net).
- `tests-ui/editor-reliability.test.ts` / `editor-duplicate.test.ts` — new cases: save with a blank extra new row succeeds; save with no key value at all highlights the key row and focuses it.
