# Tasks

## 1. Dark-mode native controls

- [x] 1.1 Add `color-scheme: dark;` to the dark `:root` and `color-scheme: light;` to `:root.light` in `src/app.css`.
- [x] 1.2 Audit every screen (workspace, editor sheet, settings, auth) for controls rendering light chrome in dark mode; fix any non-token surfaces found.
- [x] 1.3 Add CSS assertion (color-scheme pair present) to the design-tokens test.

## 2. Copy-phrase runtime fix

- [x] 2.1 Diagnose `copy_plain_text` thread affinity; dispatch the clipboard write on the main thread (`run_on_main_thread` or main-thread command registration) in `src-tauri`.
- [x] 2.2 Confirm `cargo test` (os clipboard tests) still pass; keep the change thread-only, no clipboard logic edits.
- [x] 2.3 Runtime verification: in the running app, Settings → Recovery → Copy phrase, paste into TextEdit — full 12-word phrase present; failure path still surfaces error feedback.

## 3. Real brand mark

- [x] 3.1 Create `src/lib/ui/BrandMark.svelte` rendering the shipped `src-tauri/icons/icon.png` (bundled via asset import), decorative `alt=""`.
- [x] 3.2 Replace the lock-glyph brand in `MainView.svelte` sidebar lockup, `UnlockView.svelte`, `CreateVaultView.svelte`, `RecoveryPhraseView.svelte`.
- [x] 3.3 Verify both themes and both sidebar states (collapsed rail + expanded) keep correct geometry with the real artwork.

## 4. Verification

- [x] 4.1 Run `pnpm run test:ui` and `pnpm run check`.
- [x] 4.2 Manual pass: dark-mode selects/checkboxes/scrollbars on all screens; clipboard copy works; brand mark everywhere; light theme unaffected.
