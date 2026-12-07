# Design

## Context

The web frontend is a small Svelte 5 + Tauri app: `App.svelte` orchestrates 6 views (`CreateVaultView`, `UnlockView`, `RecoveryPhraseView`, `MainView` + inline `EditorView`, `SettingsView`), all styling lives in a single `app.css` built on `--km-*` semantic tokens (dark default, light override). Existing behavior (list/filter/sort, per-key copy, model testing, TOTP, settings) is specced elsewhere (`credential-ui`, `credential-detail-experience`, etc.) and must be preserved — including every `data-testid`, because `tests-ui` depends on them. See proposal.md for the audit findings.

## Goals / Non-Goals

**Goals:**
- Raise all views to the ui-ux-quality spec with minimal surface area: new shared primitives (icons, ConfirmDialog, Toasts) plus targeted view edits and CSS changes.
- Keep all existing behaviors and test selectors intact.

**Non-Goals:**
- No backend, vault, or API changes; no new features or navigation restructure; no component-library dependency (stay dependency-free); no visual redesign of the graphite/teal identity.

## Decisions

1. **Shared primitives as small local modules, not a UI library.** Add `src/lib/ui/icons.ts` (inline SVG path data, 16/20px sizes, 2px stroke), `src/lib/ui/ConfirmDialog.svelte`, `src/lib/ui/Toast.svelte`. Rationale: 3 tiny modules vs. pulling a framework; the app already avoids UI dependencies. Alternative: import lucide-svelte — rejected (bundle weight, offline Tauri build, version churn).
2. **Tokens extended, not replaced.** Keep the `--km-*` system; add `--km-space-{1..8}` (4/8/12/16/24/32), `--km-radius-*`, `--km-focus-ring`, `--km-icon-*`, and a `.reduced-motion` media block. Existing hex values that fail 4.5:1 (e.g. `--km-fg-muted` on `--km-bg` in dark mode) get lightened/darkened in place — no renames, so no churn in views.
3. **ConfirmDialog as a promise-based modal.** `confirmDialog({ title, message, confirmLabel, danger })` resolves a boolean; used by delete flow and by the editor's duplicate resolution (replacing the nested `confirm()` chain with a single dialog offering Merge / Add as new / Cancel). Focus-trapped, Escape = cancel, initial focus on the confirm button (or cancel when `danger`).
4. **Focus trap via a tiny use: directive.** `use:focustrap` on sheet roots: on mount focus first input, wrap Tab/Shift+Tab at sheet boundary, on destroy restore focus to the stored `document.activeElement`. No dependency. Escape handling and dirty-guard live in each sheet component (they own their dirty state).
5. **Toast replaces the fixed error banner and `feedback` pill.** One `Toasts` region rendered in `App.svelte` (`aria-live="polite"`, `role="status"` per toast; errors use `role="alert"`), queue-based, 3 s auto-dismiss, dismissible. Views emit via a tiny store (`toasts.ts`). The unlock error becomes inline field error text with a recovery hint instead of a toast.
6. **Validation as derived helpers.** Each form owns a small `errors` derived state validated on blur + submit; no schema library. Editor keeps server-side errors displayed inline at the top with anchor-focus to the first invalid field.
7. **Icons as `{@html}` snippets or a single `Icon.svelte`.** `Icon.svelte` with `name`, `size`, `label` props renders inline SVG with `currentColor`; replaces ★ (star), › (chevron), ••• stays as masked text but gains copy affordance, ⌘n quick-copy hint stays text (it is a keyboard hint, not an icon).
8. **Motion.** Standardize on 160–240 ms ease-out transforms (chevron rotate, card reveal via `grid-template-rows` or max-height with opacity, sheet scale/fade) inside `@media (prefers-reduced-motion: no-preference)`; reduced-motion gets instant state changes.

## Risks / Trade-offs

- [Tests may select on exact text ("Testing…", button labels)] → Keep all existing visible label texts and `data-testid`s; run `pnpm test:ui` and `test.sh` after each task.
- [Focus trap can break modal-in-modal (settings → confirm dialogs)] → Trap component supports nested registration (stack); confirm dialogs register while open.
- [Contrast token changes alter the visual identity] → Only adjust muted/border values, verify both themes side-by-side; accent and background hues untouched.
- [Custom confirm dialog loses native accessibility guarantees] → Implement `role="alertdialog"`, labelled title/description, focus trap, Escape; cover with UI tests.
- [Toast timing vs. fast successive copies] → Queue with per-toast timers, dedupe identical consecutive messages (reset timer).

## Migration Plan

Land in slices (each keeps the app green): (1) tokens/icons/CSS foundation → (2) ConfirmDialog + Toast + App.svelte wiring → (3) sheets focus/Escape/dirty-guard → (4) forms validation → (5) empty states + contrast/motion polish. Rollback: each slice is independent; reverting the commit restores previous behavior with no data migration involved.
