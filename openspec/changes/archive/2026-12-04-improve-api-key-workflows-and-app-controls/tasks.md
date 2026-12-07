# Tasks

## 1. Multi-key data model and migration

- [x] 1.1 Add the stable `APIKeyEntry` value type and canonical `CredentialItem.apiKeys` coding/default/search/equality support, then verify named/unnamed ordering, legacy decoding, canonical-array precedence, round trips, and `./test.sh` pass.
- [x] 1.2 Normalize legacy API records after existing Keychain recovery, generating/persisting stable first-key IDs and mirroring the primary legacy secret; verify inline and Keychain legacy fixtures migrate once, zero-key arrays stay empty, and migration tests pass.
- [x] 1.3 Add key-specific secret reads and canonical API-key upsert/backup/import handling while preserving non-API single-secret paths; verify individual edits/removals, first-key fallback, old backup import, new multi-key backup restoration, and vault/backup encryption tests pass.

## 2. Multi-key editor and copy workflows

- [x] 2.1 Replace the API editor’s single-secret row with stable repeatable rows containing optional references and secure replacement values, preserving existing blank secrets; verify adding, naming, reordering by row order, replacing, removing, metadata-only saves, and no-new-key validation in the built app.
- [x] 2.2 Wire API draft initialization/saving and `AppState` key-specific copy operations to the canonical entries, with first-key quick-copy fallback; verify Passwords retain existing reveal/history behavior and core key-targeted read/copy tests pass.
- [x] 2.3 Implement direct per-key copy controls plus single-key direct copy and a multi-key selection menu on the card action; verify the exact selected value reaches the clipboard, API values remain concealed, positional labels work, and configured clipboard clearing still occurs.
- [x] 2.4 Document multiple keys, optional references, selection behavior, and migration limitations in `README.md`, then verify the instructions match the editor/copy UI and no downgrade step discards secondary keys.

## 3. Secret-free public card details

- [x] 3.1 Generalize expansion to one public-detail state for every credential kind and remove all API reveal calls and secret rendering from that path; verify eye/details activation, card reopening, lock/unlock, and VoiceOver expose no API secret value.
- [x] 3.2 Render named/positional key metadata, fixed concealed indicators, base URL, models, notes, tags, and updated time without storage IDs; verify optional-field omissions and named plus unnamed keys in the running light/dark UI.
- [x] 3.3 Make non-interactive card content/background an accessible details button with sibling explicit controls; verify title/background clicks and keyboard activation toggle one card while favorite, copies, menus, URLs, and other controls never cause a second action.
- [x] 3.4 Verify Passwords and Notes open only public metadata on card activation and Passwords still reveal solely through their explicit reveal action; confirm only one card is expanded and transient state does not transfer between cards.

## 4. Model-test request service

- [x] 4.1 Add a `URLSession`-backed `ModelTestService` and request builder that validate HTTP(S) URLs, join exactly one `/chat/completions`, and encode model, `"Ping"`, `stream: false`, `max_tokens: 1`, Bearer authorization, and finite timeouts; verify exact URL/method/header/body fixtures with a stub `URLProtocol` and make no external requests.
- [x] 4.2 Require a non-empty decodable `choices` array for 2xx success and map invalid URL, HTTP status, timeout, transport failure, cancellation, and malformed response into a small safe error surface; verify every success/failure mapping in async core tests.
- [x] 4.3 Ensure service errors and logs never include authorization values, selected secrets, raw response bodies, or echoed secrets, including 401 bodies and malformed 2xx bodies; verify redaction assertions and `./test.sh` pass.

## 5. Model-test state and UI

- [x] 5.1 Add ephemeral per-credential test-key selection and `(credentialID, keyID, model)` request states to `AppState`, canceling on lock/delete and rejecting stale completions; verify selected-key fallback/removal, overlapping outcomes, retry, deletion-during-request, and no persistence in tests/manual checks.
- [x] 5.2 Add the labeled key picker, per-model **Test Model** actions, prerequisite explanations, and loading/success/failure controls to public details; verify single/multiple-key selection, disabled duplicate requests, independent model results, and isolated click behavior in the built UI.
- [x] 5.3 Verify unlocking, expanding cards, saving, and rendering results sends no network traffic without an explicit click using transport counters/stub inspection; then confirm closing/reopening details performs no automatic retest or health-status save.
- [x] 5.4 Document the OpenAI-compatible chat-completions scope, one-token non-streaming request, potential quota usage, selected-key behavior, and safe error limitations in `README.md`, comparing each statement against the implemented request.

## 6. Launch lifecycle and global shortcut

- [x] 6.1 Replace the empty SwiftUI app scene with explicit strongly retained AppKit startup while preserving delegate setup, activation policy, Info.plist, and custom-panel sheets; verify clean first launch and relaunch show only the status item with the populated panel initially hidden, using a fresh defaults domain and `./build.sh`.
- [x] 6.2 Extract/test shortcut preference modifier normalization and matching so Caps Lock is ignored while extra command modifiers prevent matches; verify default and recorded shortcuts match exactly and the core test executable covers these cases.
- [x] 6.3 Centralize Carbon and local open/close delivery through one coalesced main-thread panel transition, handling the configured shortcut before editor/settings/quick-copy guards and synchronizing close/lock cleanup; verify focused/unfocused toggling, repeated presses, sheet dismissal, and manual-close then reopen behavior with no double-toggle.
- [x] 6.4 Make shortcut registration outcome-aware with main-thread replacement, rollback on registration failure, immediate persistence only on success, and a persistent Settings error rather than false success; verify a forced conflict keeps the previous shortcut working and a newly saved valid shortcut works without restart.
- [ ] 6.5 Verify status-item and hotkey paths own the same panel, no blank/duplicate windows appear, termination unregisters all handlers/monitors, and open-at-login/relaunch still starts hidden; record the tested macOS interaction matrix in the change implementation notes. *(Requires interactive desktop session — cannot be verified headless; remaining manual checks bundled with 7.2.)*

## 7. Integrated verification

- [x] 7.1 Run `./test.sh`, `./build.sh`, and `git diff --check`; resolve every failure and confirm model tests use only stub network transport.
- [ ] 7.2 Exercise all capability scenarios in the built app, including legacy data copy-before-test migration, multi-key backup/restore, secret-free VoiceOver details, selected-key model success/failure, clean cold launch, and global open/close with Caps Lock and an open sheet; leave no requested scenario untested or undocumented as a limitation. *(Requires interactive desktop session: open `build/KeyMan.app` and walk the manual matrix — startup, shortcut focused/unfocused/Caps Lock/sheet, multi-key editor, per-key copy, concealed details, key picker + Test Model, backup round trip.)*
- [x] 7.3 Review the final diff for accidental plaintext secrets, logs, external runtime dependencies, or project changes outside this scope and confirm every spec requirement maps to completed implementation and verification evidence.
