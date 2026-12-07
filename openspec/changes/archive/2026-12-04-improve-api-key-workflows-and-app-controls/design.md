# Design

## Context

`CredentialItem` currently has one inline encrypted-vault `secret` plus legacy `secretID`; API models already use an array. `VaultStore` migrates old Keychain values into inline secrets during unlock and exports those values inside encrypted backups. `AppState` caches revealed values by credential ID, and expanding an API card currently calls that reveal path.

The app uses one custom `NSPanel` owned by an `AppDelegate`, but its `@main` SwiftUI `App` also declares an empty `Settings` scene. Global opening uses Carbon `RegisterEventHotKey`; local monitoring currently handles only quick-copy shortcuts. Settings changes re-register through a published-value observer. See `proposal.md` for motivation and the capability specs for behavioral contracts.

## Goals / Non-Goals

**Goals:**

- Introduce multi-key persistence without a second secret-storage system or destructive vault migration.
- Make public details structurally incapable of rendering API-key values rather than merely hiding a text label.
- Isolate network code for deterministic tests and sanitize errors at the service boundary.
- Give AppKit exclusive ownership of application windows and panel visibility.
- Keep system-wide Carbon hotkeys, which avoid broad keyboard-event monitoring, while supporting focused-panel toggling reliably.

**Non-Goals:**

- Provider discovery, automatically fetched model lists, streaming chat, embeddings/responses APIs, or provider-specific authentication schemes.
- Persisted health history, scheduled connectivity checks, usage statistics, or response-body inspection.
- Automatic key rotation/failover or different keys per model as persisted configuration.
- Multi-key support for Passwords and unrelated credential kinds.
- Replacing the custom panel with `MenuBarExtra` or changing its visual layout beyond the requested controls.

## Decisions

### 1. Store a canonical array of API-key entries in `CredentialItem`

Add a core value type with `id: UUID`, `reference: String?`, and `secret: String`. Add `apiKeys` in displayed order to API-key items. Secrets remain embedded in `CredentialItem`, so the existing encrypted-vault encryption protects every entry without additional files or Keychain ACLs. Compute labels from trimmed references or the current one-based position; do not display UUIDs or `secretID`.

Keep legacy `secret`, `secretID`, and `secretHistory` fields for non-API credentials and backward decoding. For API credentials, mirror the first `apiKeys` value to `secret` when saving. New decoding uses an explicitly present `apiKeys` array as canonical—even if empty—and otherwise constructs one entry from a non-empty legacy secret. Using the first-key mirror lets an older build still read the primary key without making that legacy field canonical in the new build.

**Alternative considered:** separate Keychain entries for each key. Rejected because current migration moves secrets into the encrypted vault, backup handling would become more complex, and per-key ACL failures could strand otherwise valid credentials.

### 2. Complete migration after existing Keychain recovery

A legacy item whose secret is still in Keychain initially decodes without its value. After `migrateSecretsFromKeychain` restores `secret`, a vault-normalization step creates its one-element `apiKeys` array and marks the payload for saving. Reuse a UUID-form legacy `secretID` for that first entry where possible; otherwise generate one identity and persist it. Do not generate new identities on each read.

All migrated writes remain atomic and use the existing backup rotation. Encoding continues to include the primary legacy secret and `BackupSecret` entry. Multi-key secrets also ride inside the encrypted `vault.items` in `BackupPayload`; legacy import restores `BackupSecret` into `secret` and then runs the same normalization. This preserves old-backup import without adding a second new secret payload that could disagree with the vault.

**Alternative considered:** migrate in `init(from:)` only. Rejected because Keychain-backed legacy secrets arrive after decoding and their stable identities would be incomplete.

### 3. Use stable per-key editor rows and narrowly scoped storage operations

Introduce an editor-row type holding a stable key ID, reference text, and replacement-secret text. Existing rows begin with empty replacement fields interpreted as “keep existing.” New rows require a non-empty value. Removal targets the row ID; save resolves retained secrets from `editingItem`, substitutes only non-empty replacements, trims references to optional values, and preserves row order.

Split API saving from the current single-secret draft path rather than overloading blank `draft.secret` semantics. Add `VaultStore.secret(for:keyID:)` and an upsert path that accepts canonical API-key entries. Existing single-secret reads delegate to the first key only for API credentials; non-API behavior is unchanged. Card-level multi-copy becomes a key-choice menu, each key row has a direct copy action, and quick copy deliberately delegates to the first key.

Include key references in search text and credential equality. Do not use secret values as row identity, test state identity, log messages, or accessibility labels.

### 4. Render public details from a secret-free projection

Expansion no longer calls `revealSecret` or `toggleReveal` for API items. Build the details content from metadata: key IDs and display labels with a fixed concealed indicator, base URL, models, notes, tags, and timestamps. Only explicit copy/test commands retrieve a secret. `revealedSecrets` remains available for Passwords and other existing explicit-reveal behavior, but API values are never inserted by public-detail actions.

Generalize `expandedAPIKeyID` to one expanded credential ID and show non-secret details for every kind. Wrap the non-interactive content/background in one accessible public-details button. Keep favorite, copy, key/model controls, URL, and menu in separate sibling controls so nested buttons do not trigger both actions. Set accessibility label, hint, and expanded state explicitly.

**Alternative considered:** remove only the API-key text line while continuing to load the secret on expansion. Rejected because the public-details path should not retrieve secret material at all.

### 5. Isolate OpenAI-compatible testing in a core service

Add `ModelTestService` backed by an injectable `URLSession`. It validates an absolute HTTP(S) base URL, removes trailing slashes before appending `/chat/completions`, creates a POST with JSON content type and `Authorization: Bearer <selected-secret>`, and applies a finite request/resource timeout.

