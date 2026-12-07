## 1. Opening Screen Interaction

- [x] 1.1 Replace split Sort label+icon with single tappable pill showing current sort order
- [x] 1.2 Change credential list scroll indicators from hidden to automatic so long lists show a vertical scrollbar
- [x] 1.3 Add tooltips/accessibility labels to CredentialRow icon actions: reveal, copy, favorite, more
- [x] 1.4 Update EmptyStateView to include the ⌘N add-item shortcut hint
- [x] 1.5 Add shortcut hints to header icon buttons (Settings, Lock) via tooltip text

## 2. Settings Navigation & Layout

- [x] 2.1 Replace fixed `.frame(width: 420, height: 460)` on SettingsNavView with flexible sizing and `maxHeight`
- [x] 2.2 Add one-line description subtitles under each Settings list row
- [x] 2.3 Add explicit back button to SettingsDetailView toolbar that pops the NavigationStack path
- [x] 2.4 Wrap SettingsDetailView content in ScrollView so detail content never clips
- [x] 2.5 Add prominent close button to Settings window chrome
- [x] 2.6 Add explicit "Save Changes" button in Settings detail footer with ⌘↵ shortcut

## 3. Editor Scroll & Layout

- [x] 3.1 Wrap CredentialEditorView form in ScrollView and remove fixed 480×640 frame
- [x] 3.2 Visually group conditional fields in editor (Base URL/Model for API keys, Activity/History for existing items)
- [x] 3.3 Tighten TOTP row layout so secret field and algorithm picker do not feel cramped

## 4. Verification

- [x] 4.1 Run `swift build` and confirm 0 errors
- [x] 4.2 Run `swift build --product KeyManTests` and confirm 32/32 tests pass
- [x] 4.3 Run `./build.sh` and confirm `build/KeyMan.app` is produced
