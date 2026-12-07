# Design

## Context

- Theming is class-driven: `:root.dark`/`:root.light` with semantic tokens. No `color-scheme` declaration exists anywhere, so WebKit renders native select popups/checkboxes with light chrome regardless of theme — matching the user report of "light-colored inputs in dark mode".
- `copy_plain_text` → `OsState::copy_plain` uses `arboard::Clipboard`. `arboard` on macOS must run on the main thread; the command runs on Tauri's async command thread by default. Mocked unit tests never exercise the real clipboard, so the failure is invisible to `test:ui`.
- Brand marks currently render `<Icon name="lock">` inside `.brand-symbol` (sidebar) and auth cards. Real artwork lives at `src-tauri/icons/icon.png` (1024px source `source.png` also present).

## Goals / Non-Goals

**Goals**
1. `color-scheme` parity on both themes; no light-chrome controls anywhere.
2. Copy phrase actually works at runtime on macOS; failure stays honest.
3. Real app icon as the brand mark in sidebar + auth screens.

**Non-Goals**
- Replacing the Lucide SVG action-icon system.
- Changing `tauri.conf.json` window icons (already correct).
- Redesigning the brand lockup layout.

## Decisions

### D1: `color-scheme` at the theme roots
- Add `color-scheme: dark;` to `:root` (dark default) and `color-scheme: light;` to `:root.light`. Because theme switching is class-toggled on `<html>`, both declarations coexist and the active class wins. Also sweep inputs/selects for hardcoded light surfaces (audit found none outside token-based backgrounds, but verify visually — `select option` inherits OS popup styling, which `color-scheme` fixes).

### D2: Main-thread clipboard write
- Preferred: make `copy_plain_text` (and the secret-copy command that arms the clear timer, sharing `board()`) a `#[tauri::command]` invoked with `main_thread: true` via `invoke_handler`'s `MainThread` wrapper — Tauri 2 supports `tauri::command` with `#[tauri::command(async)]` removed and registration through `generate_handler!` on the main thread; if the registration route is awkward, fallback is dispatching the clipboard write through `app_handle.run_on_main_thread(...)`.
- Keep `arboard` clipboard caching (`self.clipboard`) — the failure is thread-affinity, not lifetime.
- Verification: manual runtime check (copy → paste into TextEdit) plus keeping the mocked unit tests for feedback behavior.

### D3: BrandMark component
- New `src/lib/ui/BrandMark.svelte`: renders `<img src={appIcon} alt="KeyMan" />` (imported asset so Vite bundles it; copy `src-tauri/icons/icon.png` to `src/assets/app-icon.png` or reference via a Vite alias — decide at apply by whichever keeps a single source file honest; copying is acceptable since `source.png` is the canonical master).
- Replace `<Icon name="lock">` with `<BrandMark size={30}/>`-style usage in: `MainView.svelte` sidebar lockup, `UnlockView.svelte`, `CreateVaultView.svelte`, `RecoveryPhraseView.svelte`. Keep `.brand-symbol` geometry (radius, tint) so layout is unchanged; the tint border may be dropped if the artwork already carries its own shape — visual check at apply.
- `alt` text is decorative-neutral (the lockup already has visible "KeyMan" text) → `alt=""` with `aria-hidden`.

## Risks / Trade-offs

- `color-scheme` changes autofill/scrollbar styling subtly — desirable, but note in manual pass.
- Main-thread command changes touch a security-sensitive file (`os.rs` tests exist at `os.rs:187`) — keep the change minimal (thread dispatch only, no logic edits).
- Copying icon.png into `src/assets/` duplicates an asset — acceptable (single 1024px PNG ≈ small); canonical master remains `source.png`.

## Migration Plan

1. `app.css`: color-scheme declarations; visual audit sweep.
2. `os.rs`/`main.rs`: main-thread clipboard dispatch; `cargo test` for the crate if wired via workspace.
3. BrandMark component + four usages; build.
4. Tests: extend/adjust where feasible (color-scheme presence in CSS test; BrandMark render test). Manual: dark-mode selects/checkboxes on every screen; real clipboard copy; brand mark in sidebar + auth.

## Open Questions

- None blocking; D2's exact Tauri 2 registration form is resolved at apply by trying `run_on_main_thread` dispatch first (least invasive).
