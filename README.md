# KeyMan

Personal macOS menu bar app for storing API keys and passwords locally.

## Build

```bash
./build.sh
```

The app bundle is created at:

```text
build/KeyMan.app
```

## Storage

- Local encrypted vault: `~/Library/Application Support/KeyMan/keyman.vault`
- Secrets: macOS Keychain service `KeyMan`
- Backups: encrypted `.keymanbackup` files selected/exported from the app

## Multiple API Keys

API-key credentials can store several keys. Each key accepts an optional
reference name (e.g. "Production"); unnamed keys show positional labels
("Key 1", "Key 2"). In expanded card details every key is listed with a
concealed value and its own copy action — key values are never displayed.
The card copy button copies directly when one key exists, or lets you pick
a key when several exist. Existing single-key entries migrate automatically
on first unlock; the first key stays readable by older app versions, but
downgrading after adding multiple keys is not supported (secondary keys
would be invisible to the old build).

## Model Testing

When an API-key credential has a valid HTTP(S) base URL and at least one
stored key, every model row in expanded details shows a **Test Model**
button. Testing sends one minimal, non-streaming OpenAI-compatible request
to `{baseURL}/chat/completions` (`"Ping"`, `max_tokens: 1`) using the key
you pick from the key menu above the model list — a tiny amount of provider
quota may be consumed, and nothing is sent until you click. Results are
session-only feedback (success, HTTP status, timeout, or unreadable
response); provider response bodies and your keys are never displayed or
stored. Structured provider error messages are shown so you can see its specific
reason for failure; credential values and excerpts are redacted if a provider
echoes them. Raw response bodies are never shown. Providers that don't implement
the OpenAI chat-completions shape will report an error rather than a verified model.

## Keyboard & Privacy

**Editing:** Command-C, Command-X, Command-V, and Command-A work in the
focused field for copy, cut, paste, and select-all. This includes secure
API-key fields, note bodies, model/base URL inputs, and settings fields.
Selected public notes, models, and URLs can also be copied through Copy or
the context menu without expanding or collapsing their card.

**Quick copy:** when the credential list—not a text input or sheet—has focus,
Command-1 through Command-9 copies the first through ninth items in the
current filtered/sorted order. API keys are copied without showing their
values. The matching shortcut appears in relevant Copy tooltips.

**Open/close:** default Command-Shift-K opens or closes the panel, including
when another app is active or an editor is open. Caps Lock does not change
its matching. You can record a different shortcut in Settings.

Expanded API details never display full or partial key values, including
last-four-character previews. Copy and model testing resolve keys privately
by stable credential/key IDs. VoiceOver key actions announce references or
positional labels, not secret values or storage identifiers.

## First Run

Open `build/KeyMan.app`. If macOS blocks the unsigned personal app on first launch, right-click the app and choose `Open`.

## Cross-platform rebuild (Tauri 2)

This repository now contains a second GUI: a **Tauri 2 + Svelte** app
(`src-tauri` + `src/`) that runs natively on **macOS, Windows, and Linux**
and reads the same encrypted vault as the Swift app. The Swift app stays
the daily driver until parity is accepted; see the change
`openspec/changes/tauri-cross-platform-rebuild` and:

- **User guide:** [docs/keyman-tauri-guide.md](docs/keyman-tauri-guide.md) —
  install per platform, vault compatibility, shortcut conventions
- **Parity matrix:** [docs/parity-checklist.md](docs/parity-checklist.md) —
  automated vs pending-manual rows per platform

Quick start for the new app:

```sh
pnpm install
pnpm tauri dev     # themed window + engine
pnpm test:ui       # DOM privacy sweep + parity tests
cargo test --workspace
```

Both suites run in CI together with the cross-implementation fixture
vectors (`.github/workflows/ci.yml`).
