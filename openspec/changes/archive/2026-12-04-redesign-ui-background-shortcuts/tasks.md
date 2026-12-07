# Tasks

## 1. Establish regression coverage and shared UI foundations

- [x] 1.1 Add a frontend command-contract test/inventory for every Tauri wrapper, fix primary copy to use `copy_item_secret` without returning secret material, and verify the previously failing copy invocation test plus `pnpm test:ui` pass.
- [x] 1.2 Refine semantic color, type, spacing, radius, elevation, target-size, focus, and motion tokens in `src/app.css`; extract only reused control primitives and verify existing icon/focus/toast/dialog tests and `pnpm check` pass without a new UI dependency.
- [x] 1.3 Move existing lifecycle, credential, and Settings views incrementally into `src/features/vault`, `src/features/credentials`, and `src/features/settings`, separating shared `src/lib/api` contracts and `src/lib/ui` primitives from feature internals; verify `pnpm check && pnpm test:ui` passes after import-only moves with no behavior change.
- [x] 1.4 Extract native setup/window/shortcut/preference responsibilities into focused Rust modules and document frontend feature-dependency and native state boundaries beside the code; verify `cargo check` and relevant Rust tests pass before behavior changes.
- [x] 1.5 Add light/dark token and reduced-motion coverage, document theme tokens beside the shared styles, and verify contrast pairs, visible 2 px focus indicators, and zero network-font requests in the Vite development runtime.

## 2. Recompose vault and credential experiences

- [x] 2.1 Redesign loading, create, unlock, recovery-phrase, and recovery-input presentations with consistent hierarchy, field help, password visibility, pending states, and errors; verify creation/unlock/recovery success and failure component tests pass.
- [x] 2.2 Rebuild the unlocked workspace header, prominent search/filtering, single primary Add action, secondary Settings/Lock actions, and responsive credential summaries around a selected credential ID; verify search/filter/sort/selection/empty-state tests pass and no secret appears in rendered summaries.
- [x] 2.3 Implement the dedicated credential detail component with grouped public fields and wide master/detail plus narrow full-pane Back layouts, retaining filters and scroll position; verify responsive navigation, selected highlighting, no-selection guidance, focus restoration, and both-theme component tests pass.
- [x] 2.4 Move copy/favorite/model-test/TOTP actions into the detail feature, coordinate Edit/Delete through workspace callbacks, and key async results by source item; verify selection changes, filtered-out selection, deletion, editing, long diagnostics, failure recovery, and duplicate-submission tests never leak stale details or results.
- [x] 2.5 Refine editor forms, duplicate/delete confirmations, and per-action pending recovery, then audit remaining visible credential/lifecycle command wiring and refresh semantics; verify CRUD regression tests characterize fixed defects, save/delete report only after persistence, refresh failure remains distinguishable, and `pnpm check && pnpm test:ui` pass.

## 3. Rebuild Settings as navigable task sections

- [x] 3.1 Implement the Settings section index and explicit Back behavior for Appearance, Shortcut & Behavior, Security, Categories, Backups, and Recovery with descriptions and persisted values; verify section navigation, dirty-close confirmation, Escape, focus restoration, and small-window scrolling tests pass.
- [x] 3.2 Recompose Appearance, Security, Categories, Backups, and Recovery controls with operation-specific pending/success/error feedback and separated destructive actions; verify settings persistence, autostart failure, import/export, password change, and recovery-phrase tests cover success and failure paths.
- [x] 3.3 Add a visually separated Quit KeyMan action wired to explicit native termination, preserve Done/Close as non-terminating, and verify the command contract plus component test distinguishes their invocation paths.

## 4. Implement retained background-window behavior

- [x] 4.1 Extract and unit-test one native visibility controller for tray, global shortcut, and close actions; intercept CloseRequested to hide rather than destroy and verify exactly one show/hide transition, retained webview identity, and no duplicate callback registration.
- [ ] 4.2 Configure hidden launch, tray Show/Hide/Lock/Quit labels and behavior, platform close/quit handling, and any required macOS accessory policy; verify interactive acceptance that launch shows no window, close keeps tray/process/session alive, reopen restores the same screen, and explicit Quit exits.
- [x] 4.3 Add a focused security review/test for hidden-session behavior and tray Lock, verify existing auto-lock is unchanged, unlock remains required after lock/expiry, and no secrets are emitted in visibility commands or logs.

## 5. Implement durable atomic global shortcuts

- [x] 5.1 Implement versioned, non-secret shortcut preference load/save in the app-config directory with atomic replacement and startup defaults; verify missing, valid, malformed, and write-failure cases through Rust tests without modifying the vault schema.
- [x] 5.2 Implement the serialized shortcut registration state machine with preferred/active/error status, register-new-before-unregister-old replacement, rollback, single handler delivery, and explicit default recovery; verify success, parse failure, platform conflict, and persistence failure tests preserve the previous active binding.
- [x] 5.3 Replace Settings’ default-only display with live shortcut status and a recorder that normalizes supported modifiers, handles Ctrl+Q, rejects macOS Cmd+Q and invalid/modifier-only chords, and cancels on Escape; verify recorder, pending, conflict-retry, relaunch status, and accessibility tests pass.
- [ ] 5.4 Exercise global show/hide after ordinary close, tray close, Settings/editor presentation, repeated presses, and Caps Lock; verify each accepted press produces exactly one transition, failed reconfiguration leaves the old global toggle working, and relaunch registers the saved chord before unlock.

## 6. Cross-platform integration and release verification

- [x] 6.1 Run `pnpm check`, `pnpm test:ui`, `cargo check`, and the relevant Rust test suite without production bundling; fix all regressions and verify the Vite and `pnpm tauri dev` development runtimes start successfully.
- [ ] 6.2 Using `pnpm tauri dev`, execute desktop acceptance for creation/unlock/recovery, CRUD/filter/copy/TOTP/model testing, wide and narrow detail navigation with preserved list state, all Settings sections, close/reopen, custom Ctrl+Q, conflict rollback, and explicit Quit at minimum and large window sizes in both themes with keyboard-only and reduced-motion checks; record results and any platform-specific limitation in the change notes.
- [ ] 6.3 Review the final diff against all three delta specs and secret-privacy requirements, verify feature/shared/native dependency boundaries, no unintended legacy Swift or vault-engine changes, no secret-bearing preference/log/UI output, and no unchecked tasks remain before proposing archive.
