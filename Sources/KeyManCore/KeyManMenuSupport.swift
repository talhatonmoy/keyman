#if canImport(AppKit) && canImport(Security)
import AppKit
import Foundation

/// Standard menu items dispatched by AppKit to the focused responder. Targets
/// intentionally stay nil so copy/paste follows the actual active field/editor.
public struct EditMenuItem: Equatable {
    public let title: String
    public let keyEquivalent: String
    public let selector: Selector

    public init(title: String, keyEquivalent: String, selector: Selector) {
        self.title = title
        self.keyEquivalent = keyEquivalent
        self.selector = selector
    }
}

public enum KeyManMenuSupport {
    public static let standardEditItems: [EditMenuItem] = [
        EditMenuItem(title: "Undo", keyEquivalent: "z", selector: #selector(UndoManager.undo)),
        EditMenuItem(title: "Redo", keyEquivalent: "Z", selector: #selector(UndoManager.redo)),
        EditMenuItem(title: "Cut", keyEquivalent: "x", selector: Selector("cut:")),
        EditMenuItem(title: "Copy", keyEquivalent: "c", selector: Selector("copy:")),
        EditMenuItem(title: "Paste", keyEquivalent: "v", selector: Selector("paste:")),
        EditMenuItem(title: "Select All", keyEquivalent: "a", selector: Selector("selectAll:"))
    ]

    /// The current first responder determines whether Command-number shortcuts
    /// may act on list credentials, without overriding active text editing.
    public static func isTextEditingResponder(_ responder: NSResponder?) -> Bool {
        if responder is NSTextView { return true }
        if let field = responder as? NSTextField, field.currentEditor() != nil { return true }
        return false
    }

    private static let itemKeyCodes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    /// macOS secure text fields support selection/Copy but may reject ordinary
    /// responder-chain Cut. Perform only that explicit secure-editor operation;
    /// all normal text editing remains handled by standard AppKit routing.
    public static func performSecureTextCut(responder: NSResponder?, clearAfter: Int) -> Bool {
        let editor: NSTextView?
        if let field = responder as? NSSecureTextField {
            editor = field.currentEditor() as? NSTextView
        } else if let view = responder as? NSTextView, view.delegate is NSSecureTextField {
            editor = view
        } else {
            editor = nil
        }
        guard let editor, editor.isEditable else { return false }
        let range = editor.selectedRange()
        guard range.location != NSNotFound, range.length > 0,
              range.location + range.length <= editor.string.utf16.count else { return true }
        let text = (editor.string as NSString).substring(with: range)
        ClipboardManager.shared.copy(text, clearAfter: clearAfter)
        editor.textStorage?.replaceCharacters(in: range, with: "")
        return true
    }

    /// Pure routing for ⌘1–⌘9. Returns a zero-based list index only when the
    /// list—and not another sheet or an active text input—owns the shortcut.
    public static func quickCopyIndex(event: NSEvent, listEnabled: Bool,
                                      responder: NSResponder?) -> Int? {
        guard listEnabled, !isTextEditingResponder(responder),
              QuickCopyModifiers.matches(event) else { return nil }
        return itemKeyCodes.firstIndex(of: event.keyCode)
    }
}

/// Explicitly ignores Caps Lock while rejecting extra command modifiers.
public enum QuickCopyModifiers {
    public static func matches(_ event: NSEvent) -> Bool {
        let flags = HotkeyPreference.normalizedModifiers(event.modifierFlags)
        return flags == [.command]
    }
}

#endif