The minimal body contains the selected model, one short user message (`"Ping"`), `stream: false`, and `max_tokens: 1`. Treat a 2xx response with decodable, non-empty `choices` as success. Convert all other outcomes into a small safe error enum: invalid URL, HTTP status, timeout, transport failure, or invalid response. Discard response bodies after the minimal success decode and map errors to concise UI text; never return provider bodies or authorization values to the UI.

Keep result state in `AppState`, keyed by `(credentialID, keyID, model)` and a request token/generation. Store `idle`, `testing`, `succeeded`, or `failed(safeMessage)` only for the current session. A picker labels the selected test key and defaults to the first available key; all rows for that credential use the explicit selection. Duplicate activation of an already running identical test is disabled. Ignore responses whose credential, key, or model no longer exists, and cancel relevant tasks on lock/delete.

**Alternative considered:** return raw provider error JSON to help debugging. Rejected because provider bodies can echo sensitive input and their shape is not portable.

### 6. Remove the SwiftUI scene and use explicit AppKit startup

Replace `KeyManApp: App` and its empty `Settings` scene with an `@main` entry that creates `NSApplication`, strongly retains `AppDelegate` for the application run loop, and runs the app. Continue hosting SwiftUI views inside the existing custom `NSPanel`. The delegate still configures the panel and status item at launch, but neither is ordered front automatically. Settings remain a SwiftUI sheet inside that panel, not a separate app scene.

This makes the listing of visible app surfaces deterministic and avoids workarounds that close blank windows after they appear. Add a launch assertion/manual check that the panel exists but `isVisible == false` and no contentless host window is created.

**Alternative considered:** scan and close empty windows after startup. Rejected because it treats a symptom, can close intentional windows, and races first-frame rendering.

### 7. Centralize hotkey registration and panel transitions

Retain Carbon for system-wide registration and use the existing application keyboard-event target, but put registration, local event compatibility, and `togglePanel` behind one coordinator. Normalize matching modifiers to Command, Shift, Option, and Control so Caps Lock does not invalidate a match. Check the open/close hotkey in the local monitor before editor/settings or quick-copy guards, consume that event, and route it to `togglePanel`.

Carbon and local delivery both call a single main-thread transition handler. Coalesce duplicate delivery of the same physical key press within one main-run-loop turn so one press cannot hide and immediately reopen. `togglePanel`, manual close, lock, and window delegate cleanup all update the same visibility/monitor state. When a panel-hosted sheet is active, the local hotkey dismisses/closes that KeyMan presentation without ordering in another window.

Make shortcut registration outcome-aware instead of reporting “saved” before the observer runs. Registration occurs on the main thread, the previous hotkey is restored if replacement fails, and only a successful registration updates the persisted preference and success message. Keep a dedicated, visible registration error in Settings until resolved. Termination unregisters the Carbon hotkey, handler, and every local monitor.

**Alternative considered:** replace Carbon with global `NSEvent` keyboard monitoring. Rejected because system keyboard monitoring introduces privacy/permission concerns and duplicates application-local delivery; Carbon directly registers only the requested key combination.

### 8. Verify core logic with the existing test executable and UI behavior manually

Keep the project’s `KeyManTests` executable approach. Add fixture-based tests for key round trips, legacy JSON and Keychain normalization, reference/search/equality behavior, key-specific reads, and old/new backup import. Test URL joining, exact request bodies/headers via a custom `URLProtocol`, timeout/status/malformed-response mapping, and assurance that errors contain neither the secret nor response body. Extract pure modifier normalization/matching for focused tests.

UI automation is not currently present, so manually exercise card hit targets/accessibility, clipboard clearing, key selection, overlapping test outcomes, startup with fresh defaults, and shortcut behavior with KeyMan focused/unfocused and a sheet open. Run `./test.sh` and `./build.sh` before manual bundle checks; model-test automated tests use a stub transport and make no external requests.

## Risks / Trade-offs

- **Mirroring the first key can expose only that key to an older app version.** → Treat downgrading after adding more keys as unsupported; include the first-key mirror to preserve basic readability and test that new decoding always prefers the canonical array.
- **Provider chat APIs differ in accepted token parameters.** → Document OpenAI-compatible chat-completions scope and return safe HTTP/invalid-response errors; do not claim universal provider compatibility.
- **A test can incur provider charges or quota use.** → Keep it strictly user initiated, non-streaming, and bounded to one completion token.
- **Moving application startup can affect bundle lifecycle behavior.** → Retain the same activation policy, delegate setup, Info.plist, and custom panel; verify first run, relaunch, login item, settings sheets, and termination.
- **Carbon/local dual delivery can double-toggle.** → Centralize and coalesce same-press transitions, then test focused and unfocused paths before accepting the implementation.
- **Stable IDs are required to discard stale network results.** → Key tests by credential/key/model and validate current vault membership before applying a result.
- **Existing inline-secret fields create two representations.** → Establish one-way normalization, mirror only on write, and add conflict tests proving `apiKeys` wins when present.

## Migration Plan

1. Decode old items without requiring `apiKeys`, restore legacy Keychain/backup secrets, and create one canonical entry when needed.
2. Persist migration only after all restored secrets and stable IDs are resolved; rely on atomic writes and existing `.bak` rotation so the previous encrypted vault survives until replacement succeeds.
3. Continue writing first-key legacy fields and legacy `BackupSecret` entries for basic backward readability.
4. Test fresh vault creation, old inline-secret unlock, old Keychain-secret unlock, old-backup import, new multi-key backup round trip, and a zero-key API record before shipping.
5. Roll back by restoring the pre-migration encrypted backup and previous app build only before adding additional keys. After multiple keys exist, use the new build’s encrypted backup to avoid data loss; do not silently discard non-primary key entries during downgrade.
