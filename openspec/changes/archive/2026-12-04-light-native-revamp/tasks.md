# Tasks

## 1. Retune the token system to the light-native anchor

- [x] 1.1 In `src/app.css`, retune the light theme to a light-native anchor (white / near-white surfaces, hairline ~10% borders, near-black foreground, single subtle elevation for floating surfaces only) and keep the muted teal accent at a ≥4.5:1 text-safe value; retune the dark theme to a desaturated charcoal with the same accent hue.
- [x] 1.2 Remove decorative surfaces from `src/app.css`: the auth radial/linear gradients, `auth-story::after` decorative circles, multi-layer shadows, and eyebrow teal washes. Merge the `:root.light` block with the `prefers-color-scheme: light` duplicate so a single source of truth drives the light theme.
- [x] 1.3 Update `tests-ui/design-tokens.test.ts` token expectations to the new light-native values and confirm `pnpm check` plus `pnpm test:ui` pass in both themes.

## 2. Replace the auth marketing layout with a focused task form

- [x] 2.1 In `src/features/vault/VaultShell.svelte`, remove the two-column `auth-stage` brand-art layout (the `auth-story` panel, `auth-message` hero, `auth-assurance` row, eyebrow, and oversized brand rule) and render a single centered task column (max-width ~420px) containing only the task heading, the form, and its action.
- [x] 2.2 In the lifecycle views (`CreateVaultView`, `UnlockView`, `RecoveryPhraseView`), replace marketing/eyebrow copy with plain task headings ("Create your vault", "Unlock KeyMan", "Restore with recovery phrase") and keep only functional field labels, hints, and errors.

## 3. Strip non-functional copy and effects across the workspace and detail

- [x] 3.1 In `src/features/credentials/` (`MainView`, `CredentialList`, `CredentialDetail`) and related `app.css` rules, remove decorative headlines, eyebrow text, and ornament that do not communicate state or aid the task; keep functional labels, status, and error text.
- [x] 3.2 Apply accent discipline: the teal accent appears only on selected rows, focused controls, the single primary action, and active nav state; remove it as a decorative wash from list/detail surfaces.

## 4. Strip non-functional copy from the editor and Settings

- [x] 4.1 In `src/features/credentials/EditorView.svelte` and the Settings views under `src/features/settings/`, remove eyebrow/marketing copy and redundant descriptive rows; keep section meanings as plain headings, and keep field hints and operation feedback functional.
- [x] 4.2 Confirm every Settings section (Appearance, Shortcut & Behavior, Security, Categories, Backups, Recovery) still renders a heading, its controls, and functional feedback in the light-native presentation.

## 5. Verify and lock in the revamp

- [x] 5.1 Run `pnpm check` and `pnpm test:ui`; fix regressions and confirm `src/app.css` still contains no network-font import and the focus-ring / reduced-motion assertions hold in both themes.
- [x] 5.2 Re-verify light-theme contrast pairs (primary and secondary text vs. their surfaces, and the teal accent) meet WCAG AA; record any adjusted token pairs.
- [x] 5.3 Run the Vite dev runtime and visually confirm: first-launch create, unlock, and recovery present as plain task forms with no brand panel/hero/gradient; workspace, detail, editor, and all Settings sections render coherently in both light and dark.
