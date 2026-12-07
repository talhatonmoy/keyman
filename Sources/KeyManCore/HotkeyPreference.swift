#if canImport(AppKit) && canImport(Security)
import AppKit
import Foundation

/// User-configured global open/close shortcut. Lives in KeyManCore so the
/// pure matching logic can be unit-tested.
public struct HotkeyPreference: Codable, Equatable {
    public static let storageKey = "toggleShortcut"
    public static let `default` = HotkeyPreference(
        keyCode: 40,
        modifiersRawValue: NSEvent.ModifierFlags([.command, .shift]).rawValue,
        display: "⌘⇧K"
    )

    public var keyCode: UInt16
    public var modifiersRawValue: UInt
    public var display: String

    public init(keyCode: UInt16, modifiersRawValue: UInt, display: String) {
        self.keyCode = keyCode
        self.modifiersRawValue = modifiersRawValue
        self.display = display
    }

    public var modifierFlags: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiersRawValue).intersection(.deviceIndependentFlagsMask)
    }

    /// Normalizes modifiers for matching: Caps Lock and function keys are
    /// ignored; only Command/Shift/Option/Control participate.
    public static func normalizedModifiers(_ flags: NSEvent.ModifierFlags) -> NSEvent.ModifierFlags {
        var relevant: NSEvent.ModifierFlags = []
        if flags.contains(.command) { relevant.insert(.command) }
        if flags.contains(.shift) { relevant.insert(.shift) }
        if flags.contains(.option) { relevant.insert(.option) }
        if flags.contains(.control) { relevant.insert(.control) }
        return relevant
    }

    /// Pure matching used by both global registration and local delivery.
    public static func matches(event: NSEvent, keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        event.keyCode == keyCode
            && normalizedModifiers(event.modifierFlags) == normalizedModifiers(modifiers)
    }

    public func matches(_ event: NSEvent) -> Bool {
        Self.matches(event: event, keyCode: keyCode, modifiers: modifierFlags)
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    public static func load() -> HotkeyPreference {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let shortcut = try? JSONDecoder().decode(HotkeyPreference.self, from: data) else {
            return .default
        }
        return shortcut
    }
}

#endif
