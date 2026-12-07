#if DEBUG
import AppKit
import KeyManCore
import Foundation

/// Opt-in local fixture for UI testing. It requires an explicit isolated
/// KEYMAN_APP_SUPPORT directory and can never operate on a production vault.
enum DebugFixture {
    @MainActor
    static func bootstrapIfNeeded(appState: AppState) {
        let environment = ProcessInfo.processInfo.environment
        guard environment["KEYMAN_UI_FIXTURES"] == "1",
              let support = environment["KEYMAN_APP_SUPPORT"], !support.isEmpty else { return }
        let store = appState.store
        if !store.hasVault {
            let now = Date()
            var payload = VaultPayload.empty()
            payload.items = [
                CredentialItem(
                    id: UUID(), kind: CredentialKind.apiKey.rawValue,
                    title: "OpenAI", account: "", notes: "Production inference keys",
                    tags: ["ai", "production"],
                    baseURL: "https://api.openai.com/v1", models: ["gpt-4o", "o3"],
                    apiKeys: [
                        APIKeyEntry(id: UUID(), reference: "Production", secret: "sk-FIXTURE-DO-NOT-USE-PRODUCTION"),
                        APIKeyEntry(id: UUID(), reference: nil, secret: "sk-FIXTURE-DO-NOT-USE-BACKUP")
                    ],
                    secretID: UUID().uuidString, createdAt: now, updatedAt: now
                ),
                CredentialItem(
                    id: UUID(), kind: CredentialKind.apiKey.rawValue,
                    title: "Legacy fixture", account: "", notes: "Storage-only legacy fixture",
                    tags: ["legacy"], baseURL: "https://legacy.invalid/v1",
                    models: ["legacy-model"],
                    secret: "sk-FIXTURE-LEGACY-NEVER-DISPLAY",
                    secretID: UUID().uuidString, createdAt: now, updatedAt: now
                ),
                CredentialItem(
                    id: UUID(), kind: CredentialKind.apiKey.rawValue,
                    title: "Local gateway", account: "", notes: "", tags: [],
                    baseURL: "", models: ["model-requiring-configuration"],
                    apiKeys: [], secretID: UUID().uuidString, createdAt: now, updatedAt: now
                ),
                CredentialItem(
                    id: UUID(), kind: CredentialKind.note.rawValue,
                    title: "Editor verification note", account: "",
                    notes: "Select this text to verify Copy and Paste keyboard shortcuts.",
                    tags: ["testing"], secretID: UUID().uuidString,
                    createdAt: now, updatedAt: now
                ),
                CredentialItem(
                    id: UUID(), kind: CredentialKind.password.rawValue,
                    title: "Password fixture", account: "test@example.test",
                    notes: "Explicit reveal remains for password credentials.",
                    baseURL: "https://example.test", secret: "fixture-password", secretID: UUID().uuidString,
                    createdAt: now, updatedAt: now
                )
            ]
            try? store.create(masterPassword: "fixture-only-password")
            try? store.replacePayload(payload)
        }
        if let payload = store.payload {
            appState.vault = payload
            appState.isUnlocked = true
            appState.needsSetup = false
        }
    }

    static func captureWhenReady(window: NSWindow, name: String, delay: TimeInterval = 0.5) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            capture(window: window, name: name)
        }
    }

    static func capture(window: NSWindow, name: String) {
        guard ProcessInfo.processInfo.environment["KEYMAN_UI_FIXTURES"] == "1",
              let directory = fixtureOutputDirectory() else { return }
        let root = AXUIElementCreateApplication(getpid())
        let report = accessibilityTree(root)
        try? report.write(to: directory.appendingPathComponent("\(name)-accessibility.txt"),
                          atomically: true, encoding: .utf8)
        if let view = window.contentView {
            view.layoutSubtreeIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                if let data = bitmap.representation(using: .png, properties: [:]) {
                    try? data.write(to: directory.appendingPathComponent("\(name).png"))
                }
            }
        }
    }

    private static func fixtureOutputDirectory() -> URL? {
        guard let env = ProcessInfo.processInfo.environment["KEYMAN_UI_FIXTURES"],
              env == "1",
              let path = ProcessInfo.processInfo.environment["KEYMAN_APP_SUPPORT"], !path.isEmpty else {
            return nil
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("KeyMan")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func accessibilityTree(_ element: AXUIElement, depth: Int = 0) -> String {
        let indent = String(repeating: "  ", count: depth)
        let role = attribute(element, name: kAXRoleAttribute) ?? "none"
        let label = attribute(element, name: kAXDescriptionAttribute)
            ?? attribute(element, name: kAXTitleAttribute) ?? "none"
        let value = attribute(element, name: kAXValueAttribute) ?? "none"
        var lines = ["\(indent)role=\(role) label=\(label) value=\(value)"]
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success,
              let childElements = children as? [AXUIElement] else {
            return lines.joined(separator: "\n")
        }
        if let childElements = children as? [AXUIElement] {
            for child in childElements.filter({ depth > 0 || attribute($0, name: kAXRoleAttribute) == "AXWindow" }) {
                lines.append(accessibilityTree(child, depth: depth + 1))
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func attribute(_ element: AXUIElement, name: String) -> String? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success,
              let value = result else { return nil }
        if CFGetTypeID(value) == CFStringGetTypeID() {
            return value as! String
        }
        if CFGetTypeID(value) == AXValueGetTypeID() {
            return "\(value)"
        }
        return nil
    }
}
#endif
