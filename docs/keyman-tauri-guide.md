# KeyMan (Tauri) — User Guide

KeyMan is a local-first credential manager for **macOS**, **Windows**, and
**Linux**. This is the Tauri 2 build (Rust engine + Svelte UI) that replaces
the macOS-only Swift app; both read the same encrypted vault, so existing
`keyman.vault` files and `.keymanbackup` backups open unchanged with their
current master passwords.

## Installing

- **macOS**: open the `KeyMan.dmg` and drag **KeyMan.app** into
  `/Applications`. It coexists with the Swift app during the transition
  (this build uses bundle id `local.keyman.app.tauri`).
- **Windows**: run the `KeyMan_<version>_x64-setup.exe` (NSIS) or the `.msi`.
- **Linux**: make the `.AppImage` executable, or install the `.deb`
  (`amd64` and `aarch64` builds are produced).
- Build from source: `pnpm install && pnpm tauri build` (Rust + Node 22).

## Vault compatibility

- The vault container is frozen: PBKDF2-HMAC-SHA256 (210,000 iterations) +
  AES-256-GCM, JSON payload. No migration step is needed for existing files.
- Both apps coexist during the transition: only one writer may hold the
  vault at a time (lock file). A stale lock from a crashed instance is
  detected and requires confirmation before it is broken.
- `.keymanbackup` export/import round-trips between the Swift app and this
  app in both directions.

## Shortcuts

| Shortcut | Scope | Action |
|---|---|---|
| `⌘⇧K` / `Ctrl+Shift+K` | System-wide (recordable in Settings) | Show/hide the KeyMan window — exactly one toggle per press, Caps-Lock-insensitive |
| `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` | Credential list | Copy the n-th visible credential's primary secret. **Never fires while a text field or the editor sheet has focus.** |
| Web-native editing | All text fields | Standard Copy/Cut/Paste/Select All come from the platform webview |

Each documented shortcut performs only its described operation: the global
toggle never copies or tests anything, quick-copy never opens the editor,
and non-secret copies never cancel an armed clipboard clear (secrets are
cleared from the clipboard after the configured interval; content you
pasted yourself is never cleared).

## Privacy model

- The UI renders a **secret-free projection**: key *labels* and stable IDs
  only, never key material. Copy/test actions resolve values server-side
  (in Rust) at the moment of the action.
- Provider test failures display only the provider's own structured
  message, with any echoed credential material redacted.
- Locking (manual or idle auto-lock) clears all in-memory secrets; the
  master password is required to continue.

## Recovery

On first run you receive a 12-word recovery phrase, shown **once**. It can
restore access to the vault if the master password is forgotten (Settings →
Recovery phrase can generate one later if skipped).

## Development

- `pnpm test:ui` — DOM privacy sweep + parity tests (vitest)
- `cargo test --workspace` — Rust engine + interop fixture vectors
- `swift run KeyManTests` — Swift executable spec
- `./scripts/build-identifier.sh` — stamp the build identifier before a
  release build

## Swift retirement — delivery decision input

Parity status against the OpenSpec change `tauri-cross-platform-rebuild`:
engine, interchange fixtures, and the manager UI are implemented and
covered by automated tests (see `docs/parity-checklist.md`); interactive
per-platform rows are recorded there as pending-manual. The retirement
decision for the Swift app is a separate follow-up change once the parity
gate (interactive checklist) is accepted.
