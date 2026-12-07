import AppKit
import KeyManCore
import SwiftUI

private enum CredentialEditorField: Hashable {
    case name
}

// MARK: - Design Tokens

enum KM {
    // Spacing scale (8pt grid)
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24

    // Corner radii
    static let radiusSm: CGFloat = 6
    static let radiusMd: CGFloat = 10
    static let radiusLg: CGFloat = 14

    // Typography
    static func title(_ cs: ColorScheme = .dark) -> Font {
        .system(size: 24, weight: .bold, design: .default)
    }
    static func heading(_ cs: ColorScheme = .dark) -> Font {
        .system(size: 17, weight: .semibold, design: .default)
    }
    static func body(_ cs: ColorScheme = .dark) -> Font {
        .system(size: 13, weight: .regular, design: .default)
    }
    static func caption(_ cs: ColorScheme = .dark) -> Font {
        .caption
    }
    static var detailValue: Font { .callout }
    static var sectionTitle: Font { .caption.weight(.semibold) }
    static var detailSupporting: Font { .callout }
    static var detailMono: Font { .system(.callout, design: .monospaced) }
    static func mono(_ size: CGFloat = 12) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}

// MARK: - Theme tokens

enum KeyManTheme {
    static func background(_ cs: ColorScheme = .dark) -> Color { Color.themeBackground(for: cs) }
    static func surface(_ cs: ColorScheme = .dark) -> Color { Color.themeSurface(for: cs) }
    static func elevated(_ cs: ColorScheme = .dark) -> Color { Color.themeElevated(for: cs) }
    static func border(_ cs: ColorScheme = .dark) -> Color { Color.themeBorder(for: cs) }
    static func primary(_ cs: ColorScheme = .dark) -> Color { Color.themePrimary(for: cs) }
    static func secondary(_ cs: ColorScheme = .dark) -> Color { Color.themeSecondary(for: cs) }
    static func text(_ cs: ColorScheme = .dark) -> Color { Color.themeText(for: cs) }
    static func muted(_ cs: ColorScheme = .dark) -> Color { Color.themeMuted(for: cs) }
    static func danger(_ cs: ColorScheme = .dark) -> Color { Color.themeDanger(for: cs) }
    static func warning(_ cs: ColorScheme = .dark) -> Color { Color.themeWarning(for: cs) }

    /// Subtle tint for card backgrounds on hover
    static func hoverTint(_ cs: ColorScheme = .dark) -> Color {
        cs == .dark ? .white.opacity(0.025) : .black.opacity(0.018)
    }

    /// Card shadow
    static func shadow(_ cs: ColorScheme = .dark) -> Color {
        cs == .dark ? .black.opacity(0.3) : .black.opacity(0.08)
    }
}

// MARK: - Reusable Card Modifier

struct CardStyle: ViewModifier {
    @Environment(\.colorScheme) private var cs

    func body(content: Content) -> some View {
        content
            .background(KeyManTheme.surface(cs))
            .clipShape(RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous)
                    .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
            )
            .shadow(color: KeyManTheme.shadow(cs), radius: 4, y: 2)
    }
}

extension View {
    func cardStyle() -> some View { modifier(CardStyle()) }
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.colorScheme) private var cs

    var body: some View {
        Group {
            if app.needsSetup {
                SetupView()
            } else if !app.isUnlocked {
                UnlockView()
            } else {
                MainVaultView()
            }
        }
        .frame(width: CGFloat(KeyManPopoverSize.width), height: CGFloat(KeyManPopoverSize.height))
        .background(KeyManTheme.background(cs))
        .preferredColorScheme(themeManager.mode == .system ? nil : themeManager.effective)
        .overlay {
            if app.isWorking {
                BusyOverlay(message: app.workingMessage ?? "Working…")
            }
        }
        .onAppear {
            app.tryAutoUnlockOnAppear()
        }
        .animation(.easeInOut(duration: 0.2), value: app.isUnlocked)
        .animation(.easeInOut(duration: 0.2), value: app.needsSetup)
    }
}

// MARK: - Password Strength

struct PasswordStrengthBar: View {
    @Environment(\.colorScheme) private var cs
    let password: String

    private var strength: PasswordStrength {
        PasswordStrength.evaluate(password)
    }
    private var color: Color {
        switch strength {
        case .weak: return KeyManTheme.danger(cs)
        case .medium: return KeyManTheme.warning(cs)
        case .strong: return KeyManTheme.primary(cs)
        }
    }
    private var widthFraction: CGFloat {
        switch strength {
        case .weak: return 0.33
        case .medium: return 0.66
        case .strong: return 1.0
        }
    }

    var body: some View {
        if password.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: KM.sm) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.gray.opacity(0.15))
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(color)
                            .frame(width: geo.size.width * widthFraction)
                            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: strength)
                    }
                }
                .frame(height: 5)
                Text(strength.label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(color)
            }
        }
    }
}

// MARK: - Setup

struct SetupView: View {
    @Environment(\.colorScheme) private var cs
    @EnvironmentObject var app: AppState
    @State private var password = ""
    @State private var confirmPassword = ""

