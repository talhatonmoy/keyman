# Proposal

## Why

The main workspace spends a lot of vertical space on stacked header blocks (page title row, search/sort row, filter bar) before any credential content appears, and the sidebar is fixed-width with no way to reclaim horizontal space. The create/edit credential sheet is functional but visually dense and flat: inconsistent section rhythm, cramped rows, weak hierarchy between primary and secondary actions. Together these make the app feel crowded and less polished than its feature set deserves.

## What Changes

- **Collapsible sidebar**: the workspace sidebar gains a collapse toggle (icon rail ≈64px ↔ full ≈200px). It **starts collapsed by default** on every launch, the choice is remembered in persisted UI state, and collapsed mode shows icons with tooltips/aria-labels plus the brand mark, vault status dot, and lock control.
- **Compact workspace header**: merge the page title, search, sort, and filter controls into a tighter single header region (title row with primary action inline; search/sort/filter condensed into one row), cutting vertical chrome roughly in half so the credential list is visible without scrolling.
- **Editor sheet UX polish (create + edit)**: restructure the sheet with a proper sticky header (title + explicit ✕ close, satisfying the existing `credential-editor` header requirement), visually grouped field sections with clearer labels/helpers, improved row layouts for models/API keys, and a sticky footer with one primary action (Save) and clearly subordinate Cancel. No changes to fields, validation rules, save semantics, or data model.
- **Assumption recorded**: "collapse by default" is interpreted as the sidebar rendering collapsed at app start; the user can expand it and the app persists that choice across sessions.

## Capabilities

### New Capabilities

- `workspace-layout`: owns the main workspace shell layout behavior — sidebar collapse/expand state, default-collapsed presentation, persistence of the choice, and vertical density of the workspace header (title, search, sort, filter rows).

### Modified Capabilities

- `credential-editor`: presentation-level requirements change — the editor gains an explicit header close affordance consistent with the existing "Explicit close button" requirement, persistent header/footer regions (sticky while the form scrolls), and grouped-section visual structure. Field set, validation, and save behavior requirements are unchanged.

## Impact

- `src/features/credentials/MainView.svelte` — sidebar markup, collapse toggle, header/controls/filter consolidation.
- `src/features/credentials/EditorView.svelte` — sheet header/footer structure and section grouping.
- `src/app.css` — workspace shell grid (collapsible column), header density, sheet layout styles.
- UI state persistence (`ui-state-persistence` consumers) — new sidebar-collapsed key persisted like existing UI state.
- Existing UI tests (`tests-ui/`) that assert on header, sidebar, and editor markup may need selector updates; behavior-level test ids (`data-testid`) are preserved wherever possible.
