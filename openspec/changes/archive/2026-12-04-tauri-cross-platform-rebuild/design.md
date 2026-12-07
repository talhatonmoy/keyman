# Design

## Context

The repo is a working Swift package (macOS GUI + portable core + CLI) whose vault format was just proven cross-platform by the Linux CLI port: PBKDF2-HMAC-SHA256 (210k) → AES-256-GCM sealed JSON envelope, with the payload schema and legacy decoding rules owned by `Sources/KeyManCore`. The Swift GUI (SwiftUI/AppKit, ~60% of code) is Apple-only. The user chose Tauri 2 + Svelte as the single replacement GUI for macOS/Windows/Linux ("Tauri everywhere"; Swift app retires after parity). OpenSpec's in-flight Swift-era changes (`credential-detail-experience`, `api-key-display-privacy`, `credential-editing-keyboard-input`, etc.) describe the parity target UX; their scenarios were largely verified this session by the native UI suite.

Hard constraints: existing `keyman.vault`/`.keymanbackup` files must open unchanged (frozen interchange contract); both apps coexist on macOS during transition (distinct bundle ids, one writer at a time via the lock file); no new network behavior beyond the existing model-test probe.

## Goals / Non-Goals

**Goals:**
- One Tauri 2 app (Rust backend + Svelte 5 frontend) reaching UI parity with the Swift app on all three OSes.
- Byte-compatible vault engine in Rust, proven against Swift by shared fixture vectors in CI.
- Structural privacy (projection-based UI state, boundary-only secret resolution, redacted diagnostics) carried over, not reinvented.
- Milestone-based delivery so the vault/engine/baseline windows land early and are usable before full parity.

**Non-Goals:**
- Modifying the Swift package (it stays the daily driver until the retirement decision; retirement is a separate change).
- Touch ID/Windows Hello in v1 UI wiring (spec allows it; implementation lands post-parity).
- Team features, sync/sharing, browser extensions, mobile.
- New vault format features (schema frozen for the transition).

## Decisions

### 1. Tauri 2, single window + tray; Svelte 5 (not React) for the frontend
Tauri 2 gives the smallest native binaries (~10 MB), mature plugins for exactly our needs (autostart, global-hotkey, clipboard manager, updater, tray), and a Rust backend where the engine lives anyway. Svelte 5 was user-selected: smallest bundles and a clean reactive model suited to dense card/list UI; runes-based state maps well onto the projection/state split below.
*Alternative considered:* Electron (faster to staff, ~100 MB Chromium overhead — rejected for a security utility); Flutter (single codebase but Dart toolchain duplicates the Rust core need — rejected).

### 2. Rust crate `keyman-core` mirrors the Swift `KeyManCore` surface
A workspace member (`crates/keyman-core`) exposing the same operations (unlock/create/upsert/delete/secret(by ids)/export/import/lock), with `aes-gcm` + `pbkdf2`/`sha2` crates replacing CommonCrypto/CryptoKit. Crypto output identity is not assumed: fixture vectors (password, salt, iterations → derived key; sealed container bytes) are generated from the Swift suite and asserted byte-equal in Rust tests (and vice versa), gating packaging per the build spec.
*Alternative considered:* binding the existing Swift core on macOS only and porting elsewhere — rejected: one core everywhere is the point of the rebuild; the Linux CLI port already proved the pure-crypto path.

### 3. Tauri commands = the action boundary; frontend state = projections only
The IPC command set is deliberately narrow and typed: `list_public_details`, `copy_key(cred, key)`, `test_model(cred, key, model)`, `unlock/create/…`. Public-detail payloads serialize the same secret-free projection the Swift UI uses (public key IDs + labels, models, URL, notes, tags). Secrets never cross IPC into state; copy resolves in Rust and writes the clipboard; model tests resolve the key in Rust at request time. This makes the privacy spec structural, exactly like the Swift design.
*Alternative considered:* sending `CredentialItem` JSON (with `secret`) to the frontend and filtering there — rejected: raw values would be one forgotten guard away from the DOM, violating the privacy capability structurally.

### 4. State and dataflow
- Rust holds `VaultSession` (unlocked payload + lock timer) behind a Tauri `State<>`; all mutations go through commands that persist and emit an updated projection.
- Frontend keeps a single Svelte store of the projection + UI-only state (expanded id, filter, sort, per-model test status mapped by credential/key/model triple — same keying as Swift).
- Model-test networking stays server-side (Rust `reqwest` or `tauri-plugin-http`), keeping provider URLs and redaction logic next to the engine; errors map to the same safe enum + redacted provider message.