    var body: some View {
        VStack(alignment: .leading, spacing: KM.xl) {
            AppBrandHeader(subtitle: "Create your encrypted local vault.")

            VStack(spacing: KM.md) {
                StyledSecureField("Master password", text: $password)
                PasswordStrengthBar(password: password)
                StyledSecureField("Confirm password", text: $confirmPassword)
            }

            if let error = validationError ?? app.errorMessage {
                ErrorLabel(text: error)
            }

            Spacer()

            HStack(spacing: KM.md) {
                Button("Quit") { app.quit() }
                    .buttonStyle(.plain)
                    .foregroundStyle(KeyManTheme.muted(cs))
                Button("Import Backup") { app.importBackup() }
                    .buttonStyle(.plain)
                    .foregroundStyle(KeyManTheme.secondary(cs))
                Spacer()
                Button("Create Vault") {
                    app.createVault(masterPassword: password)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(validationError != nil)
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(KM.xxl)
        .foregroundStyle(KeyManTheme.text(cs))
        .background(KeyManTheme.background(cs))
        .disabled(app.isWorking)
        .sheet(isPresented: $app.showingRecoveryPhrase) {
            RecoveryPhraseView()
                .environmentObject(app)
        }
    }

    private var validationError: String? {
        if password.isEmpty && confirmPassword.isEmpty { return nil }
        if password.count < 8 { return "Use at least 8 characters." }
        if password != confirmPassword { return "Passwords do not match." }
        return nil
    }
}

// MARK: - Recovery Phrase

struct RecoveryPhraseView: View {
    @Environment(\.colorScheme) private var cs
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: KM.xl) {
            HStack(spacing: KM.md) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(KeyManTheme.warning(cs))
                Text("Recovery Phrase")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(KeyManTheme.text(cs))
            }

            Text("Write down these 12 words in order. You can use them to recover your vault if you forget the master password. This phrase will NOT be shown again.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(KeyManTheme.muted(cs))
                .lineSpacing(3)

            if let words = app.recoveryPhrase {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: KM.sm) {
                    ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                        HStack(spacing: KM.xs) {
                            Text("\(i + 1)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(KeyManTheme.primary(cs))
                                .frame(width: 16)
                            Text(word)
                                .font(KM.mono(13))
                                .foregroundStyle(KeyManTheme.text(cs))
                        }
                        .padding(.horizontal, KM.sm)
                        .frame(height: 32)
                        .frame(maxWidth: .infinity)
                        .background(KeyManTheme.surface(cs))
                        .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                                .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
                        )
                    }
                }
            }

            HStack(spacing: KM.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(KeyManTheme.warning(cs))
                Text("Without a recovery phrase, a lost master password means permanent data loss.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KeyManTheme.warning(cs))
            }

            HStack {
                Spacer()
                Button("I've Saved My Recovery Phrase") {
                    app.dismissRecoveryPhrase()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(KM.xxl)
        .frame(width: 480, height: 440)
        .background(KeyManTheme.background(cs))
    }
}

// MARK: - Unlock

struct UnlockView: View {
    @Environment(\.colorScheme) private var cs
    @EnvironmentObject var app: AppState
    @State private var password = ""
    @State private var recoveryWords = ""
    @State private var isRecovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: KM.xl) {
            AppBrandHeader(subtitle: "Unlock your encrypted local vault.")

            if isRecovering {
                VStack(spacing: KM.md) {
                    StyledTextField(placeholder: "Enter 12 recovery words separated by spaces", text: $recoveryWords)
                    HStack {
                        Button("Back to Password") { isRecovering = false }
                            .buttonStyle(.plain)
                            .foregroundStyle(KeyManTheme.muted(cs))
                        Spacer()
                        Button("Recover") {
                            let words = recoveryWords
                                .split(separator: " ")
                                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                                .filter { !$0.isEmpty }
                            guard words.count == 12 else {
                                app.errorMessage = "Enter exactly 12 words."
                                return
                            }
                            app.unlockWithRecoveryPhrase(words)
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(recoveryWords.trimmingCharacters(in: .whitespaces).isEmpty)
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
            } else {
                VStack(spacing: KM.md) {
                    StyledSecureField("Master password", text: $password)
                        .onSubmit { app.unlock(masterPassword: password) }
                    PasswordStrengthBar(password: password)

                    Button("Recover from seed phrase") {
                        isRecovering = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(KeyManTheme.secondary(cs))
                    .font(.system(size: 12, weight: .medium))
                }
            }

            if let error = app.errorMessage {
                ErrorLabel(text: error)
            }

            Spacer()

            if !isRecovering {
                HStack {
                    Button("Quit") { app.quit() }
                        .buttonStyle(.plain)
                        .foregroundStyle(KeyManTheme.muted(cs))
                    Spacer()
                    Button("Unlock") { app.unlock(masterPassword: password) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(password.isEmpty)
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        .padding(KM.xxl)
        .foregroundStyle(KeyManTheme.text(cs))
        .background(KeyManTheme.background(cs))
        .disabled(app.isWorking)
    }
}

// MARK: - Main Vault

struct MainVaultView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var cs
    @State private var expandedAPIKeyID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header
            content
            footer
        }
        .background(KeyManTheme.background(cs))
        .disabled(app.isWorking)
        .sheet(isPresented: $app.showingEditor) {
            CredentialEditorView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.showingSettings) {
            SettingsNavView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.showingImportPreview) {
            ImportPreviewView()
                .environmentObject(app)
        }
        .sheet(isPresented: $app.showingRecoveryPhrase) {
            RecoveryPhraseView()
                .environmentObject(app)
        }
        .onChange(of: app.isUnlocked) { unlocked in
            if !unlocked { expandedAPIKeyID = nil }
        }
        .onAppear { app.resetAutoLock() }
    }

    private var header: some View {
        VStack(spacing: KM.md) {
            // Title bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("KeyMan")
                        .font(KM.title(cs))
                        .foregroundStyle(KeyManTheme.text(cs))
                        Text("Keys, passwords & notes, one tap away")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KeyManTheme.muted(cs))
                }
                Spacer()
                HStack(spacing: KM.xs) {
                    IconButton(icon: "gearshape", help: "Settings") { app.showingSettings = true }
                    IconButton(icon: "lock.fill", help: "Lock vault") { app.lock() }
                }
            }

            // Search + Sort
            HStack(spacing: KM.sm) {
                HStack(spacing: KM.sm) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KeyManTheme.muted(cs))
                    TextField("Search credentials…", text: $app.searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(KeyManTheme.text(cs))
                        .onChange(of: app.searchText) { _ in app.resetAutoLock() }
                    if !app.searchText.isEmpty {
                        Button {
                            app.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(KeyManTheme.muted(cs))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, KM.md)
                .frame(height: 36)
                .background(KeyManTheme.surface(cs))
                .clipShape(RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous)
                        .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
                )

                // Sort
                let currentSort = app.vault.settings.sortOrder
                Menu {
                    ForEach(KeyManSortOrder.allCases, id: \.self) { order in
                        Button {
                            app.setKeyManSortOrder(order)
                        } label: {
                            HStack {
                                Text(order.label)
                                if order == currentSort {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(currentSort.label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KeyManTheme.muted(cs))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KeyManTheme.muted(cs))
                    }
                    .padding(.horizontal, KM.md)
                    .frame(height: 36)
                    .background(KeyManTheme.surface(cs))
                    .clipShape(RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous)
                            .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
            }

            categoryRow
            tagRow
        }
        .padding(.horizontal, KM.xl)
        .padding(.top, KM.xl)
        .padding(.bottom, KM.md)
    }

    private var categoryRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KM.sm) {
                CategoryChip(label: "All", count: app.vault.items.count,
                             isSelected: app.selectedKind == nil, accent: KeyManTheme.text(cs)) {
                    app.selectCategory(nil)
                }
                ForEach(app.displayCategories, id: \.self) { cat in
                    CategoryChip(
                        label: cat, count: app.itemCount(for: cat),
                        isSelected: app.selectedKind == cat,
                        accent: cat == CredentialKind.apiKey.rawValue ? KeyManTheme.primary(cs)
                                : cat == CredentialKind.password.rawValue ? KeyManTheme.secondary(cs)
                                : cat == CredentialKind.note.rawValue ? KeyManTheme.warning(cs)
                                : KeyManTheme.muted(cs)
                    ) { app.selectCategory(cat) }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private var tagRow: some View {
        if !app.allTags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(app.allTags, id: \.self) { tag in
                        TagChip(
                            label: tag,
                            isSelected: app.activeTagFilter == tag
                        ) {
                            if app.activeTagFilter == tag {
                                app.activeTagFilter = nil
                            } else {
                                app.activeTagFilter = tag
                            }
                        }
                    }
                }
                .padding(.horizontal, 2)
            }
        }
    }

    private var content: some View {
        let items = app.filteredItems
        return Group {
            if items.isEmpty {
                EmptyStateView(
                    icon: app.searchText.isEmpty ? "key.horizontal" : "magnifyingglass",
                    title: app.searchText.isEmpty ? "No items yet" : "No matches found",
                    subtitle: app.searchText.isEmpty
                        ? "Add your first key, password, or note using the button below."
                        : "Try a different search term or category."
                )
            } else {
                ScrollView {
                    ScrollViewReader { proxy in
                        LazyVStack(spacing: KM.sm) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { _, item in
                                CredentialRow(
                                    item: item,
                                    isExpanded: expandedAPIKeyID == item.id,
                                    onToggleExpanded: { toggleExpandedAPIKey(item) }
                                )
                                    .environmentObject(app)
                            }
                        }
                        .padding(.horizontal, KM.xl)
                        .padding(.vertical, KM.sm)
                    }
                }
                .scrollIndicators(.automatic)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: KM.md) {
            if let message = app.statusMessage {
                HStack(spacing: KM.xs) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(KeyManTheme.primary(cs))
                    Text(message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KeyManTheme.muted(cs))
                        .lineLimit(1)
                }
            } else if let error = app.errorMessage {
                HStack(spacing: KM.xs) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(KeyManTheme.danger(cs))
                    Text(error)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KeyManTheme.danger(cs))
                        .lineLimit(1)
                }
            } else if app.isWorking, let msg = app.workingMessage {
                HStack(spacing: KM.xs) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(msg)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KeyManTheme.muted(cs))
                        .lineLimit(1)
                }
            }
            Spacer()
            Button {
                app.beginEditor(for: nil, defaultKind: app.selectedKind)
            } label: {
                Label("Add Item", systemImage: "plus")
            }
            .keyboardShortcut("n", modifiers: [.command])
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, KM.xl)
        .padding(.vertical, KM.lg)
    }

    private func toggleExpandedAPIKey(_ item: CredentialItem) {
        // Public details never load secret material.
        if expandedAPIKeyID == item.id {
            expandedAPIKeyID = nil
        } else {
            expandedAPIKeyID = item.id
        }
    }
}

