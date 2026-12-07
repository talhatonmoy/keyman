# Design

## Context

Observed layout (from `src/app.css` and the Svelte views):

- `.workspace-shell` is a `100dvh` grid: sidebar + `.workspace-main` (flex column).
- `.workspace-main` stacks `.workspace-header` (title row + controls row, `padding: 14px 24px 12px`) then `.credential-master-detail` (`flex: 1`).
- The detail pane (`CredentialDetail.svelte`) stacks `.detail-header` (`padding: 24px 26px 20px`) containing a heading row (eyebrow + `h2` at 24px + account) **and** a separate `.detail-primary-actions` row (`margin-top: 20px`, two full-size buttons), then `.detail-scroll` (`flex: 1; overflow-y: auto`).
- On a ~800px-tall desktop window: workspace header ≈110–130px, detail header ≈140–160px, list heading + paddings — together the fixed bands approach ~50% of the pane, leaving the scroll region roughly 40%.

## Goals / Non-goals

**Goals**
- Scrollable content ≥80% of the workspace pane height at default desktop sizes.
- All fixed headers (workspace header + detail header) ≤20% combined, with an absolute pixel cap (≈140px) so short windows never clip controls.
- One-row detail header: identity and actions merged; no stacked action row.
- Keep every existing control, test id, keyboard path, and accessibility label.

**Non-goals**
- Redesigning the sidebar, list rows, editor, or settings.
- Changing data, API, or state behavior.
- New visual style — this is density and proportion, not theming.

## Decisions

### D1: Single-row detail header (merge identity + actions)
Replace the two stacked blocks with one row: back/favorite context, eyebrow+title inline (eyebrow becomes a small chip or inline prefix, title drops from 24px → ~16–17px), account as a truncated secondary segment, and actions right-aligned. On narrow widths Edit/Delete condense to icon buttons with `aria-label` + `title` tooltips (per the `Operable compact actions` delta); on wide widths they may keep labels if they fit without wrapping.
*Alternative considered: keep two rows but shrink paddings — rejected because two button rows alone cannot meet the 20% budget.*

### D2: Proportional budget via flex, not viewport math
Keep the existing flex/grid skeleton; achieve the ratio by density:
- `.workspace-header`: padding 14px → 10px top / 8px bottom; title row height reduced (h1 22px → 17–18px; sub merges with or hides next to h1); gap 10px → 6px. Filter chips stay one row (they already scroll-wrap).
- `.detail-header`: single row, padding ≈ 10px 20px; remove `.detail-primary-actions` as a block.
- Cap total fixed chrome with `max-height` guidance in tests rather than hard CSS caps, since flex content dictates real heights.

### D3: Keep scroll as the flexible remainder
`.detail-scroll` stays `flex: 1; min-height: 0; overflow-y: auto`. No change needed beyond the header shrinking — the ratio emerges naturally.

### D4: Test-id and a11y stability
Preserve `data-testid`s (`edit-*`, `delete-*`, `favorite-*`, `detail-back`), focus order (back → favorite → edit → delete), `aria-pressed` on favorite, and the confirm flow for delete. Icon-only Edit/Delete get `aria-label` and `title`.

### D5: UX reasoning (from ui-ux-pro-max)
- Priority 5 (Layout): content-priority — core content first, chrome condensed; no horizontal scroll when condensing.
- Priority 2 (Touch/interaction): keep ≥44px hit targets even for icon-condensed actions via padding/hit area, ≥8px spacing.
- Priority 7 (Animation): any hover/press state changes use existing motion tokens; no layout-shifting transforms.
- Priority 1 (Accessibility): color is never the only indicator; icon-only controls carry labels; focus rings unchanged.

## Risks / Trade-offs

- **Denser header = less breathing room**: mitigated by consistent 4/8px rhythm and truncation with tooltips for long titles/accounts.
- **Icon-only actions reduce discoverability**: mitigated with tooltips + keeping labels on wide widths; keyboard shortcuts unchanged.
- **UI tests asserting markup structure** (e.g., `.detail-primary-actions`) may need updates — tasks include a tests pass.

## Migration plan

1. CSS density pass on `.workspace-header` (independent, low risk).
2. Detail header markup restructure + CSS (single commit, tests updated together).
3. Manual proportion check at default window size and short/narrow sizes.

## Open questions

- None material; Edit/Delete icon-vs-label at wide widths is left to implementation judgment within the spec's constraint (may keep labels if no wrap).
