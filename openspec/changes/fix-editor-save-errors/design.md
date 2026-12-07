# Design

## Context

See `proposal.md` for motivation. The current SwiftUI editor disables Save for valid name-only drafts and dismisses immediately after invoking persistence. The application also routes favorite updates and duplicate merges through secret-bearing writes, while the vault store unconditionally replaces the stored secret field. Existing API-key data is canonicalized in `apiKeys`, so these paths can overwrite protected data with empty values.

## Goals / Non-Goals

**Goals:**

- Make validation explicit, field-specific, and consistent with name-only requirements.
- Keep drafts visible until persistence succeeds and preserve actionable errors.
- Treat optional secrets as absent rather than empty strings.
- Centralize merge/update preservation so metadata-only operations cannot erase protected fields.
- Add regression coverage for API keys, passwords, notes, favorites, merges, and persistence failures.

**Non-Goals:**

- Redesigning the vault encryption format.
- Adding new credential fields or changing the existing editor's supported item types.
- Changing duplicate-detection policy or introducing remote synchronization.

## Decisions

### 1. Validate on submit, not by disabling Save

The Save action remains enabled when the user has entered a draft. Submission trims and validates the name, sets field-level error state, marks the name field invalid, and focuses it when empty. All other fields are optional. This makes the failure explainable and allows the editor to communicate exactly what needs correction.

Alternative considered: retaining a disabled button with a tooltip. Rejected because it hides the reason and is inaccessible to keyboard users.

### 2. Separate draft submission from editor dismissal

The editor submits a draft and waits for the save completion callback. It dismisses only after persistence succeeds; on failure, the draft remains intact and the human-readable error is rendered in the editor. The application save API will expose success/failure completion for this flow while preserving existing background backup behavior.

Alternative considered: continuing to use a global error banner after immediate dismissal. Rejected because it disconnects the error from the form and loses context.

### 3. Preserve existing values at the persistence boundary

`VaultStore.upsert` will distinguish an intentional replacement from an omitted/empty optional secret. Existing records retain canonical API keys, primary secret, history, and metadata unless the submitted item explicitly changes them. Favorite-only updates will use a metadata-preserving update path or pass the stored canonical secret rather than an empty legacy field. Duplicate merges will merge optional collections and protected fields without replacing them with empty draft values.

Alternative considered: fixing each caller independently. Rejected because future callers could reintroduce the same data-loss bug.

### 4. Normalize optional data before persistence

The editor will trim names and optional scalar fields, convert whitespace-only values to absence, remove blank new API-key rows, preserve existing rows with empty replacement values, and persist no blank primary secret. Credential kind is derived from the existing item while editing and from the selected picker value while creating.

Alternative considered: relying on model decoding or store-level cleanup only. Rejected because UI validation and field errors need the normalized draft before persistence.

### 5. Test behavior at the core boundary and editor state boundary

Core tests will verify preservation and normalization through `VaultStore` operations. UI-facing tests or deterministic helper tests will verify name-only validation, blank-row filtering, and save completion behavior. Existing tests remain the compatibility baseline.

## Risks / Trade-offs

- [Risk] A caller may depend on empty-string secrets being written → Normalize only newly submitted empty values and preserve legacy records during migration.
- [Risk] Asynchronous completion may make the editor appear busy longer → Keep the existing working state and disable duplicate submissions while saving.
- [Risk] Merge semantics may preserve more data than a user expects → Treat only explicitly supplied non-empty fields as replacements and document this in tests.
- [Risk] SwiftUI focus/error state can be fragile in sheets → Use stable accessibility identifiers and submit-time focus tests where platform UI tests are available.

## Migration Plan

1. Implement normalization and preservation changes behind the existing save flow.
2. Run core and UI regression tests against existing vault fixtures.
3. Release normally; existing vault files remain backward-compatible because no encryption or schema migration is required.
4. If regressions appear, revert the caller and store changes together; stored vault data remains readable because writes are atomic.