// MARK: - Category Chip

struct CategoryChip: View {
    @Environment(\.colorScheme) private var cs
    let label: String
    let count: Int
    let isSelected: Bool
    let accent: Color
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? KeyManTheme.background(cs) : KeyManTheme.text(cs))
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(isSelected ? KeyManTheme.background(cs).opacity(0.7) : KeyManTheme.muted(cs))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule()
                            .fill(isSelected ? KeyManTheme.background(cs).opacity(0.15) : KeyManTheme.muted(cs).opacity(0.12))
                    )
            }
            .padding(.horizontal, KM.md)
            .frame(height: 32)
            .background(isSelected ? accent : (isHovered ? KeyManTheme.hoverTint(cs) : KeyManTheme.surface(cs)))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? accent.opacity(0.6) : KeyManTheme.border(cs), lineWidth: 1)
            )
            .shadow(color: isSelected ? accent.opacity(0.2) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Tag Chip

struct TagChip: View {
    @Environment(\.colorScheme) private var cs
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("#\(label)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isSelected ? KeyManTheme.background(cs) : KeyManTheme.secondary(cs))
                .padding(.horizontal, KM.sm)
                .frame(height: 22)
                .background(isSelected ? KeyManTheme.secondary(cs) : KeyManTheme.secondary(cs).opacity(0.12))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? KeyManTheme.secondary(cs) : KeyManTheme.secondary(cs).opacity(0.25), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Empty State

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    @Environment(\.colorScheme) private var cs

    var body: some View {
        VStack(spacing: KM.md) {
            Image(systemName: icon)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(KeyManTheme.muted(cs).opacity(0.5))
            Text(title)
                .font(KM.heading(cs))
                .foregroundStyle(KeyManTheme.text(cs))
            Text(subtitle)
                .font(KM.body(cs))
                .foregroundStyle(KeyManTheme.muted(cs))
                .multilineTextAlignment(.center)
            if title == "No items yet" {
                Text("Press ⌘N to add your first item.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KeyManTheme.muted(cs).opacity(0.7))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Overlay / Brand

struct BusyOverlay: View {
    @Environment(\.colorScheme) private var cs
    let message: String
    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
            VStack(spacing: KM.md) {
                ProgressView()
                    .controlSize(.large)
                    .tint(KeyManTheme.primary(cs))
                Text(message)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KeyManTheme.text(cs))
                    .multilineTextAlignment(.center)
            }
            .padding(KM.xl)
            .frame(width: 240)
            .background(KeyManTheme.elevated(cs))
            .clipShape(RoundedRectangle(cornerRadius: KM.radiusLg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KM.radiusLg, style: .continuous)
                    .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        }
    }
}

struct AppBrandHeader: View {
    @Environment(\.colorScheme) private var cs
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: KM.sm) {
            HStack(spacing: KM.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [KeyManTheme.primary(cs), KeyManTheme.primary(cs).opacity(0.7)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 40, height: 40)
                    Image(systemName: "key.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }
                .shadow(color: KeyManTheme.primary(cs).opacity(0.3), radius: 8, y: 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text("KeyMan")
                        .font(.system(size: 26, weight: .bold, design: .default))
                        .foregroundStyle(KeyManTheme.text(cs))
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KeyManTheme.muted(cs))
                }
            }
        }
    }
}

// MARK: - Styled Fields

struct StyledTextField: View {
    let placeholder: String
    @Binding var text: String
    var isMono: Bool = false
    @Environment(\.colorScheme) private var cs

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(isMono ? KM.mono(13) : .system(size: 13))
            .padding(.horizontal, KM.md)
            .frame(height: 36)
            .background(KeyManTheme.surface(cs))
            .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                    .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
            )
    }
}

struct StyledSecureField: View {
    let placeholder: String
    @Binding var text: String
    @Environment(\.colorScheme) private var cs

    init(_ placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
    }

    var body: some View {
        SecureField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, KM.md)
            .frame(height: 36)
            .background(KeyManTheme.surface(cs))
            .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                    .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
            )
    }
}

struct ErrorLabel: View {
    let text: String
    @Environment(\.colorScheme) private var cs
    var body: some View {
        HStack(spacing: KM.xs) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(KeyManTheme.danger(cs))
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(KeyManTheme.danger(cs))
        }
        .padding(.horizontal, KM.md)
        .padding(.vertical, KM.sm)
        .background(KeyManTheme.danger(cs).opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
    }
}

// MARK: - Icon Button

struct IconButton: View {
    let icon: String
    let help: String
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.colorScheme) private var cs

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(KeyManTheme.muted(cs))
                .frame(width: 36, height: 36)
                .background(isHovered ? KeyManTheme.hoverTint(cs) : .clear)
                .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Credential Row

