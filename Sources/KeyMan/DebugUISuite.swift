#if DEBUG
import AppKit
import KeyManCore

/// Opt-in native UI verification against an isolated vault and fixture transport.
/// Results and screenshots are stored only in KEYMAN_APP_SUPPORT/KeyMan.
@MainActor
final class DebugUISuite {
    private weak var window: NSWindow?
    private weak var appState: AppState?
    private var checks: [String] = []
    private var clipboardBackup: String?
    private let rawTokens = [
        "sk-FIXTURE-DO-NOT-USE-PRODUCTION",
        "sk-FIXTURE-DO-NOT-USE-BACKUP",
        "sk-FIXTURE-LEGACY-NEVER-DISPLAY"
    ]

    init(window: NSWindow, appState: AppState) {
        self.window = window
        self.appState = appState
        if ProcessInfo.processInfo.environment["KEYMAN_UI_SUITE_CLIPBOARD"] == "restore" {
            clipboardBackup = NSPasteboard.general.string(forType: .string)
        }
    }

    func run() {
        after(0.8) { [weak self] in
            guard let self else { return }
            if ProcessInfo.processInfo.environment["KEYMAN_EDITOR_SUITE"] == "1" {
                self.testEditorSaveLifecycle()
            } else {
                self.testExpandedDetails()
            }
        }
    }

    private func testEditorSaveLifecycle() {
        guard let appState else { return }
        appState.beginEditor(for: nil, defaultKind: CredentialKind.apiKey.rawValue)
        after(0.5) { [weak self] in
            guard let self else { return }
            self.check(self.press(label: "Save"), "Save button is actionable even before a name is supplied")
            self.after(0.2) { [weak self] in
                guard let self else { return }
                self.check(self.windowText().contains("Name is required."), "Blank name exposes a clear inline error")
                guard let nameField = self.findElement({ self.attr($0, kAXIdentifierAttribute) == "credential-name-field" }) else {
                    self.check(false, "Name field has stable testing identifier")
                    self.finish(); return
                }
                self.check(self.attr(nameField, kAXFocusedAttribute) == "1", "First invalid field receives native focus")
                appState.editorDraft?.title = "Native name-only credential"
                self.after(0.2) { [weak self] in
                    guard let self else { return }
                    self.check(!self.windowText().contains("Name is required."), "Editing the name clears its validation error")
                    appState.saveFailureForTesting = NSError(domain: "EditorSuite", code: 9,
                        userInfo: [NSLocalizedDescriptionKey: "Injected save failure."])
                    self.check(self.press(label: "Save"), "Valid draft can be submitted")
                    self.after(self.limitForSave()) { [weak self] in
                        guard let self else { return }
                        self.check(self.windowText().contains("Injected save failure."), "Persistence failure appears in the open editor")
                        self.check(appState.editorDraft?.title == "Native name-only credential", "Failed persistence retains draft")
                        self.check(!appState.vault.items.contains { $0.title == "Native name-only credential" }, "Injected failure creates no item")
                        appState.saveFailureForTesting = nil
                        self.check(self.press(label: "Save"), "Same draft can retry after failure")
                        self.after(self.limitForSave()) { [weak self] in
                            guard let self else { return }
                            self.check(appState.vault.items.contains { $0.title == "Native name-only credential" && $0.apiKeys == [] },
                                  "Name-only API credential saves from native editor")
                            self.testNativeAPIDeletion()
                        }
                    }
                }
            }
        }
    }

    private func limitForSave() -> TimeInterval { 1.2 }

    private func testNativeAPIDeletion() {
        guard let appState, let item = appState.vault.items.first(where: { $0.title == "OpenAI" }) else {
            check(false, "API deletion fixture exists"); finish(); return
        }
        appState.beginEditor(for: item, defaultKind: item.kind)
        after(0.5) { [weak self] in
            guard let self else { return }
            self.check(self.press(label: "Remove key"), "Only stored API row can be removed")
            self.check(self.press(label: "Remove key"), "Second stored API row can be removed")
            self.check(appState.editorDraft?.apiKeyRows.isEmpty == true, "Native remove actions leave canonical empty draft")
            self.check(self.press(label: "Save"), "Explicit empty-key draft submits")
            self.after(self.limitForSave()) { [weak self] in
                guard let self else { return }
                let saved = appState.vault.items.first(where: { $0.id == item.id })
                self.check(saved?.apiKeys == [] && saved?.secret == nil, "Native deletion of every API key persists")
                self.check(saved?.viewCount == item.viewCount && saved?.copyCount == item.copyCount,
                      "Native save does not reset activity counters")
                self.testSaveCoordinatorOutcomes()
            }
        }
    }

