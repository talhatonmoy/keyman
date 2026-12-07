# Tasks

## 1. Design-token and icon foundation

- [x] 1.1 Extend `src/app.css` with spacing scale (`--km-space-*`), radius, focus-ring, icon-size, and motion-duration tokens; bump body font to 14px/1.5 line-height; verify both themes render without layout regression on main and panel views.
- [x] 1.2 Add `src/lib/ui/Icon.svelte` (inline SVG, currentColor, stroke-consistent) with star, chevron, copy, eye/eye-off, close, plus, trash, check, x glyphs; verify each renders at 16/20px in light and dark.
- [x] 1.3 Fix contrast pairs in both themes: muted text ≥4.5:1 on bg and elevated surfaces, borders visible in both modes, chip/disabled states distinguishable; verify with a contrast check across the token pairs.
- [x] 1.4 Add `prefers-reduced-motion` support and normalize transitions to 150–300 ms transform/opacity in `app.css`; verify cards/chevrons animate normally and appear instantly under reduced motion.

## 2. Shared dialog and toast primitives

- [x] 2.1 Create `src/lib/ui/ConfirmDialog.svelte` (`role="alertdialog"`, labelled, focus-trapped, Escape=cancel, danger styling) and `confirmDialog()` helper; add UI tests for open/confirm/cancel/Escape.
- [x] 2.2 Create `src/lib/ui/toasts.ts` store + `Toasts.svelte` region (aria-live, auto-dismiss 3 s, dedupe, dismissible); add UI tests for announce/auto-dismiss/dedupe.
- [x] 2.3 Wire `Toasts` into `App.svelte`, replacing the fixed error banner; unlock failure becomes an inline field error in `UnlockView` with a recovery hint; verify `pnpm test:ui` and `test.sh` pass.
- [x] 2.4 Replace `confirm()` in `MainView.handleDelete` with `confirmDialog` (danger styling, cancel keeps item); add UI test covering confirm and cancel paths preserving `delete-*` testids.

## 3. Modal sheet hygiene (editor + settings)

- [x] 3.1 Add `use:focustrap` action (initial focus, Tab wrap, focus restore, nested-trap stack) with unit/UI tests for open, Tab cycling, and close-restore.
- [x] 3.2 Apply `focustrap` + Escape + dirty-guard confirmation to `EditorView` (dialog announcement, initial focus on name field, unsaved-changes confirm on Escape/backdrop); replace nested duplicate `confirm()`s with a single Merge/Add-as-new/Cancel `ConfirmDialog`; add tests for each resolution.
- [x] 3.3 Apply `focustrap` + Escape to `SettingsView` (focus restores to Settings button); ensure shortcut recorder still captures keys without global conflicts; verify settings flows in UI tests.

## 4. Form validation UX

- [x] 4.1 `CreateVaultView`: validate on blur + submit (≥8 chars, match confirmation), errors below fields, first invalid field focused on submit, show/hide toggles on both password inputs; update/add UI tests keeping `create-*` testids.
- [x] 4.2 `UnlockView`: inline error below password field on failed unlock, show/hide toggle, busy/disabled feedback on submit; add recovery hint text; keep `unlock-*` testids and tests passing.
- [x] 4.3 `RecoveryPhraseView`: add a Copy-words affordance (masked feedback toast) alongside the manual transcription flow; keep `recovery-*` testids; add a copy test.
- [x] 4.4 `EditorView` validation: name required with inline error + focus, password fields show/hide, required indicators, errors under fields; `pnpm test:ui` green.

## 5. Main list and detail polish

- [x] 5.1 Replace text glyphs with `Icon` in `MainView` (favorite star, chevron) with accessible labels; success/failure markers (✓/✗) become icon+text pairs; keep all `data-testid`s; tests pass.
- [x] 5.2 Actionable empty states: empty vault shows an Add-first-credential action; filtered-empty shows a clear-filters action; add tests for both via `credential-list`.
- [x] 5.3 Convert `feedback` pill in `MainView` to the shared toast (copy/test/save feedback); ensure numeric quick-copy ⌘1–9 still works and shows toast; tests for quick-copy pass.
- [x] 5.4 TOTP display: tabular numerals for code and countdown so digits don't shift layout; verify countdown tick causes no layout shift.

## 6. Final integration check

- [x] 6.1 Run `pnpm check`, `pnpm test:ui`, and `test.sh`; manually verify light/dark contrast, keyboard-only walkthrough (create → unlock → list → editor → settings), and reduced-motion behavior; fix any fallout.
