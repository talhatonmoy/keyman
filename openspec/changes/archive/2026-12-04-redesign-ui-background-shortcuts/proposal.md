# Proposal

## Why

KeyMan’s current interface compresses primary actions into a dense toolbar, presents Settings as one long form, and leaves important controls below comfortable interaction sizes. Core behavior is also unreliable: the frontend’s primary-copy wrapper invokes an unregistered command, closing the configured window can terminate the app instead of preserving background operation, and shortcut replacement can discard a working registration before its replacement succeeds.

This change will make the desktop app coherent, accessible, and dependable as an always-available credential utility without weakening vault privacy or established credential workflows.

## What Changes

- Rebuild the visual hierarchy across setup, unlock, recovery, credential management, editing, dialogs, and Settings using a restrained professional vault aesthetic, semantic light/dark tokens, consistent typography, clear primary actions, and a shared control system.
- Reorganize the credential workspace around prominent search, understandable category/tag filters, scannable credential rows, and useful loading, empty, error, and success states.
- Add a dedicated credential detail view with grouped public information and actions: a master/detail layout on wider windows and a full-width detail pane with Back navigation on smaller windows, preserving list filters, position, and selection.
- Incrementally split the frontend into feature-based vault, credential, and Settings modules with shared UI primitives, typed IPC contracts, nearby tests, and similarly focused native window/shortcut/preference modules.
- Convert Settings into a navigable section list and detail views for Appearance, Shortcut & Behavior, Security, Categories, Backups, and Recovery, with explicit back navigation and reachable actions on smaller windows.
- Repair user-facing command wiring and asynchronous states, beginning with primary-secret copy currently routed to the unregistered `resolve_item_secret` command instead of the existing clipboard-safe `copy_item_secret` command; audit remaining visible workflows and add regression coverage for failures found.
- Keep the process and tray resident when the main window closes, while providing unmistakable explicit Quit actions and preserving lock-on-demand behavior. Hiding or closing the window must not silently discard the unlocked session.
- Make the Settings shortcut recorder display and update the actual active binding, support a non-system-reserved configurable chord such as Ctrl+Q or CmdOrCtrl+Q, validate unsafe chords, preserve the old binding when replacement fails, and synchronize tray/global/local toggles.
- Add end-to-end acceptance checks for vault creation/unlock/recovery, credential CRUD, filtering, copy, TOTP, model testing, Settings persistence, background close/reopen, shortcut changes, and explicit quit.

## Capabilities

### New Capabilities

None. The existing capabilities already own these behaviors.

### Modified Capabilities

- `ui-ux-quality`: Expand app-wide presentation and interaction requirements to cover the full redesigned workspace, dedicated detail navigation, navigable Settings, responsive density, reliable asynchronous actions, and critical workflow feedback.
- `credential-detail-experience`: Move grouped public credential information and actions into a responsive dedicated detail surface with stable selection and preserved workspace context.
- `app-window-and-global-shortcut`: Clarify close-to-background semantics, durable shortcut preference/status, safe reconfiguration, and consistent explicit termination.

## Impact

- Svelte views and shared UI primitives under `src/`, global design tokens and responsive styles in `src/app.css`, and typed command wrappers in `src/lib/api.ts`.
- Tauri window lifecycle, tray menu, shortcut registration, and persisted preference handling under `src-tauri/` and the vault settings model where required.
- Frontend tests, Rust command/window-state tests, and desktop manual acceptance coverage. No secret payload will be added to public projections, frontend state, shortcut preferences, or diagnostics.
- Existing vault file format, cryptographic behavior, clipboard clearing policy, and credential data semantics remain unchanged unless a separately reviewed defect requires otherwise.
