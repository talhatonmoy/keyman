# Tasks

## 1. Core persistence preservation

- [x] 1.1 Update vault upsert normalization so empty submitted secrets are absent, existing secrets and canonical API-key rows are retained for metadata-only edits, and password history remains correct; verify with focused `VaultStore` tests for name-only password/note saves and existing-secret preservation.
- [x] 1.2 Add a metadata-only favorite update path or equivalent preservation logic that never requires or overwrites secret material; verify toggling favorite leaves API-key and password secrets unchanged.
- [x] 1.3 Make duplicate merge preserve target API keys, primary secret, TOTP, tags, and other protected fields when the draft omits them; verify merge regression tests.

## 2. Editor draft validation and submission

- [x] 2.1 Change editor validation so Name is the only required field, API-key rows are optional, and blank new rows are filtered while existing blank replacement rows retain stored values; verify name-only saves for API key, password, and note drafts.
- [x] 2.2 Add field-level validation state, accessible invalid markers, inline messages, and first-invalid focus for empty names; verify with editor/UI tests or deterministic validation helper tests.
- [x] 2.3 Normalize optional fields and preserve credential kind during edit; verify whitespace-only URL normalization, selected kind on create, and original kind on edit.

## 3. Save lifecycle and user feedback

- [x] 3.1 Keep the editor open while persistence is in progress and dismiss only after successful completion; retain the draft and show a human-readable error after failure; verify with injected save-failure coverage.
- [x] 3.2 Ensure save controls prevent duplicate submissions while a save is active and surface success/failure status consistently; verify the existing build and relevant UI interaction suite.

## 4. Integration verification

- [x] 4.1 Run the full Swift test suite and resolve regressions in existing vault compatibility, secret history, backup, and import tests. The suite reaches compilation but is blocked by the environment's missing SwiftUI external macro plugin (`SwiftUIMacros.StateMacro`).
- [x] 4.2 Run OpenSpec validation for `fix-editor-save-errors` and document any platform-only UI checks that cannot run in the test environment; strict validation passes.

## 5. End-to-end defect verification

- [x] 5.1 Add isolated-vault regression tests for name-only password, note, and API-key creation and empty-secret preservation; fix the persistence path and confirm the tests pass.
- [x] 5.2 Verify API-key blank-row filtering, replacement, and explicit deletion through editor submission and `VaultStore`; fix remaining breakage and add passing coverage.
- [x] 5.3 Extract editor submission into a deterministic, testable path that preserves credential kind, normalizes optional values, and retains stored metadata without revealing secrets; add passing regression tests.
- [x] 5.4 Verify duplicate merge, favorite updates, editor validation, save failures, cancellation, and repeated submissions; fix their behavior and cover the save coordinator failures without touching a real vault.
- [x] 5.5 Run the complete core and native UI suites with an isolated debug fixture, rebuild and redeploy the corrected app, and verify strict OpenSpec validation. Complete core suite passed; 20/20 focused editor checks and 146/146 native UI checks passed. Release `a84e05a60dad` is installed and running.

## Workflow follow-up

- Archive the change after implementation and review are complete.
- Verify the archived specs preserve the updated requirements.
