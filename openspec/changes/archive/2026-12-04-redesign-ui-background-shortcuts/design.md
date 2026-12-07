# Design

## Context

The active desktop target is Svelte 5 + TypeScript with Tauri 2 and a shared Rust vault core; legacy Swift sources are not the implementation target for this change. Views and global styles currently concentrate most presentation in `App.svelte`, `MainView.svelte`, `EditorView.svelte`, `SettingsView.svelte`, and `app.css`. Existing SVG, toast, confirmation, focus-trap, and escape-stack primitives should be retained and hardened rather than replaced.

Window and shortcut behavior is concentrated in `src-tauri/src/main.rs`. All window-opening paths call equivalent but separate visibility logic. Shortcut updates unregister all bindings before registering the replacement, while Settings reads the platform default rather than the active saved value. Launch configuration currently creates a visible main window. The existing primary-copy frontend alias points at an unregistered command, even though Rust exposes a clipboard-safe implementation.

Behavioral contracts are in the two delta specs beside this document.

## Goals / Non-Goals

**Goals:**
- Establish reusable frontend composition and design tokens without introducing a second UI framework.
- Make all critical action paths testable through the typed Tauri wrapper boundary.
- Centralize native window visibility, shortcut registration, and preference state.
- Preserve session privacy, frontend secret exclusion, and current vault compatibility.

**Non-Goals:**
- No routing/state framework, component-suite dependency, or wholesale rewrite of the Rust vault engine.
- No new telemetry, cloud synchronization, browser extension, or mobile target.
- No change to encryption, recovery-phrase generation, clipboard clearing rules, or auto-lock durations.
- No “close means quit” compatibility option; explicit quit remains available.
- No production bundling or packaged-app build is required for routine implementation testing; this work is verified through development servers/runtime, type checks, and automated tests.

## Decisions

### 1. Use a restrained native desktop design system

Refine the existing graphite/teal identity into semantic surfaces (`app`, `sidebar`, `raised`, `inset`, `overlay`), foreground levels, accent, status, border, focus, spacing, radius, elevation, type, and 150–300 ms motion tokens. Use system-native typography with Inter only as an already-available fallback, not a network font dependency. Keep dense credential data readable through 14 px minimum body text, stronger titles, tabular metadata, and consistent 4/8 px spacing.

Use local stroke-consistent SVG icons and labeled controls. Retain System/Light/Dark theme behavior, applying the persisted theme before first usable render to avoid an appearance flash. Respect reduced motion and verify 4.5:1 text contrast independently in both themes.

**Alternative considered:** Adopting shadcn/Tailwind or shipping a new icon/font package. Rejected because this Svelte app already has working primitives and native styling; the added dependency and conversion cost would not improve reliability.

### 2. Decompose the workspace, credential details, and Settings around user tasks

Keep `App.svelte` responsible for vault lifecycle, top-level screen selection, and modal hosts. Compose the unlocked screen into a branded app header/sidebar, search-and-filter region, credential list/summary rows, and a credential detail surface. One primary Add button dominates; Settings and Lock are secondary. Preserve existing keyed list ordering and public projection types.

A selected credential ID owned by the credentials feature is the single source of truth. On wide windows, the selected item appears in a master/detail layout; below the layout breakpoint, selecting an item replaces the list region with a full-width detail pane and Back control. The list/search/filter/scroll state stays mounted or otherwise retained while the narrow detail pane is open. Selection resolves only from the current public projection: filtered-out or deleted IDs clear detail content rather than render stale data.

The detail feature owns its public-info groups and copy/favorite/edit/delete/model-test/TOTP action coordination, keyed by credential ID. It delegates persistence to typed IPC and delegates editor/confirmation presentation to the workspace. Async result state is keyed by item/action so completion after selection changes cannot overwrite the newly selected item.

Settings becomes local list/detail navigation with six sections. Each detail is a focused form with Back, inline descriptions, section-specific status/errors, and a sticky or reachable footer only where needed. Theme and security settings stay separate from advanced backup/recovery actions; Quit is visually separated from Done and destructive recovery operations.