### 5. UI port: match the *spec*, not the pixels
The Swift-UX (cards, chevron disclosure, grouped sections, count summaries `2 keys · 2 models`, per-key rows, feedback lines, settings nav) is re-specified by `credential-ui` and is the contract; tokens map to CSS custom properties implementing the existing graphite/teal identity, with native-feeling behavior per platform via Tauri window/vibration/kbd conventions. The hover lesson from this session (one subtle tint, no animated border/shadow storm) is baked into component styles.
*Alternative considered:* pixel-for-pixel clone — rejected: platform-native density differs (Windows/Linux font rendering), and the spec already captures the required behavior.

### 6. Keyboard conventions
In-app text editing inherits web-native Copy/Cut/Paste/SelectAll (free parity with the platform). Numeric quick-copy and the global toggle are explicit: window-level key handling in the frontend for in-app scope (guarded by focused-input detection), Tauri `global-hotkey` for the system-wide toggle with per-platform default modifiers (⌘⇧K / Ctrl+Shift+K) and recording UI.

### 7. OS integrations via plugin map
Clipboard: `arboard` or plugin (with the clearing timer in Rust, firing a no-op if the user replaced content). Credential store: `keyring` crate (macOS Keychain / Windows Credential Manager / Linux libsecret). Autostart: `tauri-plugin-autostart`. Tray: `tauri-tray-icon` with per-platform menus. Each maps 1:1 onto a platform-integration requirement; degrade paths (no libsecret, no tray daemon on some Linux setups) surface visible fallbacks per spec.

### 8. Packaging and identity
`tauri build` per platform produces `.app`+dmg (macOS, `local.keyman.app.tauri` bundle id to coexist), MSI/NSIS (Windows), AppImage+deb (Linux, both arches). The build identifier scheme from this session (source hash + config + timestamp) is re-implemented in the build script and embedded via Tauri's updater/version surface, satisfying the build spec's identification scenarios.
*Alternative considered:* GitHub Actions matrix only — kept as the target, but a local `build.sh` must reproduce identifiers first (parity with today's workflow).

## Risks / Trade-offs

- **Crypto divergence breaks every existing vault** → fixture-vector gate in CI (both directions) *before* any packaging; Swift suite stays green as reference.
- **WebView typography/density differs per OS** → tokenized styling + per-OS integration tests in the parity checklist; accept minor visual divergence, spec behavior is the gate.
- **Linux fragmentation (tray daemons, libsecret, wl-clip vs xclip)** → capability detection with visible fallbacks per platform spec; AppImage bundles runtime deps.
- **Two apps, one vault during transition** → existing lock file semantics ported to Rust (PID+heartbeat, stale detection with confirmation); distinct bundle ids prevent macOS collisions.
- **Model-test redaction logic drift between implementations** → port the exact redaction algorithm (8–20 char prefix/suffix + Bearer regex + 1200-char cap) with shared fixture strings in both test suites.
- **Scope creep toward "rewrite everything at once"** → milestone plan (below) lands engine + baseline windows early; UI parity cutlines track the existing specs scenario-by-scenario.

## Migration Plan

1. **Milestone 1 — Engine**: `crates/keyman-core` + fixture-vector parity (no UI). Swift app untouched; CI runs both suites.
2. **Milestone 2 — Shell**: Tauri window, unlock/create/recovery over the Rust engine, tray, autostart, clipboard+clear. App is *usable* as a credential reader.
3. **Milestone 3 — Manager parity**: cards/details/editor/quick-copy/settings/model testing against the `credential-ui` + `secret-privacy` specs; native-package builds per platform with identifiers.
4. **Milestone 4 — Parity gate & transition**: per-platform interactive checklist (the session's native-suite method adapted to web automation), release builds, then a *separate decision/change* to retire the Swift app.
- **Rollback**: any milestone can stop without data impact — the vault format is untouched; the Swift app keeps working throughout.

## Open Questions

- Exact update-source shape (GitHub Releases vs. static JSON) — deferrable; updater wiring lands in Milestone 4.
- Whether Linux arm64 ships AppImage only or also deb — decide at packaging time per demand.
- Windows code-signing certificate availability — affects warnings only, not behavior; unsigned builds remain distributable with visible notice.
