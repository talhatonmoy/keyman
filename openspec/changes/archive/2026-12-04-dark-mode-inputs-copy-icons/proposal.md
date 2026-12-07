# Proposal

## Why

User-reported issues from the rhythm rollout: native form controls (selects, checkboxes) render with light macOS chrome inside the dark theme, the Recovery section's copy-phrase action does not put the phrase on the clipboard at runtime (unit tests mock the command, masking a real-thread clipboard failure), and the app presents a generic lock glyph instead of its own shipped brand artwork.

## What Changes

- **Dark-mode native controls**: declare `color-scheme: dark` (and `light` for the light theme) on `:root`/theme classes in `app.css` so every native control — select popups, checkboxes, scrollbars — renders with the matching OS chrome. Sweep all screens (workspace, editor sheet, settings, auth) for controls that hard-code light-appropriate surfaces.
- **Copy-phrase runtime fix**: diagnose the real `copy_plain_text` path (the `arboard` clipboard is likely created off the main thread — a known macOS failure). Ensure the copy executes on the main thread; verify by an actual runtime copy, not just mocked tests.
- **Real brand mark**: use the shipped `src-tauri/icons/icon.png` artwork as the brand mark in the sidebar lockup and the auth screens (unlock/create/recovery entry), replacing the generic `lock` glyph in those positions. (Icon *system* — Lucide-style SVGs for UI actions — is unchanged; only the brand mark uses real artwork.) App/window icons in `tauri.conf.json` already point at these files.

## Capabilities

### New Capabilities

- `platform-appearance-fidelity`: owns theme-faithful native control rendering (`color-scheme` pairing with the light/dark classes) and brand-mark presentation (real artwork in app chrome).

### Modified Capabilities

- `settings-navigation`: the Recovery section's copy action is specified there in spirit but the copy mechanism is not its requirement — no requirement text changes; instead this change adds the runtime-reliable copy guarantee under the new capability, since it is a platform-behavior fix (clipboard), not a navigation one. Leave this list empty if validation prefers zero deltas here.

## Impact

- `src/app.css` — `color-scheme` declarations; a control-surface audit pass.
- `src-tauri/src/os.rs` / `main.rs` — clipboard main-thread handling for `copy_plain_text`.
- `src/features/settings/RecoverySection.svelte` — no markup change expected; behavior verified.
- `src/features/credentials/MainView.svelte` (sidebar brand), `src/features/vault/UnlockView.svelte`, `CreateVaultView.svelte`, `RecoveryPhraseView.svelte` — brand mark swap to a small `BrandMark` component loading the real icon asset.
- `vite.config.ts` or asset imports — ensure the PNG is bundled/reachable from the frontend.
