# Proposal

## Why

API-provider records currently hold only one key, expanding a card exposes that key unintentionally, and users cannot verify configured models from KeyMan. First-launch window behavior and the configured global open/close shortcut also make the menu-bar app unreliable to enter and dismiss.

## What Changes

- Allow an API-key credential to contain multiple keys, each with a stable identity, a secret, and an optional user-supplied reference name; existing single-key records must migrate without losing their secrets.
- Add masked-only key rows with per-key copy actions and keep API-key material out of the public card details, including when the details/eye action is used.
- Make the non-interactive area of every credential card open its public details; favorite, copy, menu, model-test, and other explicit controls must retain their own actions.
- Show models and other non-secret metadata in public details. Add a **Test Model** action beside every model when a base URL and at least one key are available.
- Implement model tests as small OpenAI-compatible `POST {baseURL}/chat/completions` requests using a user-selected key when multiple keys exist. Display deterministic loading, success, and safe failure feedback without exposing request authorization or response bodies that may echo secrets.
- Prevent the empty scene/window from appearing at first launch; the app should create only its hidden custom panel until the user explicitly opens KeyMan.
- Repair and verify the configured global open/close shortcut both while KeyMan is focused and while another app is active, including immediately after changing the shortcut.
- Preserve single-key behavior for non-API credentials and keep legacy vaults and backups readable.

## Capabilities

### New Capabilities

- `provider-credential-management`: Owns multiple named API keys per provider record, legacy migration, secret-safe copying, editing, persistence, and backup/restore behavior.
- `model-connectivity-testing`: Owns model-test availability, key selection, OpenAI-compatible requests, request lifecycle, and non-sensitive result feedback.
- `credential-public-details`: Owns public card expansion, secret-free details, and the separation of card navigation from explicit credential actions.
- `app-window-and-global-shortcut`: Owns launch window visibility and reliable user-configured open/close behavior for the custom KeyMan panel.

### Modified Capabilities

None. The project currently has no archived main capability specs.

## Impact

- `Sources/KeyManCore/Models.swift`: API-key entry and draft models, Codable migration, equality/search behavior, and backup payload compatibility.
- `Sources/KeyManCore/VaultStore.swift`: per-key upsert/read/delete and backup/import support while retaining the existing encrypted-vault approach.
- `Sources/KeyMan/AppState.swift`: editor initialization, key-specific copy operations, model-test state and orchestration.
- `Sources/KeyMan/Views.swift`: multi-key editor, public details, per-model test actions/results, and click-target separation.
- `Sources/KeyMan/KeyManApp.swift`: first-launch scene/window ownership and global/local shortcut delivery and registration.
- New core networking/request code may use Foundation `URLSession`; no third-party dependency is required.
- `Tests/CoreTests.swift` and focused test helpers: migration, persistence, request-building, redaction, and shortcut-matching coverage, supplemented by manual macOS UI checks.

### Planning Assumptions

- Model testing targets OpenAI-compatible chat-completions endpoints, not provider-specific native APIs or streaming responses.
- A minimal non-streaming test may consume a small amount of provider quota; the UI must make the outbound test explicit and user initiated.
- API-key details never offer a reveal action from the card. Existing secure editing behavior for a value being typed is outside this privacy regression fix.
