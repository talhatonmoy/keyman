import AppKit
import Carbon
import Combine
import KeyManCore
import SwiftUI

enum KeyManPopoverSize {
    static let width = 560
    static let height = 660
}

// HotkeyPreference now lives in KeyManCore so tests can exercise matching.

@main
struct KeyManMain {
    @MainActor static let appDelegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = MainActor.assumeIsolated { appDelegate }
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private let appState = AppState()
    let themeManager = ThemeManager()
    private var globalHotKey: EventHotKeyRef?
    private var globalHotKeyHandler: EventHandlerRef?
    private var localMonitor: Any?
    private var cancellables = Set<AnyCancellable>()
    /// Coalesces Carbon + local delivery of one physical key press within a
    /// single main-run-loop turn so one press cannot double-toggle.
    private var lastToggleToken: UInt64 = 0
    #if DEBUG
    private var fixtureSuite: DebugUISuite?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureMainMenu()
        configurePanel()
        configureStatusItem()
        installGlobalHotKeyHandler()
        configureGlobalHotkey()
        observeShortcutChanges()
        attemptBiometricUnlockIfNeeded()
        #if DEBUG
        DebugFixture.bootstrapIfNeeded(appState: appState)
        if ProcessInfo.processInfo.environment["KEYMAN_UI_FIXTURES"] == "1" {
            updateStatusIcon()
            showPanel()
            if let panel {
                if ProcessInfo.processInfo.environment["KEYMAN_UI_AUTORUN"] == "1" {
                    fixtureSuite = DebugUISuite(window: panel, appState: appState)
                    fixtureSuite?.run()
                } else {
                    DebugFixture.captureWhenReady(window: panel, name: "collapsed")
                }
            }
        }
        #endif
        // Restore theme from vault settings (will be updated when vault unlocks)
    }

    func applicationWillTerminate(_ notification: Notification) {
        unregisterGlobalHotkey()
        if let globalHotKeyHandler {
            RemoveEventHandler(globalHotKeyHandler)
            self.globalHotKeyHandler = nil
        }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        appState.store.releaseLock()
    }

    // MARK: - Standard application / responder-chain menus

    private func configureMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "KeyMan")
        let quit = NSMenuItem(title: "Quit KeyMan", action: #selector(quitAction), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = .command
        appMenu.addItem(quit)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        for item in KeyManMenuSupport.standardEditItems {
            editMenu.addItem(NSMenuItem(title: item.title,
                action: item.selector, keyEquivalent: item.keyEquivalent))
        }
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private var activeFirstResponder: NSResponder? {
        NSApp.keyWindow?.firstResponder ?? panel?.firstResponder
    }

    // MARK: - Touch ID

    private let biometricAccount = "vault-biometric"

    private func attemptBiometricUnlockIfNeeded() {
        guard !appState.needsSetup, !appState.isUnlocked else { return }
        Task { @MainActor in
            await appState.attemptBiometricUnlock(account: biometricAccount)
        }
    }

    // MARK: - Panel

    private func configurePanel() {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: KeyManPopoverSize.width, height: KeyManPopoverSize.height),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        p.titlebarAppearsTransparent = true
        p.titleVisibility = .hidden
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.isFloatingPanel = true
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.delegate = self
        p.contentView = NSHostingView(
            rootView: RootView()
                .environmentObject(appState)
                .environmentObject(themeManager)
        )
        p.setFrameOrigin(savedPanelOrigin() ?? defaultPanelOrigin())
        self.panel = p
    }

    private func savePanelOrigin() {
        guard let p = panel else { return }
        UserDefaults.standard.set(p.frame.origin.x, forKey: "panel-origin-x")
        UserDefaults.standard.set(p.frame.origin.y, forKey: "panel-origin-y")
    }

    private func savedPanelOrigin() -> NSPoint? {
        let x = UserDefaults.standard.double(forKey: "panel-origin-x")
        let y = UserDefaults.standard.double(forKey: "panel-origin-y")
        guard x != 0 || y != 0 else { return nil }
        let point = NSPoint(x: x, y: y)
        // Validate against visible screens
        let onScreen = NSScreen.screens.contains { scr in
            NSPointInRect(point, scr.visibleFrame)
        }
        return onScreen ? point : nil
    }

    private func defaultPanelOrigin() -> NSPoint {
        guard let button = statusItem?.button,
              let win = button.window else {
            return NSPoint(x: 100, y: 400)
        }
        let btnFrame = button.convert(button.bounds, to: nil)
        let winFrame = win.convertToScreen(btnFrame)
        return NSPoint(x: winFrame.midX - CGFloat(KeyManPopoverSize.width) / 2,
                       y: winFrame.minY - CGFloat(KeyManPopoverSize.height) - 10)
    }

    // MARK: - Status Item

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Show/Hide KeyMan", action: #selector(togglePanel), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Lock Vault", action: #selector(lockAction), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: "Quit KeyMan", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = .command
        menu.addItem(quitItem)
        statusItem?.menu = menu

        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "key.fill", accessibilityDescription: "KeyMan")
            button.action = #selector(togglePanel)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func updateStatusIcon() {
        statusItem?.button?.image = NSImage(
            systemSymbolName: appState.isUnlocked ? "key.fill" : "lock.fill",
            accessibilityDescription: appState.isUnlocked ? "KeyMan (Unlocked)" : "KeyMan (Locked)"
        )
    }

    // MARK: - Toggle

    @objc private func togglePanel() {
        performToggle()
    }

    /// Single visibility transition entry point used by the status item,
    /// global hotkey, local hotkey, and close actions.
    private func performToggle() {
        let token = DispatchTime.now().uptimeNanoseconds
        if token - lastToggleToken < 50_000_000 { return } // coalesce same-press duplicates
        lastToggleToken = token
        guard let p = panel else { return }
        if p.isVisible {
            p.orderOut(nil)
            savePanelOrigin()
            removeLocalShortcuts()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let p = panel else { return }
        // Restore theme from vault if unlocked
        if appState.isUnlocked {
            themeManager.mode = appState.vault.settings.themeMode
        }
        p.setFrameOrigin(savedPanelOrigin() ?? defaultPanelOrigin())
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        appState.resetAutoLock()
        configureLocalShortcuts()
        if appState.isUnlocked {
            updateStatusIcon()
        }
    }

    @objc private func lockAction() {
        appState.lock()
        if panel?.isVisible == false { return }
        panel?.close()
        removeLocalShortcuts()
        updateStatusIcon()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Global hotkey

    private func configureGlobalHotkey() {
        unregisterGlobalHotkey()
        let shortcut = appState.toggleShortcut
        var modifiers: UInt32 = 0
        if shortcut.modifierFlags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if shortcut.modifierFlags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if shortcut.modifierFlags.contains(.option) { modifiers |= UInt32(optionKey) }
        if shortcut.modifierFlags.contains(.control) { modifiers |= UInt32(controlKey) }

        let hotKeyID = EventHotKeyID(signature: OSType(0x4B4D414E), id: 1)
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode), modifiers, hotKeyID,
            GetApplicationEventTarget(), 0, &globalHotKey
        )
        if status != noErr {
            globalHotKey = nil
            appState.shortcutRegistrationError = "Could not register this shortcut. It may already be in use."
        } else {
            appState.shortcutRegistrationError = nil
        }
    }

    private func installGlobalHotKeyHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerProcPtr = { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID(signature: 0, id: 0)
            let result = GetEventParameter(
                event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            guard result == noErr, hotKeyID.signature == OSType(0x4B4D414E), hotKeyID.id == 1 else {
                return noErr
            }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { [weak delegate] in
                delegate?.togglePanel()
            }
            return noErr
        }
        let status = InstallEventHandler(
            GetApplicationEventTarget(), callback, 1, &eventType,
            UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
            &globalHotKeyHandler
        )
        if status != noErr {
            appState.shortcutRegistrationError = "Could not install the global shortcut handler."
        }
    }

    private func unregisterGlobalHotkey() {
        if let globalHotKey {
            UnregisterEventHotKey(globalHotKey)
            self.globalHotKey = nil
        }
    }

    /// Attempts to register a candidate shortcut without committing it.
    /// Restores the previous registration on failure. Returns success.
    func tryRegisterShortcut(_ candidate: HotkeyPreference) -> Bool {
        let previous = appState.toggleShortcut
        unregisterGlobalHotkey()
        let savedRaw = globalHotKey
        globalHotKey = nil
        appState.toggleShortcut = candidate
        configureGlobalHotkey()
        if globalHotKey != nil {
            return true
        }
        // Registration failed: restore the previous working shortcut.
        appState.toggleShortcut = previous
        configureGlobalHotkey()
        if globalHotKey == nil { globalHotKey = savedRaw }
        return false
    }

    private func observeShortcutChanges() {
        appState.$toggleShortcut
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                self?.configureGlobalHotkey()
            }
            .store(in: &cancellables)
    }

    // MARK: - Item quick-copy shortcuts (⌘1–⌘9)

    private func configureLocalShortcuts() {
        removeLocalShortcuts()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  self.panel?.isVisible == true,
                  self.appState.isUnlocked else { return event }

            // The open/close hotkey must win over editor/settings/quick-copy
            // guards so a focused panel can always be dismissed.
            if self.appState.toggleShortcut.matches(event) {
                if self.appState.showingEditor || self.appState.showingSettings
                    || self.appState.showingImportPreview || self.appState.showingRecoveryPhrase {
                    // Dismiss the active KeyMan presentation, then hide the panel.
                    self.appState.showingEditor = false
                    self.appState.showingSettings = false
                    self.appState.showingImportPreview = false
                    self.appState.showingRecoveryPhrase = false
                }
                self.performToggle()
                return nil
            }

            if QuickCopyModifiers.matches(event), event.keyCode == 7,
               KeyManMenuSupport.performSecureTextCut(
                responder: self.activeFirstResponder,
                clearAfter: self.appState.vault.settings.clipboardClearSeconds
               ) {
                return nil
            }

            let listEnabled = !self.appState.showingEditor
                && !self.appState.showingSettings
                && !self.appState.showingImportPreview
                && !self.appState.showingRecoveryPhrase
                && NSApp.modalWindow == nil
            if let index = KeyManMenuSupport.quickCopyIndex(
                event: event,
                listEnabled: listEnabled,
                responder: self.activeFirstResponder
            ) {
                let items = self.appState.filteredItems
                guard index < items.count else { return nil }
                self.appState.copyItemContent(for: items[index])
                return nil
            }
            return event
        }
    }

    private func removeLocalShortcuts() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        removeLocalShortcuts()
        savePanelOrigin()
    }

    func windowDidMove(_ notification: Notification) {
        // Debounce save
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(saveOriginDebounced), object: nil)
        perform(#selector(saveOriginDebounced), with: nil, afterDelay: 0.5)
    }

    @objc private func saveOriginDebounced() {
        savePanelOrigin()
    }
}
