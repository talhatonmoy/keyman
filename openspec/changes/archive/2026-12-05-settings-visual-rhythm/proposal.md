# Proposal

## Why

The workspace was just polished (compact header, sticky editor chrome, collapsible sidebar), but the internal Settings pages still use a thinner rhythm: 11px helper text that sits below the 12px minimum, inconsistent gaps (6px control groups vs 8px+ elsewhere), flat control groups without the section-card treatment the workspace uses, varying button hierarchies (Save actions are secondary in some sections and primary in others), and an inconsistent Quit affordance placement. Matching the workspace's rhythm across Settings makes the whole app feel like one product.

## What Changes

- **Consistent section rhythm**: unify `.settings-control-group` spacing to the 4/8px token scale (8px inner gap, `--km-space-4` between groups, matching `.sheet-body` and workspace group rhythm).
- **Readable helper text**: raise `.hint` from 11px to 12px with 1.5 line-height everywhere it appears (editor, settings, dialogs) — a single tokenized change, WCAG-friendly minimum body size.
- **Section-card treatment**: give each `.settings-control-group` the workspace's raised-surface card look (subtle border, radius, padding) so Security/Backups/Recovery groups read like the editor's grouped sections.
- **Consistent action hierarchy**: each section's main action becomes one visually consistent primary/secondary choice per its destructive-ness (save = accent, destructive = danger, both full-width in the action row, `--km-space-3` from controls); auxiliary actions (retry/restore) stay ghost and subordinate.
- **Consistent Quit placement**: keep Quit in a footer card but align its paddings, radius, and typography tokens with the section-card treatment (it currently uses ad-hoc values).
- **Native folder/file pickers in Backups**: replace type-only path entry with native pickers backed by the already-initialized `tauri-plugin-dialog` — a directory picker for the backup folder, a save dialog for export, and an open dialog for import. The typed path fields remain as editable fallbacks showing the picked value. (Added during revision: user-reported UX gap; keep import functionality verified end-to-end.)
- **No behavior changes**: all handlers, validation, pending/feedback state, test ids, and navigation behavior stay identical (the pickers add a selection path in front of the existing save/export/import handlers).

## Capabilities

### New Capabilities

- `settings-visual-rhythm`: owns the visual rhythm contract for all internal Settings pages — spacing scale, helper-text sizing, section-card grouping, and action-button hierarchy consistency across Appearance, Shortcut, Security, Categories, Backups, and Recovery sections.

### Modified Capabilities

(None — `settings-navigation` keeps owning navigation behavior; this change adds a presentation-rhythm capability alongside it. The folder-picker requirements extend this change's own capability rather than `vault-item-workflows`, because they govern Settings UX, not the backup file format or vault engine.)

## Impact

- `src/app.css` — `.hint`, `.settings-control-group`, `.settings-sensitive-control`, `.settings-quit`, `.settings-action-row` token/spacing updates; section-card styles.
- `src/features/settings/*.svelte` — button variants aligned (CategoriesSection primary stays; SecuritySection/BackupsSection save actions become primary; import/generate stay danger); minor markup only where a card wrapper or class is needed. No logic changes.
- Tests: existing `tests-ui/settings*.test.ts` assert behavior and test ids, not styles — expected zero fallout; a new rhythm-coverage test verifies the shared classes and variants.
