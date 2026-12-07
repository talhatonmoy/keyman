# Proposal

## Why

KeyMan's current presentation reads as a web dashboard wearing a theme, not as a native macOS credential utility. The most glaring symptom is the vault lifecycle screen (`VaultShell`), which renders a two-column marketing layout: a brand art panel with a logo lockup, a gradient, a large hero line ("Less searching. Simpler access."), and a decorative reassurance row — all of which exist to sell the product rather than to help the user get in. The user wants a total revamp toward a **light, native** direction where the interface disappears and the credential data is the product, with decoration and copy that doesn't help the task removed from every screen.

## What Changes

- **Light-native default theme.** The app's primary presentation becomes a light, Apple-native surface (white / near-white backgrounds, subtle borders, system font stack rendered via SF Pro on macOS), keeping the existing graphite/teal as a secondary dark option. Light becomes the default `themeMode` for first launch and the System-mode baseline.
- **Remove the marketing art from the vault lifecycle screen.** `VaultShell` drops its brand art panel, gradient, hero headline, eyebrow labels, and reassurance row. Create, Unlock, and Recovery phrase input become focused single-column task forms: a short title, the fields needed, and the action — nothing else.
- **Strip non-functional copy and decoration app-wide.** Audit and remove decorative headlines, eyebrow text, marketing-style reinsurance rows, and ornamental gradients/shadows that do not communicate state or aid the task, across the workspace, detail, editor, and Settings screens.
- **Tighten the shared visual system to the light-native direction.** Reduce surface variety and shadow/elevation noise, rely on hairline borders and whitespace for separation, keep the existing 44px-min touch-target and focus-ring rules, and keep the teal as a quieter accent reserved for selection, focus, and primary actions.
- No behavior, IPC, data-model, or vault-engine changes: this is a presentation-layer revamp only. Secret-privacy and clipboard semantics are preserved.

## Capabilities

### New Capabilities

- `lifecycle-screen-presentation`: Vault lifecycle screens (create, unlock, recovery-phrase input) present as focused, single-column task forms with no marketing art, hero copy, or decorative panels — the screen contains only what the user needs to perform the lifecycle task.

### Modified Capabilities

- `beautiful-theming-and-ux`: The theming requirement changes from the current graphite/teal-forward look to a light-native default with a quiet dark option. The "visual spacing follows a consistent 8px grid" and semantic-token requirements are re-expressed for the new light-first palette; the decorative gradient/hero surface is removed. The existing theme-mode (Light/Dark/System) contract is preserved.
- `ui-ux-quality`: Typography, spacing, and the shared visual system are re-expressed for the light-native direction — system font stack, quieter borders instead of heavy shadows, and the teal accent narrowed to selection/focus/primary. Focus visibility and 4.5:1 contrast requirements are preserved and re-verified for the light theme.

## Impact

- `src/app.css` (semantic tokens, palette, surfaces, shadows, focus), `src/features/vault/VaultShell.svelte` (marketing layout removal), and the vault lifecycle, workspace, detail, editor, and Settings views where decorative copy/effects are stripped.
- Shared UI primitives (`Button`, `Icon`, fields, toasts, confirm) keep their structure; only tokens and non-essential copies change.
- Component tests asserting the old hero/marketing markup or old palette tokens are updated. No changes to typed IPC, Rust commands, or vault storage.
