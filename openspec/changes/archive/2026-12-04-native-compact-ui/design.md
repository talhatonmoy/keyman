# Design

## Context

The UI was built on a touch-first sizing system (14px body, 44px `--km-target-min`, 8-12px radii) inside a 1000×680 Tauri window. The workspace was recently redesigned and is structurally sound; Settings is a floating modal sheet over a backdrop; the editor and vault forms are full-width stacked web forms. The user confirmed: compact native density (1Password/Things feel), smaller window, keep graphite/teal identity, full-window Settings, all screens in scope, no additional screens flagged.

## Goals / Non-Goals

**Goals:**
- Native macOS utility density: 13px base text, 32px controls, 28px rows.
- Settings as a full-window preferences view (System Settings pattern).
- Compact two-column editor and compact lifecycle forms.
- Keep graphite/teal identity, both themes, existing primitives, no new dependencies.

**Non-Goals:**
- No new UI framework, component library, or icon set.
- No behavior, IPC, or vault changes.
- No redesign of confirmation dialogs or toasts beyond token inheritance.

## Decisions

### 1. Compact token tier alongside existing scale

Redefine the semantic tier in `app.css`: `--km-text-sm: 13px`, `--km-text-xs: 11px`, add `--km-control-h: 32px`, `--km-row-h: 28px`, radii reduced (sm 5px, md 6px, lg 10px). Replace `--km-target-min: 44px` usages with `--km-control-h` for pointer contexts (keyboard focus requirements are unaffected — focus rings remain 2px visible). Spacing rhythm stays 4/8-based but component paddings shrink one step.

**Alternative considered:** separate compact/comfortable themes. Rejected — a single native density is the product intent.

### 2. Window: 800×560 default, 640×440 min

`tauri.conf.json` width/height/minWidth/minHeight change only.

### 3. Settings: full-window replacement

`SettingsView` stops rendering as `.sheet-backdrop` modal; it becomes a top-level view state in `App.svelte` (replacing the workspace when open, like the editor). Layout: left sidebar (section list, 180-220px) + right detail pane; below ~700px width the sidebar collapses to a compact list/detail back-navigation (existing `SectionShell` Back retained). Removes backdrop, scrim, and outside-click dismissal semantics; Escape now navigates back/close via the existing escape stack rather than dismissing a modal.

**Alternative considered:** keep modal but shrink. Rejected — user chose full-window native preferences.

### 4. Editor: two-column compact groups

Grid pairs short fields (Name | URL, Username | Password) at ≥700px width; single column below. Key rows tighten (32px inputs, 24px icon buttons). Section headings drop to 11px, subdued.

### 5. Vault lifecycle: compact centered forms

Create/Unlock keep centered-card structure with reduced paddings, 13px text, 32px inputs, tighter help/error text (11px).

### 6. Dashboard: density-only

Row heights via `--km-row-h`, list paddings and sidebar item heights shrink one step. No structural or behavioral change.

## Risks / Trade-offs

- **Component tests assert sizes/structure** → update expectations alongside markup changes; run `pnpm test:ui` per task.
- **Full-window Settings changes keyboard flow** → focus trap re-targets the pane; escape-stack behavior verified per section.
- **Density may feel cramped at 640px min** → two-column layouts collapse to single column below 700px.

## Migration Plan

1. Tokens + window size first (visual shift, minimal breakage).
2. Settings full-window restructure.
3. Editor, then vault forms, then dashboard density pass.
4. Tests updated after each step; `pnpm check && pnpm test:ui` gates.
