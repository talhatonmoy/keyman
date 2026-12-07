import Foundation

/// Metadata for one API key that is safe to display in public UI. This type
/// deliberately has no secret value, keychain account, hint, or secret prefix.
public struct PublicAPIKeyEntry: Identifiable, Equatable {
    public var id: UUID
    public var reference: String?
    public var label: String
    public var copyAccessibilityLabel: String { "Copy \(label)" }

    public init(id: UUID, reference: String?, label: String) {
        self.id = id
        self.reference = reference
        self.label = label
    }
}

/// Secret-free projection for all public card summaries/detail components.
/// Operational copy/test actions resolve values by IDs outside this model.
/// Raw secrets never appear in searchable/accessibility text or previews.
public struct CredentialPublicDetails: Identifiable, Equatable {
    public var id: UUID
    public var kind: String
    public var title: String
    public var account: String
    public var baseURL: String?
    public var models: [String]
    public var keys: [PublicAPIKeyEntry]
    public var notes: String
    public var tags: [String]
    public var updatedAt: Date

    public init(item: CredentialItem) {
        id = item.id
        kind = item.kind
        title = item.title
        account = item.account
        baseURL = item.baseURL
        models = item.displayModels
        let entries = item.apiKeys ?? item.normalizedAPIKeys() ?? []
        keys = entries.enumerated().map { index, entry in
            PublicAPIKeyEntry(
                id: entry.id,
                reference: entry.reference,
                label: entry.displayLabel(position: index + 1)
            )
        }
        notes = item.notes
        tags = item.tags
        updatedAt = item.updatedAt
    }

    public var isAPIKey: Bool { kind == CredentialKind.apiKey.rawValue }
    public var hasUsableKeys: Bool { !keys.isEmpty }

    /// The only safe summary of any credentials’ operational capabilities.
    public var secondarySummary: String {
        if isAPIKey {
            let keyLabel = keys.count == 1 ? "key" : "keys"
            let modelLabel = models.count == 1 ? "model" : "models"
            return "\(keys.count) \(keyLabel) · \(models.count) \(modelLabel)"
        }
        if !account.isEmpty { return account }
        if kind == CredentialKind.note.rawValue, !notes.isEmpty { return notes }
        return ""
    }

    /// Public values mirrored in text-selection/accessibility inspection.
    /// Identity UUIDs and internal storage identifiers are deliberately omitted.
    public var publicText: String {
        let keyLabels = keys.map(\.label).joined(separator: " ")
        return [title, account, baseURL ?? "", models.joined(separator: " "),
            keyLabels, notes, tags.joined(separator: " ")].joined(separator: " ")
    }
}