Add small shared Svelte primitives for buttons, icon buttons, fields, section headings, status messages, and loading/empty states when duplication warrants them. Use pending flags per operation rather than one global busy state, and disable only the initiating action to avoid freezing unrelated browsing.

**Alternative considered:** Keeping inline card expansion or the single scrollable Settings sheet. Rejected because inline expansion leaves complex details cramped and does not provide dedicated navigation, while the long Settings sheet does not satisfy section-list/back-navigation behavior.

### 3. Organize code by feature with explicit shared boundaries

Restructure incrementally into `src/features/vault` (create/unlock/recovery lifecycle), `src/features/credentials` (workspace/list/filter state, detail groups/actions, editor), and `src/features/settings` (index plus six detail sections and shortcut controls). Keep `src/lib/api` for public projection/settings types and typed IPC only, `src/lib/ui` for generic primitives and accessibility utilities, and colocate feature-specific tests with each feature. `App.svelte` composes features rather than owning their internal view concerns.

Extract existing behavior bottom-up: move pure filtering/selection helpers first, then presentational list/detail components, then workflow orchestration. Feature components may import shared API/UI modules, but sibling features communicate through typed props/callbacks owned by their parent instead of importing each other’s internals. Avoid circular imports, implicit global stores, and barrel files that re-export an entire feature.

Within `src-tauri/src`, keep `main.rs` limited to application setup and command registration. Extract cohesive `window.rs`, `shortcuts.rs`, `app_preferences.rs`, and platform integration responsibilities; keep the existing vault commands thin over `keyman-core`. Native state remains in managed thread-safe state rather than component-like globals. Document these import/dependency rules near the source and verify them through the normal type, test, and development-runtime checks.

**Alternative considered:** Splitting arbitrarily into many tiny files or introducing a global router/store. Rejected because boundaries should follow workflows and state ownership, not line count; existing small components stay intact until extraction provides a clear benefit.

### 4. Treat the command wrapper as an explicit reliability boundary

Route primary copy through `copy_item_secret`, remove the accidental public `resolveItemSecret` alias, and inventory every exported wrapper against `tauri::generate_handler!`. Add a test or generated manifest check so frontend command names cannot drift silently. Keep clipboard-safe commands returning labels/status only.

Wrap view actions in small `try/catch/finally` flows with per-action pending state and user-facing errors. On mutation success, await the public-details refresh before announcing completion; on refresh failure, distinguish “saved, refresh failed” from save failure. Avoid optimistic deletion or save updates that could misrepresent persisted state.

Audit credential CRUD, duplicate resolution, filtering, editor keyboard suppression, TOTP lifecycle, model testing, backup import/export, password/recovery, autostart, and URL opening. Repair confirmed defects within those workflows and characterize each with a failing regression test before the fix where practical.

**Alternative considered:** A generic global request store intercepting all invocations. Rejected because operation-specific pending/error semantics are clearer and avoid suppressing independent actions.

### 5. Centralize window visibility and intercept close

Add one native visibility controller used by the global shortcut, tray Show/Hide, window Close, and any local close command. It looks up the single `main` window, toggles visibility exactly once, and focuses it when showing. Intercept `CloseRequested`, prevent destruction, and call hide. Set the configured main window not visible at launch so only the tray appears until explicit activation.

Add a dedicated `quit_app` command for Settings; tray quit and platform Cmd+Q keep normal termination. On macOS, use accessory/background presentation if required to keep the tray utility usable without a persistent Dock-window identity. Do not recreate the webview on every toggle; this preserves frontend navigation and vault session.

**Alternative considered:** Destroying/recreating the window or launching a separate background helper. Rejected because hidden retained webviews are simpler and preserve state without another process.

### 6. Manage shortcuts as a small native state machine

Store a non-secret app preference containing the normalized preferred chord and, if registration failed at launch, enough status to explain that the preferred binding is inactive. Place it in Tauri’s application-config directory as a small versioned JSON file, independent of the encrypted vault, using safe atomic file replacement. No passwords, item data, or secret values enter this file.