struct CredentialRow: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var cs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: CredentialItem
    let isExpanded: Bool
    let onToggleExpanded: () -> Void
    private var details: CredentialPublicDetails { CredentialPublicDetails(item: item) }
    private var revealedNonAPISecret: String? {
        guard !isAPIKey, !isNote else { return nil }
        return app.revealedSecrets[item.id]
    }
    private var isAPIKey: Bool { details.isAPIKey }
    private var isNote: Bool { details.kind == CredentialKind.note.rawValue }
    @State private var isHovered = false

    @ViewBuilder
    private func breachBadge(_ status: BreachStatus) -> some View {
        switch status {
        case .safe:
            Image(systemName: "shield.checkered")
                .font(.system(size: 10))
                .foregroundStyle(KeyManTheme.primary(cs))
                .help("Password not found in known breaches")
        case .breached(let count):
            HStack(spacing: 2) {
                Image(systemName: "exclamationmark.shield")
                    .font(.system(size: 10))
                    .foregroundStyle(KeyManTheme.danger(cs))
                Text("\(count)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(KeyManTheme.danger(cs))
            }
            .help("Password found in \(count) data breach(es)")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
            if isExpanded {
                CredentialPublicDetailsView(details: details)
            }
        }
        .padding(KM.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isHovered ? KeyManTheme.hoverTint(cs) : KeyManTheme.surface(cs))
        .clipShape(RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous)
                .strokeBorder(isExpanded ? KeyManTheme.primary(cs).opacity(0.22) : KeyManTheme.border(cs), lineWidth: 1)
        )
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isExpanded)
    }

    private var summary: some View {
        HStack(alignment: .top, spacing: KM.md) {
            Button {
                app.toggleFavorite(for: item)
            } label: {
                Image(systemName: item.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 12))
                    .foregroundStyle(item.isFavorite ? KeyManTheme.warning(cs) : KeyManTheme.muted(cs))
                    .frame(width: 32, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(item.isFavorite ? "Remove from favorites" : "Add to favorites")
            .accessibilityLabel(item.isFavorite ? "Remove from favorites" : "Add to favorites")

            ZStack {
                RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                    .fill((isAPIKey ? KeyManTheme.primary(cs) : (isNote ? KeyManTheme.warning(cs) : KeyManTheme.secondary(cs))).opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: isAPIKey ? "key.horizontal" : (isNote ? "note.text" : "lock.fill"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isAPIKey ? KeyManTheme.primary(cs) : (isNote ? KeyManTheme.warning(cs) : KeyManTheme.secondary(cs)))
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: KM.xs) {
                HStack(spacing: KM.xs) {
                    Text(details.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KeyManTheme.text(cs))
                        .lineLimit(1)
                    if let status = app.breachResults[details.id] {
                        breachBadge(status)
                    }
                    if item.viewCount > 0 || item.copyCount > 0 {
                        Text("(\(item.viewCount + item.copyCount))")
                            .font(KM.caption(cs))
                            .foregroundStyle(KeyManTheme.muted(cs))
                    }
                }
                let secondary = details.secondarySummary
                if !secondary.isEmpty {
                    Text(secondary)
                        .font(KM.detailSupporting)
                        .foregroundStyle(KeyManTheme.muted(cs))
                        .lineLimit(isNote ? 3 : 1)
                        .textSelection(.enabled)
                        .contextMenu { Button("Copy") { app.copyField(secondary) } }
                }
                if let totpSecret = item.totpSecret, !totpSecret.isEmpty {
                    TOTPField(secret: totpSecret, algorithm: item.totpAlgorithm, tick: app.totpTick)
                }
                if let revealedSecret = revealedNonAPISecret {
                    Text(revealedSecret)
                        .font(KM.mono(12))
                        .foregroundStyle(KeyManTheme.muted(cs))
                        .lineLimit(1)
                        .textSelection(.enabled)
                        .padding(.horizontal, KM.sm)
                        .padding(.vertical, KM.xs)
                        .background(KeyManTheme.elevated(cs))
                        .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            summaryActions
        }
        .contentShape(Rectangle())
        .onTapGesture { onToggleExpanded() }
    }

    private var summaryActions: some View {
        HStack(spacing: KM.xs) {
            Button {
                onToggleExpanded()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .foregroundStyle(isExpanded ? KeyManTheme.primary(cs) : KeyManTheme.muted(cs))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isExpanded ? "Hide details" : "Show details")
            .accessibilityLabel(isExpanded ? "Hide details" : "Show details")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isExpanded)

            if !isAPIKey && !isNote {
                IconButton(icon: revealedNonAPISecret == nil ? "eye" : "eye.slash",
                           help: revealedNonAPISecret == nil ? "Reveal secret" : "Hide secret") {
                    app.toggleReveal(for: item)
                }
                .accessibilityLabel(revealedNonAPISecret == nil ? "Reveal secret" : "Hide secret")
            }

            if isNote {
                IconButton(icon: "doc.on.doc", help: "Copy note\(quickCopyHint)") {
                    app.copyField(details.notes)
                }
                .accessibilityLabel("Copy note\(quickCopyHint)")
                .disabled(details.notes.isEmpty)
            } else if isAPIKey && details.keys.count > 1 {
                Menu {
                    ForEach(details.keys) { key in
                        Button("Copy \(key.label)") {
                            app.copyAPIKey(key.id, credentialID: details.id)
                        }
                    }
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(KeyManTheme.muted(cs))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Choose which API key to copy\(quickCopyHint)")
                .accessibilityLabel("Choose API key to copy\(quickCopyHint)")
            } else {
                IconButton(icon: "doc.on.doc", help: "Copy secret\(quickCopyHint)") {
                    app.copySecret(for: item)
                }
                .accessibilityLabel("Copy secret\(quickCopyHint)")
            }

            Menu {
                Button("Edit") { app.beginEditor(for: item, defaultKind: item.kind) }
                Divider()
                Button("Delete", role: .destructive) { app.delete(item: item) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(KeyManTheme.muted(cs))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("More actions")
            .accessibilityHint("Edit or delete this credential")
        }
    }

    /// Numeric copy keeps existing list semantics but is discoverable only
    /// when an actual item currently maps to a given shortcut.
    private var quickCopyHint: String {
        guard let index = app.filteredItems.firstIndex(where: { $0.id == details.id }), index < 9 else {
            return ""
        }
        return " · ⌘\(index + 1)"
    }
}

// MARK: - TOTP Field

struct TOTPField: View {
    let secret: String
    let algorithm: TOTPAlgorithm
    let tick: Date
    @Environment(\.colorScheme) private var cs

    private var code: String {
        TOTPGenerator.generate(secret: secret, algorithm: algorithm) ?? "------"
    }
    private var remaining: Double {
        TOTPGenerator.remainingFraction()
    }

    var body: some View {
        HStack(spacing: KM.sm) {
            Text(code)
                .font(KM.mono(14))
                .foregroundStyle(KeyManTheme.primary(cs))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.15))
                    .frame(width: 44, height: 5)
                Capsule()
                    .fill(remaining > 0.3 ? KeyManTheme.primary(cs) : KeyManTheme.danger(cs))
                    .frame(width: 44 * remaining, height: 5)
                    .animation(.linear(duration: 0.3), value: remaining)
            }
        }
        .padding(.horizontal, KM.sm)
        .padding(.vertical, 3)
        .background(KeyManTheme.elevated(cs))
        .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
    }
}

struct FieldLine: View {
    @Environment(\.colorScheme) private var cs
    let label: String
    let value: String
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(KeyManTheme.muted(cs).opacity(0.5))
                .textCase(.uppercase)
            Text(value)
                .font(KM.mono(11))
                .foregroundStyle(KeyManTheme.muted(cs))
                .lineLimit(1)
                .truncationMode(.middle)
            Button { onCopy() } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10))
                    .foregroundStyle(KeyManTheme.muted(cs))
            }
            .buttonStyle(.plain)
            .help("Copy")
        }
    }
}