    private func testSaveCoordinatorOutcomes() {
        guard let appState, let existing = appState.vault.items.first(where: { $0.title == "OpenAI" }) else { return }
        appState.beginEditor(for: nil, defaultKind: CredentialKind.apiKey.rawValue)
        appState.duplicateResolutionForTesting = .cancel
        var duplicate = existing
        duplicate.id = UUID()
        var outcome: SaveOutcome?
        appState.save(item: duplicate, secret: "") { outcome = $0 }
        if case .cancelled = outcome {
            check(true, "Duplicate cancellation has a distinct non-error outcome")
        } else {
            check(false, "Duplicate cancellation has a distinct non-error outcome")
        }
        check(appState.editorDraft != nil && appState.errorMessage == nil,
              "Cancellation keeps draft and displays no misleading error")
        appState.duplicateResolutionForTesting = nil
        let existingCount = appState.vault.items.count
        appState.isWorking = true
        outcome = nil
        let candidate = CredentialItem(id: UUID(), kind: CredentialKind.password.rawValue,
            title: "Concurrent save must not create this item", account: "", notes: "",
            secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date())
        appState.save(item: candidate, secret: "") { outcome = $0 }
        if case .failure = outcome {
            check(true, "Repeated save during a busy operation reports failure before persistence")
        } else {
            check(false, "Repeated save during a busy operation reports failure before persistence")
        }
        check(appState.editorDraft != nil && appState.vault.items.count == existingCount,
              "Busy rejection preserves draft and does not create an item")
        appState.isWorking = false
        appState.errorMessage = nil
        appState.showingEditor = false
        finish()
    }

