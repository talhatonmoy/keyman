## 1. Editor Header & Close

- [x] 1.1 Add a header `HStack` to `CredentialEditorView`: title ("Add Item"/"Edit Item") + `Spacer()` + `IconButton(icon: "xmark")` that calls `dismiss()`

## 2. Type Picker

- [x] 2.1 Replace the Category `StyledTextField` + `Menu` with a segmented `Picker` bound to `draft.kind`, two tags: `CredentialKind.apiKey.rawValue`, `CredentialKind.password.rawValue`
- [x] 2.2 Add a private `isAPI(_:)`-driven helper so the rest of the form branches on type (reuse existing `isAPI`)

## 3. Minimal Field Set

- [x] 3.1 Name field (`draft.title`) — label "Name" for both types
- [x] 3.2 Base URL field (`draft.baseURL`, mono) — shown for both types
- [x] 3.3 Type-specific field: Model Name (`draft.model`, mono) for API; Username/Email (`draft.account`) for Password
- [x] 3.4 Secret field with show/hide eye only — label "API Key" (API) / "Password" (Password); remove `sparkles` generator button and `PasswordStrengthBar`
- [x] 3.5 Note field (`draft.notes`) via `TextEditor`
- [x] 3.6 Remove from the body: TOTP section, Tags field, Favorite toggle, Activity section, Password History section, the "API Details" grouping box, and the "leave secret empty" hint can stay (edit affordance)

## 4. Save Mapping

- [x] 4.1 In `save()`: set `account = isAPI ? "" : trimmed(draft.account)`
- [x] 4.2 In `save()`: store `baseURL = optionalField(draft.baseURL)` for both types (was API-only)
- [x] 4.3 In `save()`: keep `model` API-only; keep reading tags/totp/isFavorite from the draft (preserves stored data)

## 5. Verification

- [x] 5.1 Run `swift build` and confirm 0 errors
- [x] 5.2 Run the test suite and confirm all tests pass
- [x] 5.3 Run `./build.sh` and confirm `build/KeyMan.app` is produced
