# Design

## Context

`CredentialRow` currently wraps all expanded content inside the `Info` VStack of a single HStack, leaving only the width left after its icon and action buttons. Its detail typography is primarily 9–11pt with additional opacity reduction, most copy targets are icon-only, and the test-key control appears in every model row. Eye icons still communicate reveal even though they disclose public metadata.

AppKit startup now bypasses the SwiftUI app scene and does not configure `NSApp.mainMenu`. The status-item menu contains app commands but no standard Edit commands. A local monitor handles the working toggle and ⌘1–⌘9 before ordinary input passes through, previously guarded only by published sheet flags. The card is covered with `onTapGesture` and contains text marked `.textSelection(.enabled)`, creating a gesture-versus-selection conflict.

Public details currently take the secret-bearing `CredentialItem` directly. Their visible key list uses `item.apiKeys` without legacy normalization, so an unmigrated record can fall into unintended legacy code paths while other metadata remains available. The current source concealment does not explain the user’s remaining observed exposure, so a source-only privacy conclusion is insufficient. See proposal.md and the three specs for scope and acceptance requirements.

## Goals / Non-Goals

**Goals:**

- Compose cards as summary + optional full-width details, using a narrow public presentation projection instead of passing vault records through all detail components.
- Provide a reusable set of detail rows, copy actions, disclosure controls, and grouped headers with native light/dark behavior.
- Restore normal AppKit editing through menu and responder-chain routing before considering custom paste/copy handlers.
- Scope quick-copy by current responder and focus, not just by whether a sheet is presented.
- Add a reproducible installation/run check for the observed exposure to distinguish stale bundles from remaining source leaks.

**Non-Goals:**

- Changing vault encryption, API-key ordering, model-test network behavior, global shortcuts, or the custom-panel lifecycle beyond keyboard/menu focus.
- Redesigning the vault header, category/sort bars, settings navigation, or the complete product’s branding.
- Adding per-model key persistence, removing explicit Passwords reveal, or showing even partial API-key values as a convenience.
- Converting every `View` in the monolithic file in one pass; extraction is limited to credential detail and new shared controls.
- Introducing third-party UI frameworks, fonts, or web-based rendering.

## Decisions

### 1. Split the card into a compact summary and a full-width public region

Make `CredentialRow` a vertical VStack with two sibling branches:

1. A summary HStack containing favorite, icon, title, secondary summary, and only essential summary actions.
2. An optional full-width `CredentialPublicDetailsView` separated by a subtle divider and padded independently.

Replace “No reference” for APIs with compact meaningful metadata, e.g. `2 keys · 2 models`. Keep moderate copy/offering actions in the summary; move repeated operational controls to their matching detail groups. A disclosure `chevron.right`/`chevron.down` replaces the API eye icon, with plain accessibility labels and expanded state. Passwords’ explicit reveal is a different semantic action and is not conflated with it.

**Alternative considered:** keep inline expansion but allocate more width by removing trailing buttons. Rejected because dense API content needs predictable region boundaries, not incremental tweaks to an already crowded column.

### 2. Render public details through a secret-free projection

Create a detail presentation projection such as `CredentialPublicDetails` and `APIKeyDisplayEntry` containing only metadata, stable key UUIDs, optional references/positional labels, model names, and other public values. The existing `CredentialItem.normalizedAPIKeys()` may be used in the controller to locate keys and resolve labels, but raw key values are removed before the detail view receives them. If no canonical array exists, legacy normalization resolves one stable entry where available; it must never expose `secret` or `secretID` as a fallback value.

Only the action coordinator holds a credential ID/key ID. `copyAPIKey` and `testModel` resolve secrets at that boundary through `VaultStore`; public view components do not receive `revealedSecret` and do not perform reveal calls. Captions, accessibility labels, and selected-text content all originate from the same projection, making privacy structural rather than dependent on one `if isAPIKey` guard. Empty entries show “No usable API key” rather than a raw legacy fallback or identifier.

**Alternative considered:** retain direct `CredentialItem` access and add more visibility checks. Rejected because raw values remain readily available in every future detail component and legacy fallbacks can reintroduce exposure unnoticed.

### 3. Establish a native macOS compact design system, not generic oversized minimalism

Keep existing semantic theme colors, extending shared `KM` tokens with:

