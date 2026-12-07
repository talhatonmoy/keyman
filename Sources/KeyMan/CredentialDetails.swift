import AppKit
import KeyManCore
import SwiftUI

// MARK: - Public credential details

/// Renders only a secret-free metadata projection. Secret-bearing vault records
/// are resolved at AppState/storage boundaries, never passed into this view.
struct CredentialPublicDetailsView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var cs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let details: CredentialPublicDetails

    var body: some View {
        VStack(alignment: .leading, spacing: KM.md) {
            Divider().overlay(KeyManTheme.border(cs))
            if details.isAPIKey {
                connectionSection
                apiKeysSection
                modelsSection
            }
            metadataSection
            HStack(spacing: KM.xs) {
                Image(systemName: "clock")
                Text("Updated \(details.updatedAt.formatted(date: .abbreviated, time: .shortened))")
            }
            .font(KM.caption(cs))
            .foregroundStyle(KeyManTheme.muted(cs))
            .accessibilityLabel("Updated \(details.updatedAt.formatted(date: .abbreviated, time: .shortened))")
        }
        .padding(.top, KM.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: details)
    }

    @ViewBuilder
    private var connectionSection: some View {
        if let baseURL = details.baseURL, !baseURL.isEmpty {
            DetailSection(title: "Connection") {
                DetailValueRow(value: baseURL, isMono: true, copy: { app.copyField(baseURL) },
                               trailing: {
                    DetailActionButton("Open", icon: "arrow.up.forward") {
                        if let url = URL(string: baseURL) { NSWorkspace.shared.open(url) }
                    }
                    .accessibilityLabel("Open base URL in browser")
                })
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Base URL, \(baseURL)")
            }
        }
    }

    @ViewBuilder
    private var apiKeysSection: some View {
        DetailSection(title: "API Keys", trailingCaption: "\(details.keys.count) stored · Values concealed") {
            if details.keys.isEmpty {
                DetailNotice("No usable API key. Add one in Edit; stored identifiers and secrets are never shown.", icon: "lock")
            } else {
                ForEach(details.keys) { key in
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: KM.sm) {
                            keyMetadata(key)
                            keyCopyButton(key)
                        }
                        VStack(alignment: .leading, spacing: KM.xs) {
                            keyMetadata(key)
                            keyCopyButton(key)
                        }
                    }
                    .padding(.vertical, KM.xs)
                }
            }
        }
    }

    private func keyMetadata(_ key: PublicAPIKeyEntry) -> some View {
        VStack(alignment: .leading, spacing: KM.xs) {
            Text(key.label)
                .font(KM.detailValue)
                .foregroundStyle(KeyManTheme.text(cs))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: KM.xs) {
                Text("••••••••")
                    .font(KM.mono(12))
                    .foregroundStyle(KeyManTheme.muted(cs))
                    .accessibilityHidden(true)
                Text("Value concealed")
                    .font(KM.caption(cs))
                    .foregroundStyle(KeyManTheme.muted(cs))
            }
            .accessibilityLabel("API key value concealed")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func keyCopyButton(_ key: PublicAPIKeyEntry) -> some View {
        DetailActionButton("Copy", icon: "doc.on.doc") {
            app.copyAPIKey(key.id, credentialID: details.id)
        }
        .accessibilityLabel(key.copyAccessibilityLabel)
        .help("Copy stored value without revealing it")
    }

    private var modelsSection: some View {
        DetailSection(title: "Models", trailingCaption: nil, accessory: { keySelectionControl }) {
            VStack(alignment: .leading, spacing: KM.sm) {
                if details.models.isEmpty {
                    DetailNotice("No models configured.", icon: "tray")
                } else {
                    ForEach(details.models, id: \.self) { model in
                        VStack(alignment: .leading, spacing: KM.xs) {
                            DetailValueRow(value: model, isMono: true,
                                           copy: { app.copyField(model) },
                                           trailing: { modelTestButton(model) })
                            modelTestFeedback(model)
                        }
                    }
                    let reason = app.modelTestUnavailableReason(for: details)
                    if !reason.isEmpty {
                        DetailNotice(reason, icon: "info.circle")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var keySelectionControl: some View {
        if let keyID = app.selectedTestKeyID(for: details),
           let key = details.keys.first(where: { $0.id == keyID }) {
            Menu {
                ForEach(details.keys) { candidate in
                    Button {
                        app.selectTestKey(candidate.id, for: details)
                    } label: {
                        HStack {
                            Text("Test with \(candidate.label)")
                            if candidate.id == keyID { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: KM.xs) {
                    Image(systemName: "key")
                    Text("Test with \(key.label)")
                    Image(systemName: "chevron.up.chevron.down")
                }
                .font(KM.caption(cs))
            }
            .menuStyle(.borderlessButton)
            .buttonStyle(.plain)
            .help("Choose which stored API key is used when testing models")
            .accessibilityLabel("API key used for model tests: \(key.label)")
            .accessibilityValue(key.label)
            .accessibilityHint("Choose which stored API key to use when testing these models")
        }
    }

    private func modelTestButton(_ model: String) -> some View {
        let canTest = app.canTestModel(for: details)
        let keyID = app.selectedTestKeyID(for: details)
        let state = app.modelTestState(credentialID: details.id, keyID: keyID, model: model)
        return DetailActionButton(state == .testing ? "Testing…" : "Test Model", icon: "antenna.radiowaves.left.and.right") {
            app.testModel(model, for: details)
        }
        .disabled(!canTest || state == .testing)
        .accessibilityLabel("Test \(model) with selected API key")
        .help(canTest ? "Send one small test request with the selected key" : app.modelTestUnavailableReason(for: details))
    }

    @ViewBuilder
    private func modelTestFeedback(_ model: String) -> some View {
        let keyID = app.selectedTestKeyID(for: details)
        switch app.modelTestState(credentialID: details.id, keyID: keyID, model: model) {
        case .idle:
            EmptyView()
        case .testing:
            Label("Checking model connectivity…", systemImage: "hourglass")
                .font(KM.detailSupporting)
                .foregroundStyle(KeyManTheme.muted(cs))
                .accessibilityLabel("Testing model \(model)")
        case .succeeded:
            Label("Connection verified", systemImage: "checkmark.circle.fill")
                .font(KM.detailSupporting)
                .foregroundStyle(KeyManTheme.primary(cs))
                .accessibilityLabel("Model \(model), connection verified")
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(KM.detailSupporting)
                .foregroundStyle(KeyManTheme.danger(cs))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Model \(model), \(message)")
        }
    }

    @ViewBuilder
    private var metadataSection: some View {
        if !details.notes.isEmpty || !details.tags.isEmpty {
            DetailSection(title: "Notes & Tags") {
                if !details.notes.isEmpty {
                    Text(details.notes)
                        .font(KM.detailValue)
                        .foregroundStyle(KeyManTheme.text(cs))
                        .textSelection(.enabled)
                        .contextMenu {
                            Button("Copy Note") { app.copyField(details.notes) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !details.tags.isEmpty {
                    FlowLayout(spacing: KM.xs) {
                        ForEach(details.tags, id: \.self) { tag in
                            Text(tag)
                                .font(KM.detailSupporting)
                                .padding(.horizontal, KM.sm)
                                .padding(.vertical, KM.xs)
                                .background(KeyManTheme.secondary(cs).opacity(0.1), in: Capsule())
                                .foregroundStyle(KeyManTheme.secondary(cs))
                                .fixedSize(horizontal: true, vertical: true)
                        }
                    }
                    .accessibilityLabel("Tags: \(details.tags.joined(separator: ", "))")
                }
            }
        }
    }
}

// MARK: - Native detail primitives

/// Simple wrapping layout used by tag chips so dense rows adapt to width.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

enum DetailStyle {
    static let actionHeight: CGFloat = 36
    static let rowPadding: CGFloat = 8
    static let cornerRadius: CGFloat = 8
}

struct DetailSection<Content: View, Accessory: View>: View {
    @Environment(\.colorScheme) private var cs
    let title: String
    var trailingCaption: String? = nil
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    init(title: String, trailingCaption: String? = nil,
         @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailingCaption = trailingCaption
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KM.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: KM.sm) {
                    heading
                    Spacer(minLength: KM.sm)
                    accessory
                }
                VStack(alignment: .leading, spacing: KM.xs) {
                    heading
                    accessory
                }
            }
            content
        }
        .padding(KM.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KeyManTheme.elevated(cs).opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: KM.radiusMd, style: .continuous)
            .strokeBorder(KeyManTheme.border(cs), lineWidth: 1))
    }

    @ViewBuilder
    private var heading: some View {
        Text(title)
            .font(KM.sectionTitle)
            .foregroundStyle(KeyManTheme.text(cs))
        if let trailingCaption {
            Text(trailingCaption)
                .font(KM.caption(cs))
                .foregroundStyle(KeyManTheme.muted(cs))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension DetailSection where Accessory == EmptyView {
    init(title: String, trailingCaption: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailingCaption: trailingCaption, accessory: { EmptyView() }, content: content)
    }
}

struct DetailValueRow<Trailing: View>: View {
    @Environment(\.colorScheme) private var cs
    @EnvironmentObject private var app: AppState
    let value: String
    var isMono: Bool = false
    let copy: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: KM.sm) {
                publicValue
                actions
            }
            VStack(alignment: .leading, spacing: KM.xs) {
                publicValue
                actions
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, DetailStyle.rowPadding)
        .accessibilityElement(children: .contain)
    }

    private var publicValue: some View {
        Text(value)
            .font(isMono ? KM.detailMono : KM.detailValue)
            .foregroundStyle(KeyManTheme.text(cs))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .help(value)
            .contextMenu { Button("Copy") { copy() } }
    }

    private var actions: some View {
        HStack(spacing: KM.sm) {
            Button(action: copy) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: DetailStyle.actionHeight, height: DetailStyle.actionHeight)
                    .contentShape(RoundedRectangle(cornerRadius: DetailStyle.cornerRadius))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy \(value)")
            .help("Copy · ⌘C when public text is selected")
            trailing
        }
    }
}

struct DetailActionButton: View {
    @Environment(\.colorScheme) private var cs
    let title: String
    let icon: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, icon: String, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
        }
        .buttonStyle(DetailActionButtonStyle())
        .opacity(isEnabled ? 1 : 0.5)
    }
}

struct DetailActionButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var cs
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, KM.sm)
            .frame(minHeight: DetailStyle.actionHeight)
            .background(configuration.isPressed ? KeyManTheme.primary(cs).opacity(0.2)
                : (hovered ? KeyManTheme.hoverTint(cs) : KeyManTheme.surface(cs)))
            .clipShape(RoundedRectangle(cornerRadius: DetailStyle.cornerRadius, style: .continuous))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

struct DetailNotice: View {
    @Environment(\.colorScheme) private var cs
    let text: String
    let icon: String

    init(_ text: String, icon: String) {
        self.text = text
        self.icon = icon
    }

    var body: some View {
        Label(text, systemImage: icon)
            .font(KM.detailSupporting)
            .foregroundStyle(KeyManTheme.muted(cs))
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
            .padding(.vertical, KM.xs)
    }
}
