# Design

## Context

- Settings uses a list/detail layout: `.settings-window` grid (208px sidebar + pane), six section components all wrapped in `SectionShell.svelte`, `.settings-control-group` blocks inside `.settings-pane-body`.
- Current rhythm: `.settings-control-group` gap is 6px (not on the 4/8 scale), `.settings-pane-body` uses `--km-space-4`/`--km-space-5`, `.hint` is 11px, groups have no card surface, action variants vary (Categories save = primary, Security password change = secondary, Backups folder save = secondary).
- Workspace/editor rhythm to match: `--km-space-3` gaps inside groups, `--km-space-4` between sections, raised-card geometry (border `--km-border-subtle`, radius `--km-radius-md`, padding `--km-space-3`/`--km-space-4`), 12px minimum text.
- The polished editor sheet (`.sheet-body` groups) and detail pane (`.detail-group`) are the rhythm reference.

## Goals / Non-Goals

**Goals**
1. One spacing rhythm across all six settings sections, matching the editor sheet.
2. Helper text at the 12px readability floor everywhere.
3. Card-based control groups with a distinct-but-consistent sensitive variant.
4. One consistent action-button hierarchy per operation type.

**Non-Goals**
- No changes to settings logic, persistence, pending/feedback machinery, navigation, or test ids.
- No redesign of the settings sidebar/index or the Quit flow's behavior.
- No new components — extend existing classes only.

## Decisions

### D1: Fix `.hint` globally at 12px/1.5
- `.hint` is shared (editor, dialogs, settings). One rule change lifts every surface to the readability floor: `font-size: 12px; line-height: 1.5;`. Verified against `design-tokens.test.ts` (it asserts tokens exist, not hint size — no conflict).

### D2: Card treatment via `.settings-control-group` restyle
- Restyle in place (no markup churn): add `background: var(--km-surface-raised); border: 1px solid var(--km-border-subtle); border-radius: var(--km-radius-md); padding: var(--km-space-3); gap: var(--km-space-2);`.
- `.settings-sensitive-control` keeps its danger accent but gains the same geometry (it already has border-top; replace with full card border using the danger-mixed border so sensitive groups read consistently).
- `.settings-pane-body` gap stays `--km-space-4` (now visible between cards).
- Inner card headings (`h4`) normalize to 12.5px/600 matching group labels.

### D3: Action hierarchy mapping (per section)
- Appearance: no save buttons (immediate-apply selects) — unchanged.
- Shortcut: Record stays secondary→ becomes primary (it is the section's main action); Retry/Restore/Cancel stay ghost.
- Security: Change master password becomes **primary** (it is a save operation, not destructive — the current password stays active on failure).
- Categories: Save categories stays **primary**.
- Backups: Save backup folder and Export now become **primary** (save operations); Import and replace vault stays **danger**.
- Recovery: Generate recovery phrase stays **danger** (replaces existing phrase); Copy phrase stays secondary; "I wrote it down" stays primary (flow completion).
- Quit KeyMan stays **danger** in the footer.

### D4: Quit footer card alignment
- `.settings-quit` adopts the same card geometry (radius/padding tokens) with its existing danger tint; spacing to the footer normalizes via `.settings-footer` padding tokens. Text sizes use existing tokens (12.5px heading, 11px→12px body via the new `.hint`-equivalent sizing).

### D5: No test-id churn
- All changes are class/CSS-level plus button `variant` props. Every `data-testid` and handler stays. A new rhythm test asserts: `.hint` ≥12px in CSS, card properties on `.settings-control-group`, and variant attributes on the mapped action buttons.

### D6: Native pickers via tauri-plugin-dialog (revised in)
- `tauri-plugin-dialog` is already a Rust dependency, initialized in `main.rs`, and registered in `Cargo.toml` — but the JS side (`@tauri-apps/plugin-dialog`), the capability permission (`dialog:default` in `src-tauri/capabilities/default.json`), and any API wrapper are missing. Apply must add all three.
- `src/lib/api.ts` gains `pickBackupFolder(): Promise<string | null>` (dialog `open({ directory: true })`), `pickExportDestination(): Promise<string | null>` (`save()`), and `pickImportFile(): Promise<string | null>` (`open({ filters: [{ name: "KeyMan Backup", extensions: ["keymanbackup"] }] })`), each resolving to `null` on cancel.
- BackupsSection grows a browse button next to each path field (`data-testid="settings-browse-folder"`, `settings-browse-export`, `settings-browse-import`); a picked result writes into the existing bound field; cancel/failure leaves the field untouched. The typed input remains visible and authoritative for the existing handlers.
- Import end-to-end check stays in scope: after pickers work, verify a real export → import round-trip through the real backend (task 3.3 manual pass already covers both themes; extend it to include the round-trip).

## Risks / Trade-offs

- Card surfaces add visual weight to a 208px-wide pane — mitigated by `--km-space-3` padding and the existing narrow-pane breakpoint keeping cards full-width.
- Changing "Change master password" to primary could read as encouraging password changes — acceptable: it is the section's main action and the danger semantics stay reserved for truly destructive operations.
- `.hint` global size change affects the editor too — intended; both surfaces share the readability floor.

## Migration Plan

1. CSS: `.hint`, `.settings-control-group`, `.settings-sensitive-control`, `.settings-quit` restyle.
2. Markup: button `variant` updates in ShortcutSection, SecuritySection, BackupsSection.
3. Pickers: add `@tauri-apps/plugin-dialog` JS dep, `dialog:default` capability permission, api wrappers, and browse buttons.
4. Add rhythm test; run `pnpm run test:ui` + `pnpm run check`; manual pass over all six sections in both themes plus an export→import round-trip.

## Open Questions

- None.
