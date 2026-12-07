# Proposal

## Why

A full audit of every KeyMan view (create vault, unlock, recovery phrase, main list with detail disclosure, editor sheet, settings sheet) against the ui-ux-pro-max guidelines (accessibility, interaction, forms/feedback, navigation, motion, typography/contrast) found concrete UX gaps that hurt trust and usability in a security-sensitive desktop app: native `window.confirm` dialogs for destructive and duplicate-resolution flows, `alert()`-style error handling with no recovery path, missing focus trapping and Escape handling in modal sheets, no reduced-motion support, emoji/text glyphs (★, ›) used as icons, weak contrast below 4.5:1 in several muted-text/border pairs, no password show/hide toggles, no inline validation on the unlock/create forms, and inconsistent touch-target/spacing rhythm.

## What Changes

- Replace native `confirm()` dialogs (credential delete, duplicate merge/add) with themed, accessible in-app confirmation dialogs with clear destructive styling and cancel paths.
- Convert the top error banner into accessible toast/inline feedback: `role="status"`/`role="alert"` regions, auto-dismiss, error messages with a recovery path, no focus stealing.
- Add proper modal behavior to the editor and settings sheets: focus trap, Escape to close (with unsaved-changes guard), initial focus on first field, restore focus on close, backdrop click policy.
- Add `prefers-reduced-motion` support and normalize micro-interaction timing (150–300 ms) across cards, chevrons, sheets.
- Accessibility fixes: visible focus rings on all interactive elements, 44px-minimum interactive targets, consistent aria labels, heading hierarchy (single h1 per screen, no skipped levels), 4.5:1 contrast for muted text/borders/chips in both themes, color-plus-icon (not color alone) for test success/failure and favorite state.
- Replace text/emoji glyphs (★, ›, •••, ⌘n hints) with a consistent inline SVG icon set (Lucide-style, currentColor) at tokenized sizes/strokes.
- Form UX: inline validation on blur for create/unlock/editor (name required, password length/match), password show/hide toggles, autocomplete attributes, required-field indicators, error messages below fields, auto-focus first invalid field on submit.
- Typography/spacing scale: raise base font size to 14px, define a spacing scale (4/8/12/16/24/32) and apply consistently; tabular figures for TOTP codes and countdown.
- Empty states: actionable empty state for empty vault ("Add your first credential") vs filtered-empty ("No credentials match — clear filters" action).
- Toolbar/layout polish: stable toolbar layout with labeled controls, min-width handling for the search input, scroll indicators already present, keep testids intact.

Non-goals: no change to vault/crypto/backend behavior, no new features (e.g., no new credential fields), no navigation restructure beyond modal hygiene.

## Capabilities

### New Capabilities
- `ui-ux-quality`: App-wide UI/UX quality standards for the KeyMan web frontend — accessible dialogs and feedback, modal focus management, motion/animation rules, icon and contrast standards, form validation UX, and empty-state behavior across all views.

### Modified Capabilities

None — existing capabilities' requirements are unchanged; this change adds a cross-cutting quality capability. View-specific behaviors already specified (credential-ui, credential-detail-experience, opening-screen-interaction) are preserved, including all data-testids.

## Impact

- `src/app.css` (design tokens, spacing scale, focus states, reduced-motion, contrast adjustments)
- `src/App.svelte` (error banner → toast/inline feedback)
- `src/lib/MainView.svelte` (delete confirmation dialog, feedback, icons, empty states, contrast)
- `src/lib/EditorView.svelte` (modal focus trap, Escape guard, inline validation, duplicate-resolution dialog)
- `src/lib/SettingsView.svelte` (modal focus trap, Escape, form affordances)
- `src/lib/CreateVaultView.svelte`, `src/lib/UnlockView.svelte`, `src/lib/RecoveryPhraseView.svelte` (validation UX, password toggles, copy affordance for recovery phrase)
- New shared modules: a small icon set, a confirmation-dialog component, and a toast/feedback component
- Tests in `tests-ui`/`test.sh` must keep passing; existing data-testids are preserved
