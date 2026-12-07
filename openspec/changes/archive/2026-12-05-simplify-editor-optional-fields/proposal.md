# Proposal

## Why

The credential editor demands more than a credential needs: the Name field blocks saving an otherwise complete item, TOTP and Tags occupy editor space users don't use, and every extra required interaction slows down adding credentials. The user wants fast capture — Name is the only thing an item truly needs; everything else is optional detail, and TOTP/tags editing can go.

## What Changes

- **Only Name is required.** In both create and edit, every other field — key/password value, account, base URL, models, notes — saves empty. An API Keys item can be saved with zero keys; a Password item with no password.
- **TOTP section removed from the editor.** The TOTP secret input, algorithm select, and "keep current secret" checkbox are gone from create and edit. Stored TOTP secrets are preserved untouched by saves (existing data keeps working in the detail view).
- **Tags field removed from the editor.** The tags input is gone. Stored tags are preserved untouched by saves and keep working in the detail view and filters.
- Empty optional fields continue to normalize to absent (null), never blank strings, and existing "leave empty to keep" secret semantics for password items are unchanged where they apply.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `credential-editor` — required-field rules, the field set (TOTP/tags sections removed), and validation requirements change; data-preservation requirements extend to cover TOTP/tags surviving editor saves.
- `workspace-layout` — only if filters reference tag editing from the editor (expected: no change; tags filtering in the list remains and still works with stored tags).

## Impact

- `src/features/credentials/EditorView.svelte` — remove the Name-required guard (block only saves with an empty name), remove the TOTP and Tags sections, drop their fields from the draft (never submit them), remove their validation state.
- `tests-ui/` — editor tests asserting "name is required", TOTP fields, or tags input need updating; new tests: save with empty everything-except-name; TOTP/tags preserved across an edit that doesn't touch them.
- Specs: `credential-editor` delta (validation + field set + data preservation).
