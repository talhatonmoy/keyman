## Context

KeyMan’s visual layer is already tokenized and themed, but several interaction patterns are unclear or brittle:
- The sort control is visually split: only the icon button is tappable, and the active sort order is invisible.
- Long credential lists hide their scrollbar by default, making the list feel truncated.
- Settings is fixed at 420×460 with no descriptions and no explicit back path; detail content can clip.
- The editor is fixed at 480×640 with no scroll, so long forms overflow.
- Row actions are icon-only with no labels, hurting discoverability.

These are UX/implementation fixes, not model or vault-format changes.

## Goals / Non-Goals

**Goals:**
- Make sort state visible and the whole control feel like one tappable unit.
- Ensure scrollable content never feels cut off by always showing vertical scrollbars where needed.
- Remove fixed-size clipping in Settings and editor by using scrollable containers.
- Clarify row actions without redesigning the whole row.
- Add lightweight contextual hints (shortcuts, empty-state guidance).

**Non-Goals:**
- No new model fields, vault migrations, or encrypted-data changes.
- No redesign of the color system or spacing tokens.
- No changes to keyboard shortcut bindings.

## Decisions

1. **Sort control** — Replace the split label+icon with a single bordered button that shows the current sort label and drops into a menu. The whole pill is tappable. Rationale: users currently don’t know which sort is active, and the label is visually misleading.
2. **Scrollbar visibility** — Use `.scrollIndicators(.automatic)` on the credential list so scrollbars appear when content overflows. Rationale: `.hidden` makes long lists feel broken; `.automatic` is the standard macOS pattern.
3. **Settings sizing** — Replace the hardcoded `.frame(width: 420, height: 460)` with a flexible frame that sizes to content, with a minimum width and a max-height that triggers scrolling inside the detail view. Rationale: fixed height clips categories/security content on smaller screens.
4. **Settings back navigation** — Add a toolbar back button in detail views that pops the NavigationStack path, alongside the existing Done button. Rationale: Done dismisses the whole sheet; users need an in-flow back action.
5. **Settings descriptions** — Add one subtitle under each Settings row title describing what’s inside. Rationale: users currently must click each row to discover contents.
6. **Editor scroll** — Wrap the editor body in a ScrollView and remove the fixed 480×640 frame in favor of a flexible size with min/max constraints. Rationale: API key forms with TOTP + notes + history can exceed 640px.
7. **Row action clarity** — Add `.help()` tooltips to icon buttons and ensure the ellipsis menu is discoverable. Rationale: icon-only actions are ambiguous without hover/accessibility hints.
8. **Empty-state shortcut hint** — Add a small line showing `⌘N` in the empty state subtitle. Rationale: first-time users have no obvious path to add a credential.

## Risks / Trade-offs

- **Settings window resizing** — Removing the fixed height may make the sheet taller than some screens. Mitigation: use `maxHeight: 600` with internal scrolling so content never exceeds available space.
- **Editor ScrollView + TextEditor** — Nested scroll views can steal scroll events on macOS. Mitigation: keep editor height bounded and let the outer ScrollView own vertical scrolling; keep TextEditor at a fixed intrinsic height.
- **Accessibility/tooltips** — Tooltips are hover-only and don’t help VoiceOver users. Mitigation: add `.accessibilityLabel()` to all icon buttons as well.

## Migration Plan

1. Update `Views.swift`: MainVaultView header, CredentialRow, EmptyStateView, SettingsNavView/SettingsDetailView, CredentialEditorView.
2. Run `swift build` and `swift build --product KeyManTests`.
3. Run `./build.sh` and verify `build/KeyMan.app`.
4. Mark tasks complete and validate OpenSpec change.

## Open Questions

None.
