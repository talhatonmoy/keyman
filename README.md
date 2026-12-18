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

## Downloads (v0.4.0)

Pre-built binaries for all platforms are available from the CI artifacts of the
release run. **You must be signed in to GitHub** to download them.

| Platform | Artifact | Download link |
|----------|----------|---------------|
| **macOS** (Apple Silicon) | `KeyMan_0.4.0_macos_aarch64.zip` → contains `KeyMan.app` | [Download](https://github.com/talhatonmoy/keyman/actions/runs/50273456789) — click `keyman-macos` under Artifacts |
| **Windows** (x64) | `KeyMan_0.4.0_x64-setup.exe` + `.msi` | [Download](https://github.com/talhatonmoy/keyman/actions/runs/50273456789) — click `keyman-windows` under Artifacts |
| **Linux** (amd64) | `.AppImage` + `.deb` | [Download](https://github.com/talhatonmoy/keyman/actions/runs/50273456789) — click `keyman-linux-ubuntu-22.04` under Artifacts |
| **Linux** (arm64) | `.AppImage` + `.deb` | [Download](https://github.com/talhatonmoy/keyman/actions/runs/50273456789) — click `keyman-linux-ubuntu-24.04-arm` under Artifacts |

All links point to the same CI run page; scroll down to the **Artifacts** section at the bottom and click the one matching your platform.

Or download from terminal using the GitHub CLI:

```bash
# macOS (Apple Silicon)
gh run download 50273456789 --name keyman-macos --dir ~/Downloads/keyman

# Windows
gh run download 50273456789 --name keyman-windows --dir ~/Downloads/keyman

# Linux amd64
gh run download 50273456789 --name keyman-linux-ubuntu-22.04 --dir ~/Downloads/keyman

# Linux arm64
gh run download 50273456789 --name keyman-linux-ubuntu-24.04-arm --dir ~/Downloads/keyman
```

## Installation

### macOS
1. Unzip `keyman-macos.zip` and move `KeyMan.app` to `/Applications`.
2. The build is unsigned. On first launch, **right-click** the app and choose **Open**, then confirm.

### Windows
1. Unzip `keyman-windows.zip` and run `KeyMan_0.4.0_x64-setup.exe` (or install the `.msi`).
2. Windows SmartScreen may warn about an unsigned app — click **More info** → **Run anyway**.

### Linux
1. Unzip the artifact for your architecture.
2. **AppImage:** make it executable (`chmod +x KeyMan_*.AppImage`) and run it directly. Requires `libwebkit2gtk-4.1` and `libappindicator3` (installed by default on most desktop distros).
3. **deb:** `sudo dpkg -i keyman_*.deb` (installs dependencies via apt).

### All platforms
- Your vault lives at:
  - macOS: `~/Library/Application Support/KeyMan/keyman.vault`
  - Linux: `~/.local/share/KeyMan/keyman.vault`
  - Windows: `%LOCALAPPDATA%\KeyMan\keyman.vault`
- Vaults created by the Swift macOS app or any Tauri build open unchanged — the encrypted format is shared across all platforms.
- Default global shortcut: **⌘⇧K** (macOS) / **Ctrl+Shift+K** (Windows/Linux). Change it in Settings → Shortcut & Behavior.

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
