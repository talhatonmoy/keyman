# Tasks

## 1. Secret-free public projection and operations

- [x] 1.1 Add a public credential-detail projection containing only metadata, stable key IDs, names, references, positional labels, models, URLs, notes, tags, and timestamps; verify canonical normalization handles legacy records, missing references, empty values, and no-canonical-array cases without exposing legacy `secret`/`secretID` strings.
- [x] 1.2 Route key-specific copy and model tests by credential/key IDs at the action/storage boundary, and remove the public detail components’ direct access to secrets, cached reveal data, and eye/reveal semantics; verify correct values are selected by ID with no reveal-state population.
- [x] 1.3 Add synthetic-token projection/accessibility-label tests for canonical, legacy, zero-key, multi-key, and copy/test-selection fixtures; verify no full or partial secret appears in public values, selected public text, textual labels, or fixed concealed placeholders, and `test.sh` passes with the supported SDK.
- [x] 1.4 Exercise a legacy and a current API credential in the refactored app against a known synthetic secret, including disclosure, collapse/reopen, direct card taps, copying, and test controls; verify only pre-migration-safe concealed/empty states and public metadata appear and neither operation reveals the token.

## 2. Correct standard keyboard input and focus routing

- [x] 2.1 Configure the app’s standard application/Edit menus with responder-chain Cut, Copy, Paste, Select All (and intended undo/redo) commands, without changing the working global toggle; verify `NSApp.mainMenu` enumerates expected selectors/key equivalents and all custom local events not explicitly handled pass through.
- [x] 2.2 Verify host-panel and sheet first-responder behavior for secure API fields, note bodies, name/base-URL/model inputs, and settings fields; only if necessary, adjust panel/host focus behavior so typing keeps an insertion point and Command C/X/V/A reaches the active input.
- [x] 2.3 Constrain existing ⌘1–⌘9 copying to list-only interactions by both active presentation and actual first responder, including `NSTextField.currentEditor()`/`NSTextView`; verify an active editor never causes background clipboard writes while every documentable list quick-copy target still executes with feedback.
- [x] 2.4 Remove card-wide detail-tap coverage from text-selection regions and keep disclosure/background navigation separated from field operations; verify selecting and copying model, URL, or note text does not expand/collapse the card or invoke adjacent copy controls and the context menu continues working.
- [x] 2.5 Document standard editing shortcuts and correctly scoped numeric quick-copy behavior in README plus appropriate accessible tooltips; verify each advertised shortcut performs only the described operation in the running app.

## 3. Native detail layout and design system

- [x] 3.1 Refactor credential cards into a compact summary and a full-width expanded detail region below it, rendering the summary’s useful key/model counts instead of an API “No reference”; verify the summary height is stable and details are no longer constrained by sibling action controls.
- [x] 3.2 Add shared semantic typography, spacing, surface, and action-target tokens/components using native macOS styles and disclosed chevron controls; verify content values gain readable size/contrast in both existing themes and duplicate/excess action icons are consolidated into labeled controls.
- [x] 3.3 Replace public API eye actions with explicit chevron disclosure and meaningful expanded-state accessibility; verify Tab/Space navigation, visible focus, correct action names, pressed/disabled feedback, and a single activation outcome for all sibling controls.
- [x] 3.4 Implement adaptive wrapping and reduced-motion expansion/status feedback; verify larger system text does not clip or horizontally overflow at the default panel size, long content remains copyable, and Reduce Motion removes nonessential transitions.

## 4. Grouped model and key details

- [x] 4.1 Create grouped Connection, API Keys, Models, and Notes/Tags detail sections using the secret-free projection; verify full-width field sizing, URL open/copy, per-key reference and copy controls, selectable public text, and readable notes/tags without arbitrary uppercase/low-contrast text.
- [x] 4.2 Move the labeled test-key selector to the Models section heading, preserve per-model actions, and place loading/success/failure in a dedicated stable feedback line; verify overlapping outcomes retain the correct key/model association and changing keys does not redraw unrelated widgets.
- [x] 4.3 Provide visible disabled/unavailable-state explanation and recovery guidance for absent base URLs/keys, without reshaping controls around long errors; verify all prerequisite cases, retry after correction, API business behavior, and no unexpected test requests.
- [x] 4.4 Review the completed detail UI in light/dark themes with short/long references, several keys/models, no optional metadata, larger text, VoiceOver, and keyboard-only operation; capture the audit matrix/results rather than declaring visual quality from code review alone.

## 5. Delivered-bundle verification and integration

- [x] 5.1 Record a derived build identifier in bundled metadata and identify the running app’s binary path/process before testing the exposure report; verify stale KeyMan instances are not left running and both the project and intended delivery bundle resolve to the same identifier.
- [ ] 5.2 Execute the reported exposure reproduction in the delivered bundle with a known synthetic token and inspect its actual displayed/accessibility content; if raw or partial exposure remains, keep the change incomplete, identify the offending surface, fix it, and rerun the proof—never substitute a source assumption for the reproduction result.
- [x] 5.3 Run the full interactive keyboard matrix: secure-field paste, note copy/cut/select-all, selected public-field Copy, numeric list copy, settings and editor shortcuts, global open/close from another app/with sheets/Caps Lock, and repeated shortcut presses without double-toggle.
- [x] 5.4 Run core tests, the release build with `MacOSX26.5.sdk`, and `git diff --check`; complete the previous change’s pending desktop checks separately where their scenarios overlap, retain any explicit limitation, and do not archive on automated builds alone.

## 6. Hover refinement and provider diagnostics

- [x] 6.1 Reduce credential hover to a single subtle background tint, removing animated border/shadow and duplicated nested hover transitions so pointer movement does not blink or brighten the card.
- [x] 6.2 Surface structured provider model-test error messages verbatim, preserving HTTP-status fallback and redacting stored credentials or their excerpts without exposing raw response bodies.
- [x] 6.3 Verify provider-message parsing/redaction with core tests, then exercise the updated card hover and provider failure in the native fixture app and rebuild the delivered bundle.