// MARK: - Credential Editor

struct CredentialEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.colorScheme) private var cs
    @State private var showSecret = false
    @State private var nameError: String?
    @State private var saveError: String?
    @FocusState private var focusedField: CredentialEditorField?

    private var draftBinding: Binding<CredentialDraft> {
        Binding(
            get: {
                app.editorDraft ?? CredentialDraft(
                    kind: app.selectedKind ?? CredentialKind.apiKey.rawValue,
                    title: "", account: "", secret: "", notes: "", tags: "",
                    baseURL: "", model: "", models: [""], totpSecret: "", totpAlgorithm: .sha1,
                    isFavorite: false, editingItemID: nil
                )
            },
            set: { app.editorDraft = $0 }
        )
    }

    var body: some View {
        let draft = draftBinding
        let api = isAPI(draft)
        let note = isNote(draft)
        ScrollView {
            VStack(alignment: .leading, spacing: KM.lg) {
                // Header: title + close (x)
                HStack {
                    Text(draft.wrappedValue.editingItemID == nil ? "Add Item" : "Edit Item")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(KeyManTheme.text(cs))
                    Spacer()
                    IconButton(icon: "xmark", help: "Close") { dismiss() }
                }

                VStack(alignment: .leading, spacing: KM.md) {
                    // Type picker: API Key vs Password
                    VStack(alignment: .leading, spacing: KM.sm) {
                        SectionLabel("Type")
                        Picker("Type", selection: draft.kind) {
                            Text("API Key").tag(CredentialKind.apiKey.rawValue)
                            Text("Password").tag(CredentialKind.password.rawValue)
                            Text("Note").tag(CredentialKind.note.rawValue)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    // Name
                    VStack(alignment: .leading, spacing: KM.sm) {
                        SectionLabel("Name")
                        StyledTextField(placeholder: note ? "e.g. Recovery codes" : (api ? "e.g. OpenAI" : "e.g. GitHub"), text: draft.title)
                            .accessibilityIdentifier("credential-name-field")
                            .accessibilityLabel("Name")
                            .accessibilityValue(nameError == nil ? draft.title.wrappedValue : "\(draft.title.wrappedValue). \(nameError!)")
                            .accessibilityAddTraits(nameError == nil ? [] : .isStaticText)
                            .accessibilityHint(nameError == nil ? "Required" : "Invalid: \(nameError!)")
                            .focused($focusedField, equals: .name)
                        if let nameError {
                            Text(nameError)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(KeyManTheme.danger(cs))
                                .accessibilityIdentifier("credential-name-error")
                        }
                    }

                    if !note {
                        VStack(alignment: .leading, spacing: KM.sm) {
                            SectionLabel("Base URL")
                            StyledTextField(placeholder: "e.g. https://api.openai.com/v1", text: draft.baseURL, isMono: true)
                                .accessibilityIdentifier("credential-base-url-field")
                        }
                    }

                    if api {
                        VStack(alignment: .leading, spacing: KM.sm) {
                            HStack {
                                SectionLabel("Models")
                                Spacer()
                                Button {
                                    draft.models.wrappedValue.append("")
                                } label: {
                                    Label("Add Model", systemImage: "plus.circle")
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(KeyManTheme.secondary(cs))
                            }

                            ForEach(draft.models.wrappedValue.indices, id: \.self) { index in
                                HStack(spacing: KM.xs) {
                                    StyledTextField(
                                        placeholder: index == 0 ? "e.g. gpt-4o" : "Additional model",
                                        text: draft.models[index],
                                        isMono: true
                                    )
                                    .accessibilityIdentifier("credential-model-field-\(index)")
                                    IconButton(icon: "minus.circle", help: "Remove model") {
                                        if draft.models.wrappedValue.count > 1 {
                                            draft.models.wrappedValue.remove(at: index)
                                        } else {
                                            draft.models.wrappedValue[index] = ""
                                        }
                                    }
                                    .disabled(draft.models.wrappedValue.count == 1 && draft.models.wrappedValue[index].isEmpty)
                                }
                            }
                        }
                        apiKeyRowsSection(draft)
                    } else if !note {
                        VStack(alignment: .leading, spacing: KM.sm) {
                            SectionLabel("Username / Email")
                            StyledTextField(
                                placeholder: "e.g. user@example.com",
                                text: draft.account
                            )
                        }
                    }

                    if !api && !note {
                        VStack(alignment: .leading, spacing: KM.sm) {
                            SectionLabel("Password")
                            HStack(spacing: KM.xs) {
                                if showSecret {
                                    StyledTextField(placeholder: "Password", text: draft.secret, isMono: true)
                                } else {
                                    StyledSecureField("Password", text: draft.secret)
                                }
                                IconButton(icon: showSecret ? "eye.slash" : "eye", help: showSecret ? "Hide" : "Show") {
                                    showSecret.toggle()
                                }
                            }
                        }
                    }

                    // Credential notes or standalone note body
                    VStack(alignment: .leading, spacing: KM.sm) {
                        SectionLabel(note ? "Content" : "Note")
                        TextEditor(text: draft.notes)
                            .font(.system(size: 12))
                            .frame(minHeight: note ? 180 : 60, maxHeight: note ? 280 : 120)
                            .padding(.horizontal, KM.xs)
                            .background(KeyManTheme.surface(cs))
                            .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                                    .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
                            )
                    }

                    if !note && draft.editingItemID.wrappedValue != nil && draft.secret.wrappedValue.isEmpty {
                        Text("Leave secret empty to keep the existing value.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(KeyManTheme.muted(cs))
                    }
                }

                Spacer()

                if let saveError {
                    ErrorLabel(text: saveError)
                        .accessibilityIdentifier("credential-save-error")
                }

                HStack {
                    Button("Cancel") { dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(KeyManTheme.muted(cs))
                    Spacer()
                    Button("Save") { submit(draft) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(app.isWorking)
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(KM.xxl)
        }
        .frame(minWidth: 480, maxWidth: 560)
        .frame(minHeight: 400, maxHeight: 700)
        .background(KeyManTheme.background(cs))
        .preferredColorScheme(themeManager.mode == .system ? nil : themeManager.effective)
        .disabled(app.isWorking)
    }

    private func isAPI(_ draft: Binding<CredentialDraft>) -> Bool {
        draft.wrappedValue.kind == CredentialKind.apiKey.rawValue || draft.wrappedValue.kind.isEmpty
    }

    @ViewBuilder
    private func apiKeyRowsSection(_ draft: Binding<CredentialDraft>) -> some View {
        VStack(alignment: .leading, spacing: KM.sm) {
            HStack {
                SectionLabel("API Keys")
                Spacer()
                Button {
                    draft.apiKeyRows.wrappedValue.append(APIKeyEditorRow())
                } label: {
                    Label("Add Key", systemImage: "plus.circle")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(KeyManTheme.secondary(cs))
            }

            ForEach(draft.apiKeyRows.wrappedValue) { row in
                HStack(spacing: KM.xs) {
                    VStack(alignment: .leading, spacing: 4) {
                        StyledTextField(
                            placeholder: "Reference (optional, e.g. Production)",
                            text: rowReferenceBinding(draft, row.id)
                        )
                        if row.isNew {
                            StyledSecureField("API key value", text: rowSecretBinding(draft, row.id))
                                .accessibilityLabel("New API key value")
                        } else {
                            HStack(spacing: KM.xs) {
                                StyledSecureField("Replace key (optional)", text: rowSecretBinding(draft, row.id))
                                    .accessibilityLabel("Replace \(row.reference.isEmpty ? "unnamed" : row.reference) API key; leave empty to keep")
                                Text("leave empty to keep")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(KeyManTheme.muted(cs))
                            }
                        }
                    }
                    IconButton(icon: "minus.circle", help: "Remove key") {
                        if draft.apiKeyRows.wrappedValue.count > 1 {
                            draft.apiKeyRows.wrappedValue.removeAll { $0.id == row.id }
                        } else {
                            if let idx = draft.apiKeyRows.wrappedValue.firstIndex(where: { $0.id == row.id }) {
                                draft.apiKeyRows.wrappedValue[idx] = APIKeyEditorRow()
                            }
                        }
                    }
                    .disabled(draft.apiKeyRows.wrappedValue.count == 1
                              && !draft.apiKeyRows.wrappedValue[0].isNew
                              && draft.apiKeyRows.wrappedValue[0].replacementSecret.isEmpty == false)
                }
            }
        }
    }

    private func rowReferenceBinding(_ draft: Binding<CredentialDraft>, _ rowID: UUID) -> Binding<String> {
        Binding(
            get: { draft.wrappedValue.apiKeyRows.first(where: { $0.id == rowID })?.reference ?? "" },
            set: { newValue in
                if let idx = draft.wrappedValue.apiKeyRows.firstIndex(where: { $0.id == rowID }) {
                    draft.wrappedValue.apiKeyRows[idx].reference = newValue
                }
            }
        )
    }

    private func rowSecretBinding(_ draft: Binding<CredentialDraft>, _ rowID: UUID) -> Binding<String> {
        Binding(
            get: { draft.wrappedValue.apiKeyRows.first(where: { $0.id == rowID })?.replacementSecret ?? "" },
            set: { newValue in
                if let idx = draft.wrappedValue.apiKeyRows.firstIndex(where: { $0.id == rowID }) {
                    draft.wrappedValue.apiKeyRows[idx].replacementSecret = newValue
                }
            }
        )
    }

    private func isNote(_ draft: Binding<CredentialDraft>) -> Bool {
        draft.wrappedValue.kind == CredentialKind.note.rawValue
    }

    private func submit(_ draft: Binding<CredentialDraft>) {
        nameError = nil
        saveError = nil
        let trimmedName = draft.wrappedValue.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            nameError = "Name is required."
            focusedField = .name
            return
        }
        draft.wrappedValue.title = trimmedName
        save()
    }

    private func save() {
        guard let draft = app.editorDraft else { return }
        let now = Date()
        let editingItem = app.editingItem
        let existingSecretID = editingItem?.secretID ?? UUID().uuidString
        let persistedKind = editingItem?.kind ?? (draft.kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? CredentialKind.apiKey.rawValue : draft.kind.trimmingCharacters(in: .whitespacesAndNewlines))
        let isNote = persistedKind == CredentialKind.note.rawValue
        let isAPI = persistedKind == CredentialKind.apiKey.rawValue

        // Resolve canonical API-key entries from editor rows.
        var apiKeys: [APIKeyEntry] = []
        if isAPI {
            let existing = editingItem?.apiKeys ?? editingItem?.normalizedAPIKeys() ?? []
            for row in draft.apiKeyRows {
                let reference = APIKeyEntry.normalizedReference(row.reference)
                if let existingID = row.existingID,
                   let current = existing.first(where: { $0.id == existingID }) {
                    let secret = row.replacementSecret.isEmpty ? current.secret : row.replacementSecret
                    apiKeys.append(APIKeyEntry(id: existingID, reference: reference, secret: secret))
                } else if !row.replacementSecret.isEmpty {
                    apiKeys.append(APIKeyEntry(reference: reference, secret: row.replacementSecret))
                }
            }
            if apiKeys.isEmpty, let editingItem {
                // Metadata-only edit with no rows resolved: keep stored keys.
                apiKeys = editingItem.apiKeys ?? editingItem.normalizedAPIKeys() ?? []
            }
        }

        // Non-API secret handling (unchanged legacy path).
        let finalSecret: String
        if isNote {
            finalSecret = ""
        } else if isAPI {
            finalSecret = apiKeys.first(where: { !$0.secret.isEmpty })?.secret ?? ""
        } else if draft.secret.isEmpty, let editingItem {
            finalSecret = app.revealSecret(for: editingItem) ?? ""
        } else {
            finalSecret = draft.secret
        }

        let tags: [String] = draft.tags
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let totpSecret = draft.totpSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTotpSecret = totpSecret.isEmpty ? nil : totpSecret

        let newItem = CredentialItem(
            id: editingItem?.id ?? UUID(),
            kind: persistedKind,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            account: isAPI || isNote ? "" : draft.account.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: draft.notes,
            tags: tags,
            baseURL: isNote ? nil : optionalField(draft.baseURL),
            model: isAPI ? normalizedModels(draft.models).first : nil,
            models: isAPI ? normalizedModels(draft.models) : [],
            apiKeys: isAPI ? apiKeys : nil,
            secretID: existingSecretID,
            createdAt: editingItem?.createdAt ?? now,
            updatedAt: now,
            totpSecret: finalTotpSecret,
            totpAlgorithm: draft.totpAlgorithm,
            isFavorite: draft.isFavorite
        )
        app.save(item: newItem, secret: finalSecret) { result in
            switch result {
            case .success:
                dismiss()
            case .failure(let error):
                saveError = error.localizedDescription
            }
        }
    }

    private func optionalField(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func normalizedModels(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}

// MARK: - Section Label

struct SectionLabel: View {
    let text: String
    @Environment(\.colorScheme) private var cs
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(KeyManTheme.muted(cs).opacity(0.6))
            .tracking(0.5)
    }
}

// MARK: - Import Preview

struct ImportPreviewView: View {
    @Environment(\.colorScheme) private var cs
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: KM.lg) {
            Text("Import Preview")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(KeyManTheme.text(cs))

            Text("\(app.importItems.count) items found. Select which to import.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(KeyManTheme.muted(cs))

            ScrollView {
                LazyVStack(spacing: KM.sm) {
                    ForEach(Array(app.importItems.enumerated()), id: \.offset) { idx, item in
                        HStack(spacing: KM.md) {
                            Toggle("", isOn: Binding(
                                get: { app.selectedImportIndices.contains(idx) },
                                set: { selected in
                                    if selected {
                                        app.selectedImportIndices.insert(idx)
                                    } else {
                                        app.selectedImportIndices.remove(idx)
                                    }
                                }
                            ))
                            .toggleStyle(.checkbox)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(KeyManTheme.text(cs))
                                Text("\(item.kind) · \(item.account)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(KeyManTheme.muted(cs))
                            }
                            Spacer()
                        }
                        .padding(KM.md)
                        .background(KeyManTheme.surface(cs))
                        .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                                .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
                        )
                    }
                }
                .padding(.horizontal, 2)
            }

            HStack {
                Button("Cancel") { app.showingImportPreview = false }
                    .buttonStyle(.plain)
                    .foregroundStyle(KeyManTheme.muted(cs))
                Spacer()
                Button("Import \(app.selectedImportIndices.count) Items") {
                    app.confirmImport()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(app.selectedImportIndices.isEmpty)
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(KM.xxl)
        .frame(width: 460, height: 500)
        .background(KeyManTheme.background(cs))
    }
}

// MARK: - Settings Navigation

enum SettingsSection: String, CaseIterable, Identifiable {
    case categories = "Categories"
    case backup = "Backup"
    case security = "Security"
    case general = "General"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .categories: return "folder.fill"
        case .backup: return "arrow.down.circle.fill"
        case .security: return "lock.shield.fill"
        case .general: return "gearshape.fill"
        }
    }

    var description: String {
        switch self {
        case .categories: return "Create, rename, and organize custom categories"
        case .backup: return "Auto-backup folder, export, and import"
        case .security: return "Auto-unlock, Touch ID, breach check, and recovery"
        case .general: return "Theme, login item, and global shortcut"
        }
    }
}

struct SettingsNavView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var cs

    @State private var path = NavigationPath()
    @State private var hasChanges = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: KM.xs) {
                HStack {
                    Text("Settings")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(KeyManTheme.text(cs))

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(KeyManTheme.muted(cs))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .help("Close settings")
                }

                ForEach(SettingsSection.allCases, id: \.self) { section in
                    Button {
                        path.append(section)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: KM.md) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                                        .fill(KeyManTheme.primary(cs).opacity(0.12))
                                    Image(systemName: section.icon)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(KeyManTheme.primary(cs))
                                }
                                .frame(width: 30, height: 30)

                                Text(section.rawValue)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(KeyManTheme.text(cs))

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(KeyManTheme.muted(cs))
                            }
                            Text(section.description)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(KeyManTheme.muted(cs))
                                .padding(.leading, 42)
                        }
                        .padding(KM.md)
                        .background(KeyManTheme.surface(cs))
                        .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                                .strokeBorder(KeyManTheme.border(cs), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(KM.xl)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: SettingsSection.self) { section in
                SettingsDetailView(section: section, path: $path)
                    .environmentObject(app)
            }
        }
        .frame(minWidth: 400, maxWidth: 460)
        .frame(minHeight: 320, maxHeight: 600)
    }
}

struct SettingsDetailView: View {
    let section: SettingsSection
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var cs
    @State private var newCategoryName = ""
    @Binding var path: NavigationPath

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KM.lg) {
                switch section {
                case .categories:
                    categoriesContent
                case .backup:
                    backupContent
                case .security:
                    securityContent
                case .general:
                    generalContent
                }
            }
            .padding(KM.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)

            // Save footer
            HStack {
                Spacer()
                Button("Save Changes") {
                    app.statusMessage = "Settings saved."
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, KM.xxl)
            .padding(.bottom, KM.lg)
        }
        .scrollIndicators(.automatic)
        .navigationTitle(section.rawValue)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .navigation) {
                Button {
                    path.removeLast()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
            }
        }
    }

    // MARK: - Categories

    private var categoriesContent: some View {
        VStack(alignment: .leading, spacing: KM.md) {
            Text("Custom Categories")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KeyManTheme.text(cs))

            ForEach(app.vault.settings.customCategories, id: \.self) { cat in
                HStack {
                    Text(cat)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KeyManTheme.text(cs))
                    Spacer()
                    Button("Delete") { app.deleteCategory(cat) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KeyManTheme.danger(cs))
                        .disabled(app.vault.settings.customCategories.count <= 1)
                }
                .padding(.vertical, 2)
            }

            HStack(spacing: KM.sm) {
                StyledTextField(placeholder: "New category", text: $newCategoryName)
                    .accessibilityIdentifier("settings-category-field")
                Button("Add") { app.addCategory(newCategoryName); newCategoryName = "" }
                    .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    // MARK: - Backup

    private var backupContent: some View {
        VStack(alignment: .leading, spacing: KM.md) {
            Text("Auto-Backup Location")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KeyManTheme.text(cs))

            Text(app.vault.settings.backupFolderPath ?? "No auto-backup folder selected")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(KeyManTheme.muted(cs))
                .lineLimit(2)
                .textSelection(.enabled)

            HStack(spacing: KM.sm) {
                Button("Choose Folder") { app.chooseBackupFolder() }
                Button("Clear") { app.clearBackupFolder() }
            }

            Divider()

            Text("Manual Backup")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KeyManTheme.text(cs))

            HStack(spacing: KM.sm) {
                Button("Export Backup") { app.exportBackup() }
                Button("Import Backup") { app.importBackup() }
                Button("Import from…") { app.beginImport() }
            }
        }
    }

    // MARK: - Security

    private var securityContent: some View {
        VStack(alignment: .leading, spacing: KM.md) {
            Toggle("Unlock automatically", isOn: automaticUnlockBinding)
                .toggleStyle(.switch)
                .font(.system(size: 13, weight: .medium))
            Text("Stores the master password in this Mac's Keychain.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(KeyManTheme.muted(cs))

            Toggle("Enable Touch ID", isOn: touchIDBinding)
                .toggleStyle(.switch)
                .font(.system(size: 13, weight: .medium))
            Text("Use Touch ID to unlock without typing the master password.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(KeyManTheme.muted(cs))

            HStack(spacing: KM.md) {
                Picker("Auto-lock", selection: autoLockBinding) {
                    Text("5 minutes").tag(300)
                    Text("10 minutes").tag(600)
                    Text("15 minutes").tag(900)
                    Text("Never").tag(0)
                }
                .frame(width: 160)
                Picker("Clear clipboard", selection: clipboardBinding) {
                    Text("15 seconds").tag(15)
                    Text("30 seconds").tag(30)
                    Text("60 seconds").tag(60)
                    Text("Never").tag(0)
                }
                .frame(width: 160)
            }

            if app.vault.settings.recoverySeedHash == nil {
                Button("Generate Recovery Phrase") {
                    app.setupRecoveryPhrase()
                }
            } else {
                Text("Recovery phrase is set.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KeyManTheme.muted(cs))
            }

            Divider()

            HStack {
                Button(app.isCheckingBreaches ? "Checking…" : "Check for Breaches") {
                    app.checkForBreaches()
                }
                .disabled(app.isCheckingBreaches)
                if let last = app.vault.settings.lastBreachCheck {
                    Text("Last check: \(fmtShort(last))")
                        .font(.system(size: 11))
                        .foregroundStyle(KeyManTheme.muted(cs))
                }
            }

            if let error = app.errorMessage {
                ErrorLabel(text: error)
            } else if let message = app.statusMessage {
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KeyManTheme.muted(cs))
            }
        }
    }

    // MARK: - General

    private var generalContent: some View {
        VStack(alignment: .leading, spacing: KM.md) {
            Toggle("Open KeyMan at login", isOn: openAtLoginBinding)
                .toggleStyle(.switch)
                .font(.system(size: 13, weight: .medium))

            VStack(alignment: .leading, spacing: KM.xs) {
                Text("Theme")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(KeyManTheme.muted(cs).opacity(0.6))
                    .textCase(.uppercase)
                Picker("Theme", selection: themeBinding) {
                    ForEach(ThemeMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: KM.xs) {
                Text("Open / Close Shortcut")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(KeyManTheme.muted(cs).opacity(0.6))
                    .textCase(.uppercase)
                ShortcutRecorder(shortcut: shortcutBinding)
                Text("Works while KeyMan is hidden and another app is active.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KeyManTheme.muted(cs))
                if let registrationError = app.shortcutRegistrationError {
                    Text(registrationError)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KeyManTheme.danger(cs))
                }
            }

            Spacer(minLength: KM.lg)

            HStack {
                Button("Show Vault File") { app.openAppSupportFolder() }
                    .buttonStyle(.plain)
                    .foregroundStyle(KeyManTheme.secondary(cs))
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(KeyManTheme.danger(cs))
            }
        }
    }

    private var autoLockBinding: Binding<Int> {
        Binding(get: { app.vault.settings.autoLockSeconds }, set: { app.updateAutoLock(seconds: $0) })
    }
    private var automaticUnlockBinding: Binding<Bool> {
        Binding(get: { app.unlockAutomatically }, set: { app.setUnlockAutomatically($0) })
    }
    private var touchIDBinding: Binding<Bool> {
        Binding(get: { app.vault.settings.touchIDEnabled }, set: { app.setTouchIDEnabled($0) })
    }
    private var themeBinding: Binding<ThemeMode> {
        Binding(get: { app.vault.settings.themeMode }, set: {
            var settings = app.vault.settings
            settings.themeMode = $0
            app.updateSettingsRaw(settings)
            if let tm = NSApplication.shared.delegate.flatMap({ ($0 as? AppDelegate)?.themeManager }) {
                tm.mode = $0
            }
        })
    }
    private var openAtLoginBinding: Binding<Bool> {
        Binding(get: { app.openAtLogin }, set: { app.setOpenAtLogin($0) })
    }
    private var clipboardBinding: Binding<Int> {
        Binding(get: { app.vault.settings.clipboardClearSeconds }, set: { app.updateClipboardClear(seconds: $0) })
    }
    private var shortcutBinding: Binding<HotkeyPreference> {
        Binding(
            get: { app.toggleShortcut },
            set: { next in
                guard next != app.toggleShortcut else { return }
                guard let delegate = KeyManMain.appDelegate as AppDelegate? else { return }
                app.requestToggleShortcut(next) { candidate in
                    delegate.tryRegisterShortcut(candidate)
                }
            }
        )
    }
}

struct ShortcutRecorder: View {
    @Environment(\.colorScheme) private var cs
    @Binding var shortcut: HotkeyPreference
    @State private var isRecording = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: KM.xs) {
            HStack(spacing: KM.sm) {
                Text(isRecording ? "Press shortcut..." : shortcut.display)
                    .font(KM.mono(13))
                    .foregroundStyle(KeyManTheme.text(cs))
                    .frame(minWidth: 118, alignment: .leading)
                    .padding(.horizontal, KM.md)
                    .frame(height: 34)
                    .background(KeyManTheme.surface(cs))
                    .clipShape(RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                            .strokeBorder(isRecording ? KeyManTheme.primary(cs) : KeyManTheme.border(cs), lineWidth: 1)
                    )

                Button(isRecording ? "Cancel" : "Record") {
                    errorMessage = nil
                    isRecording.toggle()
                }
                .buttonStyle(PrimaryButtonStyle())

                Button("Reset") {
                    errorMessage = nil
                    shortcut = .default
                }
                .buttonStyle(.plain)
                .foregroundStyle(KeyManTheme.secondary(cs))
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KeyManTheme.danger(cs))
            }

            ShortcutCaptureView(isRecording: $isRecording) { event in
                guard let next = HotkeyPreference(event: event) else {
                    errorMessage = "Use at least one modifier with a letter, number, or function key."
                    return
                }
                errorMessage = nil
                shortcut = next
                isRecording = false
            }
            .frame(width: 0, height: 0)
        }
    }
}

