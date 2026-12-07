## Context

`CredentialEditorView` (Sources/KeyMan/Views.swift:1109) is presented as `.sheet(item: $app.editorDraft)` (Views.swift:425). Its working model is `CredentialDraft` (Models.swift), which `beginEditor(for:defaultKind:)` (AppState.swift:420) fully populates from the item on edit — including `account`, `tags`, `totpSecret`, `totpAlgorithm`, `isFavorite`. The persisted model `CredentialItem` already holds `title`, `baseURL`, `account`, `secret`, `model`, `notes`, `kind`, so this is a pure view-layer change.

The form currently renders 12 sections. Users only ever save an API key or a password and find the form cluttered, with no obvious close button.

## Goals / Non-Goals

**Goals:**
- A focused form: type picker + five fields + Note.
- An explicit ✕ close button in the header.
- No data loss when editing items that carry TOTP/tags/favorite values.
- Reuse existing styled components for visual consistency.

**Non-Goals:**
- No model, vault-format, or migration changes.
- No full light/dark/auto theming (deferred to `beautiful-theming-and-ux`).
- No changes to how the editor is launched or to `CredentialRow`.
- Not removing TOTP/tags/favorites from the data model or from detail/row display — only from this editor form.

## Decisions

1. **Type picker = segmented `Picker` bound to `draft.kind`** with exactly two tags: `CredentialKind.apiKey.rawValue` ("API Keys") and `CredentialKind.password.rawValue` ("Passwords"). Rationale: the user wants a binary API-key-vs-password choice; the old free-text Category + dropdown is the thing being removed. Items with a custom category keep their stored `kind`; the picker reflects the two built-ins.

2. **Type-aware middle field.** API → Model Name (`draft.model`); Password → Username/Email (`draft.account`). The secret field label follows the type ("API Key" vs "Password"). Base URL (`draft.baseURL`) and Name (`draft.title`) and Note (`draft.notes`) show for both. Rationale: maps one-to-one onto the user's stated field lists and onto existing model fields.

3. **✕ close button** = `IconButton(icon: "xmark")` in a header `HStack` (title + Spacer + ✕), calling `dismiss()` (already available via `@Environment(\.dismiss)`). The footer keeps Cancel + Save. Rationale: gives the obvious close affordance the user asked for without losing the conventional dialog footer.

4. **Secret field** keeps the show/hide eye (`StyledSecureField` ↔ `StyledTextField`) but drops the `sparkles` generator button and `PasswordStrengthBar`. Rationale: verifying a typed secret is basic UX; the generator and meter are the "unnecessary" extras the user named.

5. **Save mapping** (`save()`): `account = isAPI ? "" : trimmed(draft.account)`; `baseURL = optionalField(draft.baseURL)` for **both** types (was API-only); `model = isAPI ? optionalField(draft.model) : nil`. Keep reading `tags`, `totpSecret`, `totpAlgorithm`, `isFavorite` from the draft unchanged — `beginEditor` populates them on edit, so their data survives the field removal. Rationale: removes the Reference value from API items per the new spec while guaranteeing no silent wipe of TOTP/tags/favorite.

6. **Components reused:** `StyledTextField`, `StyledSecureField`, `SectionLabel`, `IconButton`, `PrimaryButtonStyle`, `KM` spacing tokens, `KeyManTheme`. No new component types. Rationale: match the nearest existing module's conventions.

## Risks / Trade-offs

- **Custom-category items:** editing an item whose `kind` is a custom category won't match either segment; the picker shows no selection and saving keeps `draft.kind` as-is unless the user picks a segment. Acceptable — the two built-ins are the supported editor choices.
- **API Reference loss:** editing an existing API item that had a "Reference" clears it on save (intended by the new spec).
- **TOTP/tags/favorite no longer editable here:** they remain stored and visible elsewhere; a future change could expose them in a detail/overflow surface if needed.
