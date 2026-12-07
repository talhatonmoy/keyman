# Interactive Parity Checklist — Tauri rebuild (`tauri-cross-platform-rebuild`)

Status matrix for the OpenSpec change's task 6.3. Rows are either
**verified-automated** (an in-repo test asserts the behavior) or
**pending-manual** (needs a human on that platform/OS session, with the
specific manual steps listed).

Legend: ✅ verified · 🔶 pending-manual (steps listed) · ➖ n/a on platform

| Row | macOS | Windows | Linux |
|---|---|---|---|
| List / search / sort / filters (favorites-first) | ✅ `tests-ui/ordering.test.ts`, `tests-ui/privacy.test.ts` | 🔶 same DOM suite runs on CI | 🔶 same DOM suite runs on CI |
| Summary cards + chevron disclosure (keyboard + click, exactly-once) | ✅ `tests-ui/privacy.test.ts` (click) + native button activation | 🔶 | 🔶 |
| Per-key copy by stable ID (concealed indicators) | ✅ `tests-ui/privacy.test.ts` + `command_boundary.rs` | 🔶 | 🔶 |
| Model testing incl. redacted diagnostics | ✅ `modeltest.rs` (fixture strings + echo cases) + `tests-ui/privacy.test.ts` (triple keying) | 🔶 | 🔶 |
| Editor round-trip (leave-empty-to-keep, duplicate/merge) | ✅ `editor_save.rs` | 🔶 | 🔶 |
| Backup both directions | ✅ `backup_interop.rs` + Swift `testRustBackupInteroperability` | 🔶 (same file-format suite) | 🔶 |
| Settings (theme live, auto-lock, clipboard, categories, backup, recovery, shortcut recorder, autostart) | ✅ `tests-ui/settings.test.ts` (theme live, autostart) + engine tests | 🔶 autostart (Registry) | 🔶 autostart (XDG autostart) |
| Unlock / recovery phrase | ✅ `recovery_flow.rs` + UI unlock flow in privacy sweep | 🔶 | 🔶 |
| Clipboard clearing (paste-out + visible fallback) | ✅ semantics: `os.rs` tests (manual `--ignored` run for paste-out); 🔶 manual paste-out on each OS | 🔶 | 🔶 wl-clip/xclip fallback |
| Tray menu actions (show/hide, lock, quit) | 🔶 manual: click each tray item | 🔶 | 🔶 tray daemon variance |
| Login-item (autostart) toggling | ✅ command surface + macOS keyring-style parity; 🔶 manual toggle in System Settings | 🔶 Task Manager | 🔶 `~/.config/autostart` |
| Global show/hide shortcut (from another app, Caps Lock on, repeated presses) | 🔶 manual: focus another app, press ⌘⇧K with Caps Lock on, press repeatedly — exactly one toggle per press | 🔶 Ctrl+Shift+K | 🔶 Ctrl+Shift+K |
| Keyring remembered unlock + denial path | ✅ macOS scripted round-trip (save→load→delete→NoEntry); 🔶 manual unlock flow | 🔶 Credential Manager | 🔶 libsecret present/absent |
| Side-by-side coexistence with the Swift app (distinct bundle ids, one-writer lock) | ✅ engine lock semantics (`lockfile` + `store_crud`); 🔶 manual: run both apps against one vault in sequence | ➖ | ➖ |
| Per-platform package launches stamped identifier | ✅ macOS (below); CI matrix builds Windows/Linux | 🔶 CI runner | 🔶 CI runner |

## Recorded limitations

1. **`KeyManApp` (SwiftUI) target cannot compile on this machine** —
   Command-line-tools toolchain lacks `SwiftUIMacros`; needs full Xcode.
   Does not affect the interchange contract (`KeyManCore`/`KeyManTests`
   build and run green).
2. **arboard off-main-thread segfaults under `cargo test` on macOS** —
   the two pasteboard tests are `#[ignore]`d; run them in an interactive
   session: `cargo test -p keyman-app -- --ignored clipboard`.
3. **Windows/Linux packaging** requires those runners — provided by the CI
   matrix in `.github/workflows/ci.yml` (`package-windows` /
   `package-linux`).
4. **Recovery unlock for Swift-written vaults** falls back to the Swift-era
   direct seed credential (which cannot open a password-created vault);
   Rust-created vaults additionally store a `keyman.recovery` sidecar with
   the master password wrapped under the seed so the phrase genuinely
   restores access. Payload schema untouched.
