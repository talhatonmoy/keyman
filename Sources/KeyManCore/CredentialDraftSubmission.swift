import Foundation

public struct CredentialSubmission {
    public let item: CredentialItem
    public let secret: String

    public init(item: CredentialItem, secret: String) {
        self.item = item
        self.secret = secret
    }
}

public enum CredentialDraftError: LocalizedError, Equatable {
    case nameRequired
    public var errorDescription: String? {
        switch self { case .nameRequired: "Name is required." }
    }
}

extension CredentialDraft {
    public func validatedTitle() throws -> String {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw CredentialDraftError.nameRequired }
        return value
    }

    private func optionalSecret(_ value: String) -> String? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private func resolvedAPIKeys(existingItem: CredentialItem?) -> [APIKeyEntry] {
        let stored = existingItem?.apiKeys ?? existingItem?.normalizedAPIKeys() ?? []
        return apiKeyRows.compactMap { row in
            let reference = APIKeyEntry.normalizedReference(row.reference)
            let value = row.replacementSecret.trimmingCharacters(in: .whitespacesAndNewlines)
            if let id = row.existingID, let current = stored.first(where: { $0.id == id }) {
                return APIKeyEntry(id: id, reference: reference,
                                   secret: value.isEmpty ? current.secret : row.replacementSecret)
            }
            return value.isEmpty ? nil : APIKeyEntry(reference: reference, secret: row.replacementSecret)
        }
    }

    private var normalizedModelNames: [String] {
        var seen = Set<String>()
        return self.models.filter {
            let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return !value.isEmpty && seen.insert(value).inserted
        }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    public func submission(existingItem: CredentialItem?, now: Date = Date()) throws -> CredentialSubmission {
        let selectedKind = existingItem?.kind ?? kind.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = selectedKind.isEmpty ? CredentialKind.apiKey.rawValue : selectedKind
        let isAPI = kind == CredentialKind.apiKey.rawValue
        let isNote = kind == CredentialKind.note.rawValue
        let keys = isAPI ? resolvedAPIKeys(existingItem: existingItem) : nil
        let secret = isNote ? "" : isAPI ? keys?.first?.secret ?? "" : self.secret
        let models = isAPI ? normalizedModelNames : []
        let baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return CredentialSubmission(item: CredentialItem(
            id: existingItem?.id ?? UUID(), kind: kind, title: try validatedTitle(),
            account: isAPI || isNote ? "" : account.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: notes,
            tags: tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty },
            baseURL: isNote || baseURL.isEmpty ? nil : baseURL,
            model: models.first, models: models, apiKeys: keys,
            secretID: existingItem?.secretID ?? UUID().uuidString,
            createdAt: existingItem?.createdAt ?? now, updatedAt: now,
            totpSecret: optionalSecret(totpSecret), totpAlgorithm: totpAlgorithm,
            isFavorite: isFavorite,
            lastViewedAt: existingItem?.lastViewedAt, lastCopiedAt: existingItem?.lastCopiedAt,
            viewCount: existingItem?.viewCount ?? 0, copyCount: existingItem?.copyCount ?? 0,
            secretHistory: existingItem?.secretHistory ?? []
        ), secret: secret)
    }

    public static func merge(target: CredentialItem, incoming: CredentialSubmission) -> CredentialSubmission {
        var item = target
        let value = target.kind == CredentialKind.apiKey.rawValue
            ? incoming.item.apiKeys?.first(where: { !$0.secret.isEmpty })?.secret ?? ""
            : incoming.secret
        item.title = incoming.item.title
        item.account = incoming.item.account
        if !incoming.item.notes.isEmpty { item.notes = incoming.item.notes }
        if !incoming.item.tags.isEmpty { item.tags = incoming.item.tags }
        if let url = incoming.item.baseURL { item.baseURL = url }
        if !incoming.item.models.isEmpty {
            item.models = incoming.item.models
            item.model = incoming.item.model
        }
        if target.kind == CredentialKind.apiKey.rawValue,
           let keys = incoming.item.apiKeys, !keys.isEmpty { item.apiKeys = keys }
        if let totp = incoming.item.totpSecret {
            item.totpSecret = totp
            item.totpAlgorithm = incoming.item.totpAlgorithm
        }
        item.isFavorite = incoming.item.isFavorite || item.isFavorite
        item.updatedAt = Date()
        return CredentialSubmission(item: item, secret: value)
    }
}