- `caption`: platform-native `.caption`, using approximately 11pt; explicit medium contrast, not arbitrary opacity reduction.
- `body`: `.callout`/approximately 13pt for public values, model names, and field labels with 1.35–1.5 line spacing.
- `sectionTitle`: approximately 11pt/semibold with purposeful tracking, consistent across groups.
- `monoValue`: SF Monospaced, at least 12pt where practical, preserving single-line ellipses only with explicit copy/tooltips for complete content.
- Four/eight-point spacing and 10–12pt card radii; no extra decorative gradients.

Use native `Button` elements with a shared action style giving a visible pressed state and at least a 32×32pt visual control, with effective hit areas approaching 40×40pt and 8pt separation. Large text wraps or stacks field actions below values instead of clipping. Fixed-height and single-width action labels are avoided. Each row avoids placing more than two icon-only buttons. Existing theme tokens remain semantic; no UX-specific raw-color literals are introduced.

**Alternative considered:** import the UI skill’s “exaggerated minimalism” and external Plus Jakarta Sans suggestion. Rejected: the oversized hero treatment and front-end font system are inappropriate to a dense native menu-bar security tool.

### 4. Group public content and keep asynchronous feedback stable

Build `ConnectionSection`, `APIKeysSection`, `ModelsSection`, and `NotesTagsSection` in a new focused source file. Each has a small heading, an inset background surface, and rows with values and right-aligned/secondary actions.

- `ConnectionSection`: URL value with Copy and Open; a missing URL is omitted, though testing help refers to it when needed.
- `APIKeysSection`: per-key reference/positional labels with separate fixed concealed indicators (accessibility-hidden) and Copy buttons; never parse or copy visible secret text.
- `ModelsSection`: one test-key selector in its heading, selecting from safe key metadata and labeling the actual choice. Each model row has Copy and **Test Model**. Below it, a lightweight full-width status line contains loading/success/error text, not the test button label reshaped around feedback. Unavailable reasons appear below the action and offer recovery (“Add a base URL in Edit”).
- `NotesTagsSection`: text wraps naturally, tags use contained chips without excessive per-row capitals or low-contrast labels.

Use `@Environment(\.accessibilityReduceMotion)` for expansion and feedback transitions. Prefer opacity/conventional scale-independent transitions; avoid width animations. At most 150–250ms micro-interactions reflect state rather than decorate fields. Reset only detail-local transient status when stored inputs change; do not trigger network work from rendering.

### 5. Restore the AppKit Edit menu before touching text behavior

At launch, configure an `NSApp.mainMenu` with at least application and Edit menus. Give Edit standard items targeting the responder chain:

- `undo:`, `redo:` if included naturally.
- `cut:`, `copy:`, `paste:`, `selectAll:` with ⌘X, ⌘C, ⌘V, ⌘A key equivalents and standard modifier masks.

The local monitor only returns `nil` for a matched application shortcut it actually handles; all text-edit sequences continue into AppKit menu/first-responder dispatch. `showPanel` continues to activate the app, make the panel key, and order it forward. On clicking a text editor, ensure AppKit gives it first-responder status even in the `.nonactivatingPanel`; change panel configuration only if direct testing proves `.becomesKeyOnlyIfNeeded` or host-window behavior still drops focus.

**Alternative considered:** implement custom pasteboard copy/paste handlers in every SwiftUI field. Rejected because it duplicates standard selection behavior and would not repair text replacement, undo, first-responder focus, or context menus.

### 6. Separate list navigation, text selection, and application shortcuts

Place summary background navigation in the summary hit area rather than on the entire expanded details container. Keep text-selection-capable fields outside gesture coverage. A disclosure control supplies large and keyboard-accessible navigation even if the background is not available for taps; field selection or Copy never fires a parent button/gesture.

Before handling ⌘1–⌘9, check active UI state **and** current first responder. If a text editor (including an `NSTextField`’s field editor / `NSTextView`) is active, return the event unhandled. Relevant import, recovery, editor, and settings presentations disable quick-copy, not only editor/settings as currently coded. Otherwise copy the corresponding item as before, with no secret text output. Add `⌘1…⌘9` documentation plus context-specific tooltip hints for row/copy actions; do not display one key-number shortcut on every key row unless it truly maps there.

