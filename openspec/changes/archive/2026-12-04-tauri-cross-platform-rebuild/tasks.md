# Tasks

## 1. Project scaffolding and toolchain

- [x] 1.1 Create the Cargo workspace (`crates/keyman-core`, `src-tauri` app crate) beside the Swift package without touching Swift sources or `Package.swift`; verify `cargo build` and `swift build` both succeed from the same tree.
- [x] 1.2 Scaffold the Tauri 2 + Svelte 5 app (window shell, dev server, base tsconfig/vite config) with the graphite/teal token set as CSS custom properties (light+dark); verify `pnpm tauri dev` opens an empty themed window on macOS.
- [x] 1.3 Port the build-identifier scheme (source-content hash + configuration + timestamp) into a script that stamps both Tauri bundle metadata and a project record file; verify both resolvable identifiers match for a produced build.

## 2. Vault engine in Rust (Milestone 1)

- [x] 2.1 Implement the container envelope in `keyman-core` (JSON envelope, PBKDF2-HMAC-SHA256 210k derivation, AES-256-GCM seal/open) using `aes-gcm` + `pbkdf2`/`sha2`; verify unit tests round-trip encrypt→decrypt against fixture passwords/salts.
- [x] 2.2 Generate cross-implementation fixture vectors (password/salt/iterations → derived key; sealed container bytes) from the Swift suite, assert byte-equality in Rust tests, and add the reverse direction (Rust writes → Swift reads); verify both suites green in one run.
- [x] 2.3 Implement payload schema decode/encode in Rust mirroring the Swift `CredentialItem`/`VaultSettings` Codable rules, including legacy tags-as-string, absent canonical `apiKeys`, missing optional fields, and explicit-empty-array semantics; verify schema fixture files (current, legacy, empty-keys, missing-refs) decode identically to Swift.
- [x] 2.4 Implement secret resolution by stable credential/key IDs, rejecting cross-credential IDs; verify resolution tests match Swift's operational-boundary fixtures (right value per ID; invalid ID errors).
- [x] 2.5 Implement CRUD persistence (create/unlock/upsert/delete/settings update/re-key on password change) with atomic file writes; verify a vault written by Rust opens in the Swift app and vice versa (round-trip both directions).
- [x] 2.6 Implement the lock file (PID+heartbeat, stale detection with confirmation path, release on lock/quit) and a documented refusal for a second live writer; verify two concurrent instances refuse/resolve per the vault-engine spec.
- [x] 2.7 Implement `.keymanbackup` export/import (envelope + vault + per-item secret entries, legacy single-secret normalization to first key on import); verify a Swift-produced backup imports and a Rust-produced backup loads in the Swift app.
- [x] 2.8 Implement auto-lock idle timer and in-memory secret clearing on lock; verify locking clears secrets and requires the master password to continue.

## 3. App shell and OS integration (Milestone 2)

- [x] 3.1 Implement Tauri commands as the typed action boundary over `keyman-core` (unlock/create/lock/list-projection/upsert/etc.) with `State<>` session management; verify commands reject unknown credentials/keys and never serialize secrets into IPC responses.
- [x] 3.2 Implement unlock/create/recovery-phrase UI (first-run setup with password confirmation + one-time phrase display, password unlock, 12-word recovery) wired to the engine; verify the setup→unlock→recover flow on a fixture vault.
- [x] 3.3 Implement OS keyring memory of the master password (opt-in) with unavailable-store degradation to password unlock; verify remembered unlock and denial path on macOS, and the degradation path on a Linux session without libsecret.
- [x] 3.4 Implement clipboard integration with the secret-clearing timer (non-secret copies never cancel an armed clear) using the platform clipboard on each OS; verify paste-out and clearing behavior plus the visible Linux fallback when no clipboard utility exists.
- [x] 3.5 Implement tray/dock presence with quick actions (show/hide, lock, quit) and autostart enable/disable reflecting real platform state; verify tray menu actions and login-item toggling on macOS and one Linux desktop.
- [x] 3.6 Implement the global show/hide shortcut with per-platform default modifiers (⌘⇧K / Ctrl+Shift+K), Caps-Lock-insensitive matching, recording UI with conflict rejection, and exactly-one-toggle per press; verify from another focused app, with Caps Lock on, and repeated presses.