    private func after(_ seconds: TimeInterval, block: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: block)
    }

    private func check(_ condition: Bool, _ message: String) {
        checks.append("\(condition ? "PASS" : "FAIL"): \(message)")
    }

    private func checkNoSecrets(_ message: String) {
        let text = windowText()
        for token in rawTokens {
            check(!text.contains(token), "\(message): full token concealed (\(token))")
            check(!text.contains(String(token.dropLast(4))), "\(message): token prefix concealed (\(token))")
            check(!text.contains(String(token.suffix(8))), "\(message): token suffix concealed (\(token))")
        }
    }

    private func finish() {
        if let dir = fixtureDirectory() {
            let report = checks.joined(separator: "\n")
            try? (report + "\n").write(to: dir.appendingPathComponent("suite-results.txt"),
                                      atomically: true, encoding: .utf8)
        }
        if ProcessInfo.processInfo.environment["KEYMAN_UI_SUITE_CLIPBOARD"] == "restore" {
            NSPasteboard.general.clearContents()
            if let clipboardBackup { NSPasteboard.general.setString(clipboardBackup, forType: .string) }
        }
    }

    // MARK: - Disclosure, public fields, and model feedback

    private func testExpandedDetails() {
        let edit = NSApp.mainMenu?.items.first(where: { $0.title == "Edit" })?.submenu
        let actions = edit?.items.compactMap { $0.action.map { NSStringFromSelector($0) } } ?? []
        for expected in ["undo", "redo", "cut:", "copy:", "paste:", "selectAll:"] {
            check(actions.contains(expected), "running application Edit menu provides \(expected)")
        }
        capture("collapsed")
        checkNoSecrets("collapsed cards")
        check(press(label: "Show details"), "first disclosure button responds to native action")
        after(0.4) { [weak self] in self?.captureExpanded() }
    }

    private func captureExpanded() {
        capture("expanded")
        let text = windowText()
        for expected in ["Connection", "API Keys", "Models", "Production", "API key value concealed", "Notes & Tags"] {
            check(text.contains(expected), "expanded details show \(expected)")
        }
        checkNoSecrets("expanded cards")
        check(text.contains("2 keys · 2 models"), "compact API summary shows key and model counts")
        check(press(label: "Copy Production"), "named key Copy control responds natively")
        check(NSPasteboard.general.string(forType: .string) == rawTokens[0],
              "copy resolves exact Production secret by stable key ID without reveal")
        check(appState?.revealedSecrets.isEmpty == true, "copy does not populate public reveal state")
        check(press(label: "Test gpt-4o with selected API key"), "first model test starts via native action")
        waitForText("Model gpt-4o, connection verified") { [weak self] in
            guard let self else { return }
            self.capture("model-success")
            if let appState = self.appState,
               let item = appState.vault.items.first(where: { $0.title == "OpenAI" }) {
                let details = CredentialPublicDetails(item: item)
                let keyID = appState.selectedTestKeyID(for: details)
                self.check(appState.modelTestState(credentialID: item.id, keyID: keyID, model: "gpt-4o") == .succeeded,
                           "first model reaches success with the selected stored key")
                if let secondKey = details.keys.last {
                    appState.selectTestKey(secondKey.id, for: details)
                    self.check(appState.selectedTestKeyID(for: details) == secondKey.id,
                               "shared model-heading key selector changes the intended credential only")
                    self.check(appState.modelTestState(credentialID: item.id, keyID: keyID, model: "gpt-4o") == .succeeded,
                               "changing selected key preserves the first key/model result association")
                }
            }
            self.check(self.press(label: "Test o3 with selected API key"), "second model can be tested independently with the chosen key")
            let providerMessage = "The fixture provider rejects this model because authentication is required."
            self.waitForText("Model o3, \(providerMessage)") { [weak self] in
                guard let self else { return }
                self.capture("model-failure")
                self.check(self.windowText().contains(providerMessage), "provider failure preserves its specific structured error message")
                self.checkNoSecrets("test feedback")
                self.testPublicTextAndSummary()
            }
        }
    }

    private func testPublicTextAndSummary() {
        // Clear transient footer feedback (its per-second countdown changes
        // every capture) so the stability comparison isolates hover rendering.
        appState?.statusMessage = nil
        appState?.errorMessage = nil
        check(hoverCursor(value: "OpenAI"), "summary accepts steady pointer hover")
        after(0.6) { [weak self] in
            guard let self else { return }
            self.capture("hover-steady-1")
            self.after(0.6) {
                self.capture("hover-steady-2")
                self.check(self.identicalCaptures("hover-steady-1", "hover-steady-2"), "steady card hover stops changing after the initial subtle tint")
                self.check(self.windowText().contains("Connection"), "hovering the summary never activates or collapses the card")
                self.testPublicTextAndSummaryAfterHover()
            }
        }
    }

    private func testPublicTextAndSummaryAfterHover() {
        check(click(value: "gpt-4o"), "public model text receives a direct native click")
        check(windowText().contains("Connection"), "public text click does not collapse its card")
        checkNoSecrets("public model click")
        check(click(value: "OpenAI"), "credential summary title receives a direct native click")
        after(0.35) { [weak self] in
            guard let self else { return }
            self.check(!self.windowText().contains("Connection"), "direct summary click collapses exactly once")
            self.check(self.click(value: "OpenAI"), "collapsed summary can be clicked again")
            self.after(0.35) {
                self.check(self.windowText().contains("Connection"), "direct summary click reopens exactly once")
                self.checkNoSecrets("repeated direct summary taps")
                self.testUnavailableDetails()
            }
        }
    }

    private func testUnavailableDetails() {
        appState?.searchText = "Local gateway"
        after(0.3) { [weak self] in
            guard let self else { return }
            self.check(self.press(label: "Show details"), "unavailable fixture disclosure is reachable")
            self.after(0.35) {
                self.capture("unavailable")
                let text = self.windowText()
                self.check(text.contains("Add a base URL and an API key in Edit before testing."), "missing prerequisites have visible recovery guidance")
                self.check(text.contains("No usable API key"), "no-key fixture has a safe recovery state")
                let test = self.findElement { self.label($0).contains("Test model-requiring-configuration") }
                self.check(self.attr(test, kAXEnabledAttribute) == "0", "unavailable Test Model control is visibly disabled")
                if let appState = self.appState, let item = appState.vault.items.first(where: { $0.title == "Local gateway" }) {
                    let before = appState.modelTestStates
                    appState.testModel("model-requiring-configuration", for: CredentialPublicDetails(item: item))
                    self.check(appState.modelTestStates == before, "unavailable action cannot start a request")
                }
                self.appState?.searchText = ""
                self.after(0.3) { self.testLegacy() }
            }
        }
    }

    private func testLegacy() {
        check(press(label: "Hide details"), "expanded disclosure collapse action is reachable")
        after(0.35) { [weak self] in
            guard let self else { return }
            self.check(!self.windowText().contains("Model gpt-4o"), "collapsed card removes public detail groups")
            self.check(self.press(label: "#legacy"), "legacy tag filter isolates the legacy credential")
            self.after(0.35) {
                self.check(self.windowText().contains("Legacy fixture"), "legacy credential is the filtered target")
                self.check(self.press(label: "Show details"), "legacy disclosure is reachable")
                self.after(0.35) {
                    self.capture("legacy-expanded")
                    self.check(self.windowText().contains("API key value concealed"), "legacy storage presents a safe concealed key")
                    self.checkNoSecrets("legacy disclosure")
                    self.testEditingFields()
                }
            }
        }
    }

    // MARK: - Editing and first responder routing

    private func testEditingFields() {
        guard let appState, let item = appState.vault.items.first(where: { $0.title == "OpenAI" }) else {
            check(false, "OpenAI editing fixture available")
            finish()
            return
        }
        appState.beginEditor(for: item, defaultKind: item.kind)
        after(0.6) { [weak self] in
            guard let self else { return }
            self.capture("editor-fields", window: NSApp.keyWindow)
            for (identifier, value) in [
                ("credential-name-field", "NAME-PASTE"),
                ("credential-base-url-field", "https://fixture.invalid/paste"),
                ("credential-model-field-0", "model-paste")
            ] {
                self.verifyTextField(identifier: identifier, value: value)
            }
            guard let secure = self.findElement( {
                self.label($0).hasPrefix("Replace ") && self.label($0).contains("API key")
            }) else {
                self.check(false, "secure replacement API-key input exists")
                self.finish()
                return
            }
            self.check(self.focus(secure), "secure field accepts first-responder focus")
            self.check(self.textEditor() != nil, "secure field first responder is a real AppKit text editor")
            let sample = "PASTED-FIXTURE-TEXT"
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(sample, forType: .string)
            self.sendKey(code: 9, char: "v")
            self.check(self.textEditor()?.string == sample, "Command-V pastes into the focused secure field")
            self.check(!self.windowText().contains(sample), "secure replacement input does not expose pasted text accessibly")
            let clipboardBefore = NSPasteboard.general.string(forType: .string)
            self.sendKey(code: 18, char: "1")
            self.check(NSPasteboard.general.string(forType: .string) == clipboardBefore, "Command-1 cannot copy behind an active editor")
            self.check(self.textEditor()?.string == sample, "numeric quick copy leaves active input unchanged")
            self.sendKey(code: 0, char: "a")
            self.check(self.textEditor()?.selectedRange.length == self.textEditor()?.string.count, "Command-A selects the entire secure replacement input")
            self.sendKey(code: 8, char: "c")
            self.check(NSPasteboard.general.string(forType: .string) == sample, "Command-C copies focused selected text")
            self.sendKey(code: 7, char: "x")
            self.after(0.2) {
                self.check(self.textEditor()?.string.isEmpty == true, "Command-X cuts focused selected text")
                self.sendKey(code: 9, char: "v")
                self.check(self.textEditor()?.string == sample, "Command-V restores cut field text without losing focus")
                if let note = self.appState?.vault.items.first(where: { $0.kind == CredentialKind.note.rawValue }) {
                    self.appState?.beginEditor(for: note, defaultKind: note.kind)
                    self.after(0.4) { self.testNoteEditor() }
                }
            }
        }
    }

    private func verifyTextField(identifier: String, value: String) {
        guard let element = findElement( { self.attr($0, kAXIdentifierAttribute) == identifier }) else {
            check(false, "\(identifier) exists")
            return
        }
        check(focus(element), "\(identifier) accepts first-responder focus")
        check(textEditor() != nil, "\(identifier) retains an AppKit insertion point")
        let original = textEditor()?.string ?? ""
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        sendKey(code: 9, char: "v")
        check(textEditor()?.string == value, "Command-V pastes into \(identifier)")
        sendKey(code: 18, char: "1")
        check(NSPasteboard.general.string(forType: .string) == value, "Command-1 cannot replace clipboard while \(identifier) is focused")
        sendKey(code: 0, char: "a")
        NSPasteboard.general.setString(original, forType: .string)
        sendKey(code: 9, char: "v")
    }

    private func testNoteEditor() {
        guard let notes = findElement( { self.attr($0, kAXRoleAttribute) == "AXTextArea" }) else {
            check(false, "note text area exists for keyboard tests")
            finish()
            return
        }
        check(focus(notes), "note editor obtains keyboard focus")
        sendKey(code: 0, char: "a")
        sendKey(code: 8, char: "c")
        check(NSPasteboard.general.string(forType: .string) == textEditor()?.string, "note contents copy with Command-C")
        let noteText = textEditor()?.string
        sendKey(code: 7, char: "x")
        check(textEditor()?.string.isEmpty == true, "note selection cuts with Command-X")
        sendKey(code: 9, char: "v")
        check(textEditor()?.string == noteText, "note text pastes with Command-V")
        appState?.showingEditor = false
        appState?.activeTagFilter = nil
        after(0.4) { [weak self] in self?.testSettings() }
    }

    private func testSettings() {
        appState?.showingSettings = true
        after(0.7) { [weak self] in
            guard let self else { return }
            self.check(self.press(containing: "Categories"), "Settings category editor opens")
            self.after(0.6) {
                // The Settings sheet is a separate AX window; its last text
                // field is the new-category input (placeholder isn't exposed).
                guard let field = self.allElements().last(where: {
                    self.attr($0, kAXRoleAttribute) == "AXTextField"
                }) else {
                    self.check(false, "settings new-category field exists")
                    self.capture("settings-editing", window: NSApp.keyWindow)
                    self.appState?.showingSettings = false
                    self.after(0.4) { self.testListQuickCopy() }
                    return
                }
                self.check(self.focus(field), "settings field accepts first-responder focus")
                self.check(self.textEditor() != nil, "settings field retains an AppKit insertion point")
                let original = self.textEditor()?.string ?? ""
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("SETTINGS-PASTE", forType: .string)
                self.sendKey(code: 9, char: "v")
                self.check(self.textEditor()?.string == "SETTINGS-PASTE", "Command-V pastes into the settings field")
                self.sendKey(code: 18, char: "1")
                self.check(NSPasteboard.general.string(forType: .string) == "SETTINGS-PASTE",
                           "Command-1 cannot replace clipboard while the settings field is focused")
                self.sendKey(code: 0, char: "a")
                NSPasteboard.general.setString(original, forType: .string)
                self.sendKey(code: 9, char: "v")
                self.capture("settings-editing", window: NSApp.keyWindow)
                self.appState?.showingSettings = false
                self.after(0.4) { self.testListQuickCopy() }
            }
        }
    }

    private func testListQuickCopy() {
        guard let panel = window else { finish(); return }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("BEFORE-LIST-QUICK-COPY", forType: .string)
        check(!KeyManMenuSupport.isTextEditingResponder(NSApp.keyWindow?.firstResponder), "credential list—not a text editor—owns focus")
        sendKey(code: 18, char: "1")
        check(NSPasteboard.general.string(forType: .string) == rawTokens[0], "Command-1 copies the first filtered/sorted list credential")
        check(appState?.statusMessage?.contains("Clipboard clears") == true, "list quick copy provides visible success feedback")
        checkNoSecrets("list quick copy")
        testGlobalShortcuts()
    }

    // MARK: - Global toggle integration

    /// Sends the app's actually-configured toggle shortcut, not an assumed
    /// default; persisted UserDefaults may hold a user-customized shortcut.
    private func sendToggleShortcut(capsLock: Bool = false) {
        guard let appState else { return }
        let shortcut = appState.toggleShortcut
        var modifiers: NSEvent.ModifierFlags = shortcut.modifierFlags
        if capsLock { modifiers.insert(.capsLock) }
        // Derive a representative character from the saved key code via the
        // event's charactersIgnoringModifiers path; matching uses keyCode.
        let keyCode = shortcut.keyCode
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: modifiers, timestamp: 0,
            windowNumber: NSApp.keyWindow?.windowNumber ?? 0, context: nil,
            characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: keyCode) else {
            check(false, "construct toggle shortcut event")
            return
        }
        NSApp.sendEvent(event)
    }

    private func postToggleShortcut() {
        guard let appState else { return }
        let shortcut = appState.toggleShortcut
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: false)
        var flags: CGEventFlags = []
        if shortcut.modifierFlags.contains(.command) { flags.insert(.maskCommand) }
        if shortcut.modifierFlags.contains(.shift) { flags.insert(.maskShift) }
        if shortcut.modifierFlags.contains(.option) { flags.insert(.maskAlternate) }
        if shortcut.modifierFlags.contains(.control) { flags.insert(.maskControl) }
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func testGlobalShortcuts() {
        guard let appState, window != nil else { finish(); return }
        appState.showingEditor = true
        after(0.5) { [weak self] in
            guard let self else { return }
            self.check(self.window?.isVisible == true && self.appState!.showingEditor,
                       "panel is open with the editor sheet for the close leg")
            self.sendToggleShortcut(capsLock: true)
            self.after(1.0) {
                self.check(self.window?.isVisible == false, "Caps Lock and a sheet do not prevent the global close shortcut")
                self.check(!self.appState!.showingEditor, "global close dismisses the active sheet as intended")
                self.testGlobalShortcutsFromOtherApp()
            }
        }
    }

    private func testGlobalShortcutsFromOtherApp() {
        if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
            finder.activate(options: .activateAllWindows)
        }
        after(0.4) { [weak self] in
            guard let self else { return }
            self.check(NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "local.keyman.app", "another application owns focus before global open")
            self.postToggleShortcut()
            self.after(1.0) {
                self.check(self.window?.isVisible == true, "global open works from another application")
                self.sendToggleShortcut()
                self.after(1.0) {
                    self.check(self.window?.isVisible == false, "one global press closes exactly once")
                    self.finish()
                }
            }
        }
    }

    // MARK: - Native input and accessibility helpers

    private func focus(_ element: AXUIElement?) -> Bool {
        guard let element else { return false }
        return AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
    }

    private func textEditor() -> NSTextView? {
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView { return editor }
        if let field = NSApp.keyWindow?.firstResponder as? NSTextField {
            return field.currentEditor() as? NSTextView
        }
        return nil
    }

    private func sendKey(code: UInt16, char: String, modifiers: NSEvent.ModifierFlags = [.command]) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: modifiers, timestamp: 0,
            windowNumber: NSApp.keyWindow?.windowNumber ?? 0, context: nil,
            characters: char, charactersIgnoringModifiers: char,
            isARepeat: false, keyCode: code) else {
            check(false, "construct command key event \(code)")
            return
        }
        NSApp.sendEvent(event)
    }

    private func hoverCursor(value: String) -> Bool {
        guard let element = findElement({ self.attr($0, kAXValueAttribute) == value }),
              var point = position(element), let size = size(element) else { return false }
        point.x += min(12, size.width / 2)
        point.y += size.height / 2
        let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        event?.post(tap: .cghidEventTap)
        return event != nil
    }

    private func identicalCaptures(_ first: String, _ second: String) -> Bool {
        guard let dir = fixtureDirectory() else { return false }
        let a = try? Data(contentsOf: dir.appendingPathComponent("\(first).png"))
        let b = try? Data(contentsOf: dir.appendingPathComponent("\(second).png"))
        return a != nil && a == b
    }

    private func click(value: String) -> Bool {
        guard let element = findElement( { self.attr($0, kAXValueAttribute) == value }),
              var point = position(element), let size = size(element) else { return false }
        point.x += min(12, size.width / 2)
        point.y += size.height / 2
        let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
        return down != nil && up != nil
    }

    private func position(_ element: AXUIElement) -> CGPoint? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(raw as! AXValue, .cgPoint, &point) ? point : nil
    }

    private func size(_ element: AXUIElement) -> CGSize? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(raw as! AXValue, .cgSize, &size) ? size : nil
    }

    private func waitForText(_ text: String, remaining: Int = 60, completion: @escaping @MainActor () -> Void) {
        if windowText().contains(text) { completion(); return }
        if remaining == 0 {
            check(false, "wait for \(text) timed out")
            completion()
            return
        }
        after(0.12) { [weak self] in
            self?.waitForText(text, remaining: remaining - 1, completion: completion)
        }
    }

    private func fixtureDirectory() -> URL? {
        guard let support = ProcessInfo.processInfo.environment["KEYMAN_APP_SUPPORT"], !support.isEmpty else { return nil }
        return URL(fileURLWithPath: support).appendingPathComponent("KeyMan")
    }

    private func capture(_ name: String, window explicitWindow: NSWindow? = nil) {
        guard let panel = explicitWindow ?? window else { return }
        DebugFixture.capture(window: panel, name: name)
    }

    private func windowText() -> String {
        lines(AXUIElementCreateApplication(getpid()), depth: 0).joined(separator: "\n")
    }

    private func lines(_ element: AXUIElement, depth: Int) -> [String] {
        var result = [attr(element, kAXValueAttribute) ?? attr(element, kAXTitleAttribute) ?? ""]
        if depth == 0, attr(element, kAXRoleAttribute) == "AXApplication" {
            return windows(element).flatMap { lines($0, depth: depth + 1) }
        }
        for child in children(element) { result.append(contentsOf: lines(child, depth: depth + 1)) }
        return result
    }

    private func windows(_ root: AXUIElement) -> [AXUIElement] {
        children(root).filter { ["AXWindow", "AXSheet"].contains(attr($0, kAXRoleAttribute) ?? "") }
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private func attr(_ element: AXUIElement?, _ name: String) -> String? {
        guard let element else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let raw = value else { return nil }
        if CFGetTypeID(raw) == CFStringGetTypeID() { return raw as! String }
        if CFGetTypeID(raw) == CFBooleanGetTypeID() { return (raw as! Bool) ? "1" : "0" }
        return nil
    }

    private func allElements() -> [AXUIElement] {
        var all: [AXUIElement] = []
        func walk(_ element: AXUIElement) {
            all.append(element)
            for child in children(element) { walk(child) }
        }
        for window in windows(AXUIElementCreateApplication(getpid())) { walk(window) }
        return all
    }

    private func findElement(_ predicate: (AXUIElement) -> Bool) -> AXUIElement? {
        allElements().first(where: predicate)
    }

    private func label(_ element: AXUIElement) -> String {
        attr(element, kAXDescriptionAttribute) ?? attr(element, kAXTitleAttribute) ?? ""
    }

    private func press(containing fragment: String) -> Bool {
        guard let button = findElement({
            let description = self.label($0)
            return description.contains(fragment) && self.hasPressAction($0)
        }) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    private func hasPressAction(_ element: AXUIElement) -> Bool {
        var actions: CFArray?
        guard AXUIElementCopyActionNames(element, &actions) == .success,
              let actions, (actions as? [String])?.contains(kAXPressAction) == true else { return false }
        return true
    }

    private func press(label: String) -> Bool {
        guard let button = findElement({
            let description = self.attr($0, kAXDescriptionAttribute)
            let title = self.attr($0, kAXTitleAttribute)
            let prefix = "\(label) ·"
            let matches = description == label || title == label
                || description?.hasPrefix(prefix) == true || title?.hasPrefix(prefix) == true
            return matches && self.hasPressAction($0)
        }) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }
}
#endif