struct ShortcutCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    let onCapture: (NSEvent) -> Void

    func makeNSView(context: Context) -> CaptureNSView {
        let view = CaptureNSView()
        view.onCapture = onCapture
        return view
    }

    func updateNSView(_ nsView: CaptureNSView, context: Context) {
        nsView.onCapture = onCapture
        if isRecording {
            DispatchQueue.main.async { nsView.window?.makeFirstResponder(nsView) }
        }
    }

    final class CaptureNSView: NSView {
        var onCapture: ((NSEvent) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func keyDown(with event: NSEvent) {
            onCapture?(event)
        }
    }
}

extension HotkeyPreference {
    init?(event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !modifiers.isEmpty,
              let key = Self.keyDisplay(for: event),
              !key.isEmpty else { return nil }
        self.init(
            keyCode: event.keyCode,
            modifiersRawValue: modifiers.rawValue,
            display: Self.modifierDisplay(modifiers) + key
        )
    }

    private static func modifierDisplay(_ modifiers: NSEvent.ModifierFlags) -> String {
        var result = ""
        if modifiers.contains(.control) { result += "^" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        return result
    }

    private static func keyDisplay(for event: NSEvent) -> String? {
        if let chars = event.charactersIgnoringModifiers?.uppercased(), !chars.isEmpty {
            if chars == "\u{1B}" { return "Esc" }
            if chars == "\r" { return "Return" }
            if chars == "\t" { return "Tab" }
            if chars == " " { return "Space" }
            return chars
        }
        let functionKeys: [UInt16: String] = [
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"
        ]
        return functionKeys[event.keyCode]
    }
}

// MARK: - Button Styles

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var cs

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, KM.lg)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: KM.radiusSm, style: .continuous)
                    .fill(KeyManTheme.primary(cs).opacity(configuration.isPressed ? 0.75 : 1.0))
            )
            .shadow(color: KeyManTheme.primary(cs).opacity(0.25), radius: configuration.isPressed ? 2 : 6, y: configuration.isPressed ? 1 : 3)
    }
}

private func fmtShort(_ date: Date) -> String {
    let f = DateFormatter()
    f.dateStyle = .short
    f.timeStyle = .short
    return f.string(from: date)
}