**Alternative considered:** bind all Command-number shortcuts exclusively to visible buttons using `.keyboardShortcut`. Rejected as an initial approach because visible rows/panels may receive SwiftUI shortcut focus differently from the custom panel and key-label mapping must remain consistent with quick-copy ordering; if tested reliable, this can replace manual matching in a later refinement.

### 7. Add proof of privacy at both presentation and delivered-binary levels

Core tests assert that public presentation projections contain expected UUIDs and references but not fixture secrets, secretID, or key excerpts. They cover canonical multi-key records, legacy items with secret-only fields, empty arrays, missing references, and names that might themselves look like secrets. Add rendering-focused view tests/fixtures where the existing Swift package test harness permits them; otherwise record which cases require live interface coverage.

For the reported exposure:

1. Capture the exact reproduction and compare it against the current app binary path/process—not an old running copy.
2. Include a build identifier in the distributed app’s bundle metadata (without revealing data in the UI) and record it in the verification checklist.
3. Run a known-distinct secret fixture through expansion, disclosure, copy, test selection/results, rapid toggles, and assistive output.
4. Require absence from rendered source/hierarchy or screenshot trace. If it appears, the change remains pending even if every unit test passes. Fix the remaining surface instead of claiming source concealment is enough.

Do not store real user API keys in test fixtures or logs. Use only an unmistakable synthetic token.

**Alternative considered:** trust the existing fixed concealed-indicator code after rebuilding. Rejected because the user reports observed exposure despite it already existing, and swapping only an icon would not prove privacy.

### 8. Verify against the working toolchain and current behavior, not previous unchecked completions

Run the core test executable and release app build with the working `MacOSX26.5.sdk`, because this environment’s default SDK lacks SwiftUI macro plugins. Do not globally change the developer environment in this scope. Test both light and dark appearances, larger text, keyboard-only operation, and reduced motion.

Exercise editing in secure API fields, note bodies, model/base-URL/name/settings inputs and selected public text. The currently working global open/close shortcut must remain correct while another app is focused, with an editor open, and with Caps Lock on. Duplicate handling must not regress. The previous change’s unchecked 6.5/7.2 scenarios remain separate until explicitly verified; this change’s acceptance evidence must not silently mark them complete.

## Risks / Trade-offs

- **New AppKit main menus alter an accessory app’s standard key handling.** → Keep menus standard and only control the custom global/item shortcuts; add Command C/X/V/A regressions with a focused field and sheet.
- **A secret-free projection duplicates key-label logic.** → Reuse normalized entry behavior and labels in the controller rather than duplicating sanitization across display rows; test legacy/canonical parity.
- **Expanded detail cards lengthen an already compact scrolling list.** → Constrain expansion to one card, retain summary heights and grouped sections, and keep no oversized headers or panel resizing.
- **Native text selection varies across SwiftUI fields and macOS versions.** → Begin with standard menu/responder restoration, retain Copy controls as reliable fallbacks, and manually verify selection in every specified field before completion.
- **Wider action targets increase vertical density.** → Use shared press areas and purposeful rows; collapse secondary actions into menus where a field needs more than two controls.
- **Live keyboard, assistive-reader, and current-bundle proof require desktop interaction.** → Record these as explicit UI gate tasks. Do not mark requirements complete solely from source inspection or core tests.
- **A new build identifier requires a release-build choice.** → Derive it from the existing build metadata or controlled build script without changing user data; verify which app the OS launches.

## Migration Plan

1. Extract and reuse the current copy/test action callbacks while introducing the public projection behind one detail view at a time.
2. Restore standard menus/responder behavior with the current panel lifecycle and global hotkey unchanged; verify no regression before changing shortcut guards.
3. Replace card layout with summary/detail subviews and shared styles, preserving existing credential operations and last-used copy/test semantics.
4. Add fixtures and integration checks that demonstrate secret concealment before rebuilding the distributable app.
5. Build `build/KeyMan.app` with the supported SDK and replace only the intended delivered bundle after the user’s current process is identified. A fresh backup remains the safe mitigation for unrelated migration behavior.
6. If layout regressions require rollback, restore the previous detail assembly without changing vault data or the stable key/backup schema.

## Open Questions

The exact screen or storage shape responsible for the user’s remaining raw-key exposure is not proven from the current source. It must be traced during verification and may require no new schema or UI surface. If investigation reveals a separate deliberate reveal feature unrelated to library/public details, update scope before extending this change rather than silently broadening it.
