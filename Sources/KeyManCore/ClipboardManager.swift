#if canImport(AppKit) && canImport(Security)
import AppKit
import Foundation

public final class ClipboardManager {
    public static let shared = ClipboardManager()
    private var timer: Timer?
    private var lastCopied: String?

    /// Copy `value` to the pasteboard.
    /// - When `isSecret` is true (default), any prior clear timer is invalidated and,
    ///   if `seconds > 0`, a new clear timer is armed. Use this for secrets.
    /// - When `isSecret` is false, the pasteboard is set but any already-armed secret
    ///   clear timer is left untouched (non-secret copies never cancel a pending
    ///   secret clear) and no new timer is armed.
    public func copy(_ value: String, clearAfter seconds: Int, isSecret: Bool = true) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)

        guard isSecret else { return }

        lastCopied = value
        timer?.invalidate()

        guard seconds > 0 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(seconds), repeats: false) { [weak self] _ in
            guard let self, let lastCopied else { return }
            if NSPasteboard.general.string(forType: .string) == lastCopied {
                NSPasteboard.general.clearContents()
            }
            self.lastCopied = nil
        }
    }
}

#endif
