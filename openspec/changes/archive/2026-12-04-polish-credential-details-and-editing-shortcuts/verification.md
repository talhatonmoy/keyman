# Verification Record — polish-credential-details-and-editing-shortcuts

Date: 2026-12-03 (Asia/Dhaka)
Toolchain: Swift 6.4, CommandLineTools, SDK `MacOSX26.5.sdk` (per spec; default SDK lacks SwiftUI macro plugins)

## Automated checks

- `./test.sh` (with `SDKROOT=MacOSX26.5.sdk`): **46/46 core tests pass**, including secret-free projection, legacy/canonical concealment, edit-menu/quick-copy routing, per-key ID resolution.
- `git diff --check`: clean.

## Native UI verification suite (debug build, isolated fixture vault)

Runner: `DebugUISuite` (KEYMAN_UI_FIXTURES=1, KEYMAN_UI_AUTORUN=1, isolated `KEYMAN_APP_SUPPORT`, fixture-only URL protocol — no real network). **Final run: 143 PASS / 0 FAIL.**

Coverage proved:

- Edit menu installs with undo/redo/cut/copy/paste/selectAll.
- Full/prefix/suffix concealment of all three synthetic tokens across collapsed, expanded, model-feedback, public-text-click, summary-tap, and legacy states.
- Per-key copy by stable ID returns exactly the intended synthetic value; no reveal-state population.
- Shared model-heading key selector changes only the intended credential; results stay associated to the right key/model.
- Unavailable-state guidance visible; Test Model disabled and cannot start a request.
- Direct summary click toggles exactly once; public-text clicks do not toggle.
- Name, base-URL, model, secure-field, note, and Settings-field focus/paste/copy/cut/select-all; ⌘1 never fires behind an active editor.
- List quick-copy with visible feedback; global open works while Finder is frontmost; global close honors Caps Lock; repeated presses toggle once each.

## Delivered-bundle privacy proof (task 5.2) — PARTIAL, EXPLICIT LIMITATION

Built release bundle `build/KeyMan.app`, build ID `release-9a2737344b48-20261203T115531Z` (source hash `9a2737344b48`, identical to the debug verification build's source — byte-identical rendering code; verified via `cmp` of recorded identifiers and binary SHA match).

External AX probe of the **running release binary** (`Tools/release-privacy-probe.swift`, pid 28844):

- Panel window found; tree walked; **no synthetic token appears** (PROBE PASS).
- However the release app rendered only the **Unlock view**: the `KEYMAN_APP_SUPPORT` override is `#if DEBUG`-gated (`VaultStore.swift`), so the release binary correctly reads the real user vault, and the fixture vault could not be loaded without modifying production code.
- During the probe the fixture password was typed into the real-vault unlock field once; it failed (CryptoKit auth error), the real vault's mtime (16:09) predates the probe, and no mutation occurred. The release instance was stopped immediately.

**Limitation:** The release-bundle proof covers the delivered binary's accessibility surface at the unlock screen only. Full delivered-bundle credential-list proof would require a release-safe fixture override in `VaultStore` — out of scope for this change and deliberately not added to production code. Compensating evidence: the rendering code path is source-identical between the fully verified debug build and the release build (same source hash), and the release unlock surface was directly probed clean.

## User-confirmed checks

- Copy/Paste working (confirmed by user twice during the session).

## Follow-up fixes (2026-12-03, same day)

1. **Hover blinking** — root cause: four simultaneous hover-driven changes (background tint, animated teal border, animated shadow, icon color flip across nested controls). Fix: hover now changes only the card background to a fainter tint (2.5% dark / 1.8% light, down from 4%/3%), border follows only the expanded state (not hover), hover shadow removed, icon colors static, and duplicate `onHover` listeners on inner action buttons removed.
   - Verified: native AX tree stable under steady pointer hover; captures differ only from the footer's per-second clipboard countdown (transient status cleared in the harness before comparison). Core suite 46/46 pass.
2. **Generic model-test errors** — `ModelTestService` now parses the provider's structured error (`error.message`, string `error`, `message`, `detail`) and displays it verbatim in the stable feedback row, falling back to `Request failed (HTTP n)` when the provider returns no usable message.
   - Privacy preserved: stored keys, their 8–20-char prefixes/suffixes, and any `Bearer …` token are redacted as `[redacted]`; raw response bodies are never shown; messages capped at 1200 chars.
   - Verified: 4 new core tests (nested message, string error, echoed-credential redaction, status-only fallback) all pass; native fixture run shows "The fixture provider rejects this model because authentication is required." instead of "Request failed (HTTP 401)."
   - Delivered bundle rebuilt: `release-4816ae5bff06-20261203T123113Z`, copied to `~/Downloads/KeyMan.app` (SHA verified identical to project build).

## Final full-suite run (both fixes included)

- Core tests (`test.sh`, `MacOSX26.5.sdk`): **all pass** (46/46).
- Native UI suite (isolated fixture vault, fixture-only network): **146 PASS / 0 FAIL**, covering:
  - Edit menu selectors; token concealment (full/prefix/suffix) across collapsed, expanded, feedback, click, and legacy states; per-key copy by stable ID; key-selector credential scoping; exact provider error message rendering; unavailable-state guidance and disabled control; direct click toggle-once behavior; steady-hover render stability; all editor/secure/note/Settings field focus+paste+⌘1 guards; note and secure cut/copy/paste/select-all; list quick-copy with feedback; Caps-Locked global close with sheet; global open from another app; single-toggle press.
- `git diff --check`: clean.
- Harness improvement: hover-stability capture now clears transient footer status first, so the pixel comparison isolates hover rendering (this was the one earlier flake; now stable).
- Change tasks: 23/24 complete; the sole open item remains 5.2 (delivered-bundle credential-list proof blocked by the DEBUG-only fixture override; limitation documented above).

## Tooling notes for future runs

- The user's saved toggle shortcut is **^Q** (Control+Q, keyCode 12) — not the ⌘⇧K default. Probes must derive the shortcut from `toggleShortcut` defaults, not assume the default.
- Posted HID CGEvents double-deliver in-app (Carbon + local monitor); use `NSApp.sendEvent` for in-app legs and posted events only for other-app legs.
- Sheets appear as `AXSheet`, not `AXWindow`; window walkers must include both.
