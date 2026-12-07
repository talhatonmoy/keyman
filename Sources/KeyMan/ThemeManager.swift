import KeyManCore
import SwiftUI

/// Observable theme manager that drives the color scheme across all views.
@MainActor
public final class ThemeManager: ObservableObject {
    @Published public var mode: ThemeMode = .system {
        didSet { effective = resolve() }
    }
    @Published public var effective: ColorScheme?

    public init() {
        effective = resolve()
    }

    private func resolve() -> ColorScheme? {
        switch mode {
        case .system: return nil  // let @Environment(\.colorScheme) handle it
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Semantic Color Tokens
// Dark: deep charcoal-navy with vibrant teal accent
// Light: warm off-white with deep teal accent

extension Color {
    static func themeBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.055, green: 0.063, blue: 0.082)   // deep charcoal-navy
            : Color(red: 0.965, green: 0.972, blue: 0.980)   // warm off-white
    }
    static func themeSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.086, green: 0.098, blue: 0.122)   // elevated card bg
            : Color(white: 1.0)                                // pure white cards
    }
    static func themeElevated(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.118, green: 0.133, blue: 0.165)   // tooltip / overlay bg
            : Color(red: 0.945, green: 0.953, blue: 0.965)   // subtle gray
    }
    static func themeBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.09)
    }
    static func themePrimary(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.18, green: 0.80, blue: 0.65)      // vibrant teal-mint
            : Color(red: 0.05, green: 0.58, blue: 0.45)      // deep teal
    }
    static func themeSecondary(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.40, green: 0.58, blue: 1.00)      // bright periwinkle
            : Color(red: 0.22, green: 0.40, blue: 0.85)      // strong blue
    }
    static func themeText(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.93, green: 0.95, blue: 0.98)      // cool white
            : Color(red: 0.08, green: 0.10, blue: 0.15)      // near-black
    }
    static func themeMuted(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.55, green: 0.60, blue: 0.70)      // cool gray
            : Color(red: 0.40, green: 0.44, blue: 0.52)      // medium gray
    }
    static func themeDanger(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 1.00, green: 0.38, blue: 0.38)      // bright coral-red
            : Color(red: 0.82, green: 0.22, blue: 0.22)      // deep red
    }
    static func themeWarning(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 1.00, green: 0.80, blue: 0.25)      // warm amber
            : Color(red: 0.75, green: 0.55, blue: 0.00)      // dark amber
    }
}
