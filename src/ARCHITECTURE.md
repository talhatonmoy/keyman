# Frontend boundaries and theme contract

`App.svelte` owns vault lifecycle and top-level modal hosts. Feature code lives in `src/features/vault`, `src/features/credentials`, and `src/features/settings`. Features expose typed component props/callbacks at their parent boundary; sibling features must not import each other's internal modules.

Reusable controls and accessibility utilities belong in `src/lib/ui`. Secret-free public projections and typed Tauri IPC wrappers belong in `src/lib/api`. Feature-specific view state stays with its feature, and secret values must not enter public state or presentation.

## Semantic theme tokens

Components use `--km-surface-*`, `--km-text-*`, `--km-action-*`, and `--km-border-*` rather than palette values. Both light and dark schemes define primary/secondary foreground pairs with at least 4.5:1 contrast. Use the 4/8/12/16/24/32 spacing scale, minimum 44 px targets, consistent SVG icons, and a 2 px accent focus ring. Micro-interactions use the shared 150–280 ms durations and collapse under `prefers-reduced-motion`.

Fonts are local system families; the app must not request Google Fonts or other remote font assets. Numeric codes and counters use tabular figures. Tests in `tests-ui/design-tokens.test.ts` protect these tokens and contrast pairs.