## 4. Credential manager parity (Milestone 3)

- [x] 4.1 Implement list/search/sort/category+tag filters over the public projection with favorites-first ordering; verify filter/sort behaviors match the Swift app's orderings on shared fixtures.
- [x] 4.2 Implement summary cards (favorite, icon, title, key/model count summaries, compact actions) with chevron disclosure, expanded-state accessibility, and exactly-once direct-summary-click toggling; verify disclosure via keyboard and click matches the credential-ui scenarios.
- [x] 4.3 Implement grouped public details (Connection copy/open; API Keys per-key rows with concealed indicators + per-key copy by stable ID; Models with heading test-key selector; Notes & Tags with selectable text and tag chips) using the projection only; verify no secret-bearing payload reaches the frontend by asserting IPC message shapes.
- [x] 4.4 Implement model testing server-side (Rust request to `{baseURL}/chat/completions`, max_tokens 1) with per-model status keyed by credential/key/model triple, stable feedback line, disabled-with-recovery for missing prerequisites, and no request when unavailable; verify success/failure fixtures keep association across key changes and disabled paths start no request.
- [x] 4.5 Port the provider-error redaction (8–20-char prefix/suffix excerpts, Bearer regex, 1200-char cap) with exact-message display when structured text exists and status-only fallback otherwise; verify with the same fixture strings as the Swift suite plus synthetic echo cases.
- [x] 4.6 Implement the credential editor (type, name, account, base URL, multi-model rows, per-key rows with reference + new/replace + leave-empty-to-keep, notes, tags, TOTP secret/algorithm, favorite) with web-native text editing in every field; verify edit round-trips preserve unspecified stored values and duplicate/merge prompts match Swift behavior.
- [x] 4.7 Implement TOTP display (current code + countdown per algorithm) without exposing the secret to the frontend; verify codes agree with the Swift generator's RFC 6238 vectors.
- [x] 4.8 Implement numeric quick-copy (list-context Ctrl/⌘1–9 by platform convention) guarded against active inputs and editor sheets, with visible feedback; verify focused-input and sheet-open cases never touch the clipboard.
- [x] 4.9 Implement the settings surface (theme system/light/dark applied live, auto-lock, clipboard interval, custom categories, backup folder + manual import/export, recovery-phrase management, shortcut recorder) and the settings fields' editing behavior; verify each control takes effect without restart where the platform allows.

## 5. Privacy verification

- [x] 5.1 Add an automated DOM/accessibility privacy sweep (fixture vault with unmistakable synthetic tokens) asserting no full/partial token appears in rendered text, labels, or values across collapsed/expanded/copy/test/click paths; verify zero token occurrences in a full pass.
- [x] 5.2 Verify legacy-record concealment end-to-end in the new UI (legacy single-secret fixture, zero-key fixture, missing-reference fixture) showing concealed/recovery states only; verify against the secret-privacy scenarios.

## 6. Packaging and release (Milestone 4)

- [x] 6.1 Produce per-platform packages (macOS `.app`+dmg with transition bundle identifier `local.keyman.app.tauri`; Windows MSI/NSIS; Linux AppImage+deb for amd64+aarch64); verify each package launches the stamped build identifier on its platform (or VM/CI runner).
- [x] 6.2 Add the CI gate running the cross-implementation fixture vectors + both native test suites on every packaging build; verify a deliberately-broken derivation fails the build.
- [x] 6.3 Run the interactive parity checklist per platform (list/search/sort, disclosure, per-key copy, model testing incl. redacted diagnostics, editor round-trip, backup both directions, settings, unlock/recovery) recording the matrix; verify every checklist row passes or carries an explicit recorded limitation.
- [x] 6.4 Verify side-by-side coexistence with the Swift app on macOS (distinct bundle ids, one-writer lock behavior on a shared vault); verify both apps open the same vault safely in sequence.
- [x] 6.5 Write README/user documentation for the new app (install per platform, vault compatibility, shortcut conventions per OS) and record the delivery decision input for the Swift retirement decision; verify each documented shortcut performs only its described operation.

## Workflow follow-up

- After all tasks complete: review, then archive this change via the archive workflow.
- Swift app retirement is a separate follow-up change once the parity gate is accepted.
- Biometric unlock wiring (Touch ID / Windows Hello) is deferred post-parity as a platform-integration follow-up.