Initialize registration during Tauri setup using one handler installed through the plugin builder; routing by registered shortcut avoids stacking callbacks. Maintain `preferred`, `active`, and `registrationError` state returned by `get_global_shortcut_status`. Changes run under one mutex:

1. Parse and validate the candidate, including platform-reserved Cmd+Q rejection and required modifier/non-modifier rules.
2. Register the new chord while the old chord remains active.
3. Only after success, unregister the old chord and persist the new preference atomically.
4. Update active state and return status; on any failure unregister only a partially added new chord where needed and leave old preference/state untouched.

Settings consumes actual status rather than `get_default_shortcut`. The recorder supports Escape/Cancel, pending registration, conflict retry, and normalized display such as `Ctrl+Q` or `CmdOrCtrl+Q`. Revert to the platform default only as an explicit recovery action; do not silently overwrite a failed custom preference.

**Alternative considered:** `unregister_all()` followed by registration. Rejected because a conflict creates a window with no global shortcut and contradicts the Settings error message. Storing this preference only in vault settings was also rejected because it must be available before unlock and after relaunch.

### 7. Verify through the development runtime

Run the Vite development server for fast frontend/component inspection and use `pnpm tauri dev`, which starts the configured frontend server, for full desktop acceptance including tray, close/reopen, global shortcuts, and Settings. Reuse the managed development process while iterating and confirm frontend hot updates in that running app. Keep `pnpm check`, `pnpm test:ui`, `cargo check`, and targeted Rust tests as regression gates; do not run `pnpm build`, `tauri build`, or create release packages solely to test this change.

**Alternative considered:** Verifying every increment with production builds. Rejected because it adds substantial compile/package time without improving the UI and native interaction coverage provided by the development runtime.

## Risks / Trade-offs

- **[Registering the new chord while retaining the old briefly exposes two bindings]** → Keep the transition scoped and serialized; remove the old immediately after success and test rollback branches with a shortcut-adapter abstraction.
- **[A conflicting stored shortcut at launch cannot be active]** → Keep tray access available, expose preferred/inactive/error status in Settings, and offer re-record or explicit default recovery without data loss.
- **[Close interception can make termination appear broken]** → Route only Close to hide, retain tray/Settings/platform Quit, and test process exit separately from window visibility on each supported desktop OS.
- **[Retaining an unlocked hidden webview increases exposure duration]** → Preserve existing explicit Lock and auto-lock behavior, make lock state visible on reopen, and never extend auto-lock or clipboard-clear timeouts.
- **[Responsive decomposition may regress keyboard/focus behavior]** → Reuse focus-trap/escape-stack, add component tests for focus restoration and modal interactions, and manually test smallest/largest supported windows plus reduced motion.
- **[Large-scale file movement can mix harmless restructuring with behavior changes]** → Migrate feature boundaries in small import-only steps with tests after each step; land selection/detail behavior separately and review final diffs for accidental vault-engine changes.
- **[Selection can become stale after refresh, filtering, deletion, or lock]** → Store only the selected ID, derive the item from current public data, clear invalid selection, and key all async result state by source item/action.
- **[Per-action busy flags add repeated view logic]** → Extract only demonstrated repeated patterns; avoid a broad store abstraction until it simplifies multiple workflows.

## Migration Plan

1. Add characterization tests, then move existing vault/credential/Settings and native responsibilities into feature modules with import-only changes before altering behavior.
2. Land token/primitive and command-boundary changes, then implement selected-ID master/detail navigation and recompose Settings while keeping tests running.
3. Add preference loading with no saved file defaulting to the existing platform chord (`CmdOrCtrl+Shift+K` on macOS, `Ctrl+Shift+K` elsewhere). Existing users require no vault migration.
4. Enable centralized close/shortcut behavior only after registration and visibility unit tests are in place.
5. Roll back UI composition independently if visual regressions arise. For native rollback, restore startup-default registration and visible close behavior; the preference file is additive and can remain harmlessly unused or be deleted to reset to the default chord.
