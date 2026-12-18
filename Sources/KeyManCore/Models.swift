#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(CommonCrypto)
import CommonCrypto
#endif
import Foundation

/// Retained for backward-compatibility decoding of old vaults. New code treats
/// `CredentialItem.kind` as a free-form `String`; the enum cases provide the
/// built-in defaults.
public enum CredentialKind: String, Codable, CaseIterable, Identifiable {
    case apiKey = "API Keys"
    case password = "Passwords"
    case note = "Notes"

    public var id: String { rawValue }

    public static let builtInCases: [CredentialKind] = [.apiKey, .password, .note]
}

public enum PasswordStrength {
    case weak
    case medium
    case strong

    public static func evaluate(_ password: String) -> PasswordStrength {
        let length = password.count
        let hasLower = password.rangeOfCharacter(from: .lowercaseLetters) != nil
        let hasUpper = password.rangeOfCharacter(from: .uppercaseLetters) != nil
        let hasDigit = password.rangeOfCharacter(from: .decimalDigits) != nil
        let hasSymbol = password.rangeOfCharacter(from: CharacterSet.punctuationCharacters
            .union(.symbols)) != nil
        let classCount = [hasLower, hasUpper, hasDigit, hasSymbol].filter { $0 }.count

        if length < 8 || (length < 12 && classCount <= 1) {
            return .weak
        }
        if length >= 16 && classCount >= 4 {
            return .strong
        }
        return .medium
    }

    public var label: String {
        switch self {
        case .weak: return "Weak"
        case .medium: return "Medium"
        case .strong: return "Strong"
        }
    }
}

public enum PasswordGenerator {
    private static let lowercase = "abcdefghijklmnopqrstuvwxyz"
    private static let uppercase = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    private static let digits = "0123456789"
    private static let symbols = "!@#$%^&*-_+=?"

    public static func generate(length: Int = 24) -> String {
        let charset = lowercase + uppercase + digits + symbols
        var bytes = (0..<length).map { _ in UInt8.random(in: .min ... .max) }

        var chars: [Character] = [
            lowercase.randomChar(using: &bytes, at: 0),
            uppercase.randomChar(using: &bytes, at: 4),
            digits.randomChar(using: &bytes, at: 8),
            symbols.randomChar(using: &bytes, at: 12)
        ]

        for i in 4..<length {
            let idx = Int(bytes[i]) % charset.count
            let pos = charset.index(charset.startIndex, offsetBy: idx)
            chars.append(charset[pos])
        }

        chars.shuffle()
        return String(chars)
    }
}

private extension String {
    public func randomChar(using bytes: inout [UInt8], at offset: Int) -> Character {
        let idx = Int(bytes[offset]) % count
        return self[self.index(startIndex, offsetBy: idx)]
    }
}

// MARK: - TOTP

public enum TOTPAlgorithm: String, Codable, CaseIterable {
    case sha1 = "SHA-1"
    case sha256 = "SHA-256"
    case sha512 = "SHA-512"

    public var hashFunction: any HashFunction.Type {
        switch self {
        case .sha1: return Insecure.SHA1.self
        case .sha256: return SHA256.self
        case .sha512: return SHA512.self
        }
    }
}

public enum TOTPGenerator {
    public static func generate(secret base32: String, algorithm: TOTPAlgorithm = .sha1,
                         digits: Int = 6, timeStep: Int = 30) -> String? {
        guard let keyData = base32Decode(base32) else { return nil }
        let counter = UInt64(Date().timeIntervalSince1970) / UInt64(timeStep)
        var bigCounter = counter.bigEndian
        let counterData = Data(bytes: &bigCounter, count: MemoryLayout<UInt64>.size)

        let hash: Data
        switch algorithm {
        case .sha1:
            hash = Data(HMAC<Insecure.SHA1>.authenticationCode(for: counterData, using: SymmetricKey(data: keyData)))
        case .sha256:
            hash = Data(HMAC<SHA256>.authenticationCode(for: counterData, using: SymmetricKey(data: keyData)))
        case .sha512:
            hash = Data(HMAC<SHA512>.authenticationCode(for: counterData, using: SymmetricKey(data: keyData)))
        }

        let offset = Int(hash.last! & 0x0f)
        let binCode = (UInt32(hash[offset] & 0x7f) << 24)
            | (UInt32(hash[offset + 1]) << 16)
            | (UInt32(hash[offset + 2]) << 8)
            | UInt32(hash[offset + 3])
        let otp = binCode % UInt32(pow(10.0, Double(digits)))
        return String(format: "%0\(digits)d", otp)
    }

    /// Remaining seconds in the current time step.
    public static func remainingSeconds(timeStep: Int = 30) -> Int {
        timeStep - (Int(Date().timeIntervalSince1970) % timeStep)
    }

    /// Fraction of the current time-step window remaining (0.0–1.0).
    public static func remainingFraction(timeStep: Int = 30) -> Double {
        Double(remainingSeconds(timeStep: timeStep)) / Double(timeStep)
    }

    // MARK: - Base32

    private static let base32Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

    public static func base32Decode(_ string: String) -> Data? {
        let cleaned = string.uppercased().replacingOccurrences(of: "=", with: "").filter { base32Alphabet.contains($0) }
        guard !cleaned.isEmpty else { return nil }

        var bits = 0
        var value = 0
        var result = Data()

        for char in cleaned {
            guard let idx = base32Alphabet.firstIndex(of: char) else { return nil }
            // Only the low 12 bits can ever be pending (bits is at most 12
            // before extraction), so mask them explicitly. This keeps the
            // accumulator bounded no matter how long the secret is instead of
            // relying on signed shift overflow semantics.
            value = ((value << 5) | base32Alphabet.distance(from: base32Alphabet.startIndex, to: idx)) & 0xFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                result.append(UInt8((value >> bits) & 0xff))
            }
        }
        return result.isEmpty ? nil : result
    }
}

// MARK: - Sort

public enum KeyManSortOrder: String, Codable, CaseIterable {
    case updatedAtDesc
    case nameAsc
    case nameDesc
    case createdAtDesc
    case mostUsed

    public var label: String {
        switch self {
        case .updatedAtDesc: return "Recently Updated"
        case .nameAsc: return "Name A–Z"
        case .nameDesc: return "Name Z–A"
        case .createdAtDesc: return "Recently Created"
        case .mostUsed: return "Most Used"
        }
    }
}

// MARK: - Secret History

public struct SecretEntry: Codable, Equatable {
    public var secret: String
    public var changedAt: Date

    public init(secret: String, changedAt: Date) {
        self.secret = secret
        self.changedAt = changedAt
    }
}

// MARK: - API Key Entry

/// One stored API key inside an API-key credential. `reference` is an optional
/// user-supplied label; secrets live inside the encrypted vault payload.
public struct APIKeyEntry: Codable, Equatable, Identifiable {
    public var id: UUID
    public var reference: String?
    public var secret: String

    public init(id: UUID = UUID(), reference: String? = nil, secret: String) {
        self.id = id
        self.reference = Self.normalizedReference(reference)
        self.secret = secret
    }

    public static func normalizedReference(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Display label: the reference when present, otherwise a stable positional label.
    public func displayLabel(position: Int) -> String {
        reference ?? "Key \(position)"
    }
}

// MARK: - Credential Item

public struct CredentialItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var kind: String
    public var title: String
    public var account: String
    public var notes: String
    /// Tags stored as a JSON array. Decode supports legacy comma-separated string.
    public var tags: [String]
    public var baseURL: String?
    public var model: String?
    public var models: [String]
    /// Canonical API-key entries for API-key credentials. Absent/nil on legacy
    /// records (and on non-API kinds); see decoding/normalization rules.
    public var apiKeys: [APIKeyEntry]?
    public var secret: String?
    public var secretID: String
    public var createdAt: Date
    public var updatedAt: Date

    // TOTP
    public var totpSecret: String?
    public var totpAlgorithm: TOTPAlgorithm

    // Favorites
    public var isFavorite: Bool

    // Audit
    public var lastViewedAt: Date?
    public var lastCopiedAt: Date?
    public var viewCount: Int
    public var copyCount: Int

    // History
    public var secretHistory: [SecretEntry]

    private var cachedSearchText: String?

    public var searchableText: String {
        if let cachedSearchText { return cachedSearchText }
        let tagText = tags.joined(separator: " ")
        let modelText = ([model ?? ""] + models).joined(separator: " ")
        let keyReferenceText = (apiKeys ?? []).compactMap { $0.reference }.joined(separator: " ")
        let value = [kind, title, account, notes, tagText, baseURL ?? "", modelText, keyReferenceText]
            .joined(separator: " ")
            .lowercased()
        return value
    }

    /// Normalizes API-key credentials to canonical entries.
    /// - Explicit `apiKeys` (even empty) is canonical and returned as-is.
    /// - Otherwise a non-empty legacy `secret` becomes a single entry,
    ///   reusing a UUID-form legacy `secretID` as its stable identity.
    public func normalizedAPIKeys() -> [APIKeyEntry]? {
        if let apiKeys { return apiKeys }
        guard kind == CredentialKind.apiKey.rawValue, let secret, !secret.isEmpty else { return nil }
        let legacyID = UUID(uuidString: secretID) ?? UUID()
        return [APIKeyEntry(id: legacyID, reference: nil, secret: secret)]
    }

    /// First stored key value, for quick-copy and legacy single-secret fallback.
    public var primaryAPIKey: String? {
        guard kind == CredentialKind.apiKey.rawValue else { return secret }
        if let keys = apiKeys {
            return keys.first(where: { !$0.secret.isEmpty })?.secret
        }
        return secret
    }

    /// Display labels for stored keys, positional for unnamed entries.
    public var apiKeyLabels: [(entry: APIKeyEntry, label: String)] {
        guard let keys = apiKeys else { return [] }
        return keys.enumerated().map { index, entry in
            (entry, entry.displayLabel(position: index + 1))
        }
    }

    public enum CodingKeys: String, CodingKey {
        case id, kind, title, account, notes, tags, baseURL, model, models, apiKeys, secret, secretID,
             createdAt, updatedAt, totpSecret, totpAlgorithm, isFavorite,
             lastViewedAt, lastCopiedAt, viewCount, copyCount, secretHistory
    }

    public init(
        id: UUID,
        kind: String,
        title: String,
        account: String,
        notes: String,
        tags: [String] = [],
        baseURL: String? = nil,
        model: String? = nil,
        models: [String] = [],
        apiKeys: [APIKeyEntry]? = nil,
        secret: String? = nil,
        secretID: String,
        createdAt: Date,
        updatedAt: Date,
        totpSecret: String? = nil,
        totpAlgorithm: TOTPAlgorithm = .sha1,
        isFavorite: Bool = false,
        lastViewedAt: Date? = nil,
        lastCopiedAt: Date? = nil,
        viewCount: Int = 0,
        copyCount: Int = 0,
        secretHistory: [SecretEntry] = []
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.account = account
        self.notes = notes
        self.tags = tags
        self.baseURL = baseURL
        self.model = model
        self.models = CredentialItem.normalizedModels(models, legacyModel: model)
        self.apiKeys = apiKeys
        self.secret = secret
        self.secretID = secretID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.totpSecret = totpSecret
        self.totpAlgorithm = totpAlgorithm
        self.isFavorite = isFavorite
        self.lastViewedAt = lastViewedAt
        self.lastCopiedAt = lastCopiedAt
        self.viewCount = viewCount
        self.copyCount = copyCount
        self.secretHistory = secretHistory
        self.cachedSearchText = nil // computed lazily
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(String.self, forKey: .kind)
        title = try c.decode(String.self, forKey: .title)
        account = try c.decode(String.self, forKey: .account)
        notes = try c.decode(String.self, forKey: .notes)

        // Tags: backward-compat decode from String or [String]
        if let tagArray = try? c.decode([String].self, forKey: .tags) {
            tags = tagArray
        } else if let tagString = try? c.decode(String.self, forKey: .tags) {
            tags = tagString
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        } else {
            tags = []
        }

        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        models = CredentialItem.normalizedModels(
            try c.decodeIfPresent([String].self, forKey: .models) ?? [],
            legacyModel: model
        )
        // Canonical array wins whenever explicitly present, even if empty.
        if c.contains(.apiKeys) {
            apiKeys = try c.decodeIfPresent([APIKeyEntry].self, forKey: .apiKeys)
        } else {
            apiKeys = nil
        }
        secret = try c.decodeIfPresent(String.self, forKey: .secret)
        secretID = try c.decode(String.self, forKey: .secretID)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        totpSecret = try c.decodeIfPresent(String.self, forKey: .totpSecret)
        totpAlgorithm = try c.decodeIfPresent(TOTPAlgorithm.self, forKey: .totpAlgorithm) ?? .sha1
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        lastViewedAt = try c.decodeIfPresent(Date.self, forKey: .lastViewedAt)
        lastCopiedAt = try c.decodeIfPresent(Date.self, forKey: .lastCopiedAt)
        viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        copyCount = try c.decodeIfPresent(Int.self, forKey: .copyCount) ?? 0
        secretHistory = try c.decodeIfPresent([SecretEntry].self, forKey: .secretHistory) ?? []
        cachedSearchText = nil
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(title, forKey: .title)
        try c.encode(account, forKey: .account)
        try c.encode(notes, forKey: .notes)
        try c.encode(tags, forKey: .tags)
        try c.encodeIfPresent(baseURL, forKey: .baseURL)
        try c.encodeIfPresent(model, forKey: .model)
        if !models.isEmpty { try c.encode(models, forKey: .models) }
        try c.encodeIfPresent(apiKeys, forKey: .apiKeys)
        try c.encodeIfPresent(secret, forKey: .secret)
        try c.encode(secretID, forKey: .secretID)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encodeIfPresent(totpSecret, forKey: .totpSecret)
        if totpAlgorithm != .sha1 { try c.encode(totpAlgorithm, forKey: .totpAlgorithm) }
        if isFavorite { try c.encode(isFavorite, forKey: .isFavorite) }
        try c.encodeIfPresent(lastViewedAt, forKey: .lastViewedAt)
        try c.encodeIfPresent(lastCopiedAt, forKey: .lastCopiedAt)
        if viewCount > 0 { try c.encode(viewCount, forKey: .viewCount) }
        if copyCount > 0 { try c.encode(copyCount, forKey: .copyCount) }
        if !secretHistory.isEmpty { try c.encode(secretHistory, forKey: .secretHistory) }
    }

    public static func == (lhs: CredentialItem, rhs: CredentialItem) -> Bool {
        lhs.id == rhs.id
            && lhs.kind == rhs.kind
            && lhs.title == rhs.title
            && lhs.account == rhs.account
            && lhs.notes == rhs.notes
            && lhs.tags == rhs.tags
            && lhs.baseURL == rhs.baseURL
            && lhs.model == rhs.model
            && lhs.models == rhs.models
            && lhs.apiKeys == rhs.apiKeys
            && lhs.secret == rhs.secret
            && lhs.secretID == rhs.secretID
            && lhs.createdAt == rhs.createdAt
            && lhs.updatedAt == rhs.updatedAt
            && lhs.totpSecret == rhs.totpSecret
            && lhs.totpAlgorithm == rhs.totpAlgorithm
            && lhs.isFavorite == rhs.isFavorite
            && lhs.lastViewedAt == rhs.lastViewedAt
            && lhs.lastCopiedAt == rhs.lastCopiedAt
            && lhs.viewCount == rhs.viewCount
            && lhs.copyCount == rhs.copyCount
            && lhs.secretHistory == rhs.secretHistory
    }

    public var displayModels: [String] {
        Self.normalizedModels(models, legacyModel: model)
    }

    private static func normalizedModels(_ values: [String], legacyModel: String?) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values + [legacyModel ?? ""] {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}

// MARK: - Draft

/// One editable API-key row in the credential editor. Existing rows carry a
/// stable `existingID`; an empty `replacementSecret` means "keep the stored
/// value" for existing rows and must be non-empty for new rows.
public struct APIKeyEditorRow: Equatable, Identifiable {
    public var id: UUID
    public var existingID: UUID?
    public var reference: String
    public var replacementSecret: String

    public init(existingID: UUID? = nil, reference: String = "", replacementSecret: String = "") {
        self.id = existingID ?? UUID()
        self.existingID = existingID
        self.reference = reference
        self.replacementSecret = replacementSecret
    }

    public var isNew: Bool { existingID == nil }
}

public struct CredentialDraft: Equatable {
    public var kind: String
    public var title: String
    public var account: String
    public var secret: String
    public var notes: String
    public var tags: String
    public var baseURL: String
    public var model: String
    public var models: [String]
    /// Stable per-key editor rows for API-key credentials.
    public var apiKeyRows: [APIKeyEditorRow]
    public var totpSecret: String
    public var totpAlgorithm: TOTPAlgorithm
    public var isFavorite: Bool
    public var editingItemID: UUID?

    public init(
        kind: String,
        title: String,
        account: String,
        secret: String,
        notes: String,
        tags: String,
        baseURL: String,
        model: String,
        models: [String] = [],
        apiKeyRows: [APIKeyEditorRow] = [],
        totpSecret: String,
        totpAlgorithm: TOTPAlgorithm,
        isFavorite: Bool,
        editingItemID: UUID? = nil
    ) {
        self.kind = kind
        self.title = title
        self.account = account
        self.secret = secret
        self.notes = notes
        self.tags = tags
        self.baseURL = baseURL
        self.model = model
        let trimmedModels = models.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let legacyModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.models = trimmedModels.isEmpty ? (legacyModel.isEmpty ? [""] : [legacyModel]) : trimmedModels
        self.apiKeyRows = apiKeyRows
        self.totpSecret = totpSecret
        self.totpAlgorithm = totpAlgorithm
        self.isFavorite = isFavorite
        self.editingItemID = editingItemID
    }
}

// MARK: - Vault Settings

public struct VaultSettings: Codable, Equatable {
    public var backupFolderPath: String?
    public var autoLockSeconds: Int
    public var clipboardClearSeconds: Int
    public var customCategories: [String]
    public var sortOrder: KeyManSortOrder
    public var recoverySeedHash: Data?
    public var breachCheckEnabled: Bool
    public var lastBreachCheck: Date?
    public var icloudSyncEnabled: Bool
    public var touchIDEnabled: Bool
    public var themeMode: ThemeMode

    public static let defaults = VaultSettings(
        backupFolderPath: nil,
        autoLockSeconds: 600,
        clipboardClearSeconds: 30,
        customCategories: CredentialKind.builtInCases.map { $0.rawValue },
        sortOrder: .updatedAtDesc,
        recoverySeedHash: nil,
        breachCheckEnabled: false,
        lastBreachCheck: nil,
        icloudSyncEnabled: false,
        touchIDEnabled: false,
        themeMode: .system
    )

    enum CodingKeys: String, CodingKey {
        case backupFolderPath, autoLockSeconds, clipboardClearSeconds,
             customCategories, sortOrder, recoverySeedHash,
             breachCheckEnabled, lastBreachCheck, icloudSyncEnabled, touchIDEnabled,
             themeMode
    }

    public init(
        backupFolderPath: String? = nil,
        autoLockSeconds: Int = 600,
        clipboardClearSeconds: Int = 30,
        customCategories: [String] = CredentialKind.builtInCases.map { $0.rawValue },
        sortOrder: KeyManSortOrder = .updatedAtDesc,
        recoverySeedHash: Data? = nil,
        breachCheckEnabled: Bool = false,
        lastBreachCheck: Date? = nil,
        icloudSyncEnabled: Bool = false,
        touchIDEnabled: Bool = false,
        themeMode: ThemeMode = .system
    ) {
        self.backupFolderPath = backupFolderPath
        self.autoLockSeconds = autoLockSeconds
        self.clipboardClearSeconds = clipboardClearSeconds
        self.customCategories = customCategories
        self.sortOrder = sortOrder
        self.recoverySeedHash = recoverySeedHash
        self.breachCheckEnabled = breachCheckEnabled
        self.lastBreachCheck = lastBreachCheck
        self.icloudSyncEnabled = icloudSyncEnabled
        self.touchIDEnabled = touchIDEnabled
        self.themeMode = themeMode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        backupFolderPath = try c.decodeIfPresent(String.self, forKey: .backupFolderPath)
        autoLockSeconds = try c.decodeIfPresent(Int.self, forKey: .autoLockSeconds) ?? 600
        clipboardClearSeconds = try c.decodeIfPresent(Int.self, forKey: .clipboardClearSeconds) ?? 30
        customCategories = try c.decodeIfPresent([String].self, forKey: .customCategories)
            ?? CredentialKind.builtInCases.map { $0.rawValue }
        sortOrder = try c.decodeIfPresent(KeyManSortOrder.self, forKey: .sortOrder) ?? .updatedAtDesc
        recoverySeedHash = try c.decodeIfPresent(Data.self, forKey: .recoverySeedHash)
        breachCheckEnabled = try c.decodeIfPresent(Bool.self, forKey: .breachCheckEnabled) ?? false
        lastBreachCheck = try c.decodeIfPresent(Date.self, forKey: .lastBreachCheck)
        icloudSyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .icloudSyncEnabled) ?? false
        touchIDEnabled = try c.decodeIfPresent(Bool.self, forKey: .touchIDEnabled) ?? false
        themeMode = try c.decodeIfPresent(ThemeMode.self, forKey: .themeMode) ?? .system
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(backupFolderPath, forKey: .backupFolderPath)
        try c.encode(autoLockSeconds, forKey: .autoLockSeconds)
        try c.encode(clipboardClearSeconds, forKey: .clipboardClearSeconds)
        try c.encode(customCategories, forKey: .customCategories)
        if sortOrder != .updatedAtDesc { try c.encode(sortOrder, forKey: .sortOrder) }
        try c.encodeIfPresent(recoverySeedHash, forKey: .recoverySeedHash)
        if breachCheckEnabled { try c.encode(breachCheckEnabled, forKey: .breachCheckEnabled) }
        try c.encodeIfPresent(lastBreachCheck, forKey: .lastBreachCheck)
        if icloudSyncEnabled { try c.encode(icloudSyncEnabled, forKey: .icloudSyncEnabled) }
        if touchIDEnabled { try c.encode(touchIDEnabled, forKey: .touchIDEnabled) }
        if themeMode != .system { try c.encode(themeMode, forKey: .themeMode) }
    }
}

// MARK: - Vault Payload

public enum ThemeMode: String, Codable, Equatable, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
}

public struct VaultPayload: Codable, Equatable {
    public var version: Int
    public var createdAt: Date
    public var updatedAt: Date
    public var items: [CredentialItem]
    public var settings: VaultSettings

    public init(version: Int, createdAt: Date, updatedAt: Date, items: [CredentialItem], settings: VaultSettings) {
        self.version = version
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.items = items
        self.settings = settings
    }

    public static func empty() -> VaultPayload {
        VaultPayload(
            version: 1,
            createdAt: Date(),
            updatedAt: Date(),
            items: [],
            settings: .defaults
        )
    }
}

public struct BackupSecret: Codable, Equatable {
    public var itemID: UUID
    public var secret: String

    public init(itemID: UUID, secret: String) {
        self.itemID = itemID
        self.secret = secret
    }
}

public struct BackupPayload: Codable, Equatable {
    public var version: Int
    public var exportedAt: Date
    public var vault: VaultPayload
    public var secrets: [BackupSecret]

    public init(version: Int, exportedAt: Date, vault: VaultPayload, secrets: [BackupSecret]) {
        self.version = version
        self.exportedAt = exportedAt
        self.vault = vault
        self.secrets = secrets
    }
}

// MARK: - BIP39 Recovery

/// BIP39 English wordlist — 2048 words. Embedded as a compile-time constant.
public enum RecoveryPhrase {
    public static let wordlist: [String] = [
        "abandon", "ability", "able", "about", "above", "absent", "absorb", "abstract",
        "absurd", "abuse", "access", "accident", "account", "accuse", "achieve", "acid",
        "acoustic", "acquire", "across", "act", "action", "actor", "actress", "actual",
        "adapt", "add", "addict", "address", "adjust", "admit", "adult", "advance",
        "advice", "aerobic", "affair", "afford", "afraid", "africa", "after", "again",
        "age", "agent", "agree", "ahead", "aim", "air", "airport", "aisle",
        "alarm", "album", "alcohol", "alert", "alien", "all", "alley", "allow",
        "almost", "alone", "alpha", "already", "also", "alter", "always", "amateur",
        "amazing", "among", "amount", "amused", "analyst", "anchor", "ancient", "anger",
        "angle", "angry", "animal", "ankle", "announce", "annual", "another", "answer",
        "antenna", "antique", "anxiety", "any", "apart", "apology", "appear", "apple",
        "approve", "april", "arch", "arctic", "area", "arena", "argue", "arm",
        "armed", "armor", "army", "around", "arrange", "arrest", "arrive", "arrow",
        "art", "artefact", "artist", "artwork", "ask", "aspect", "assault", "asset",
        "assist", "assume", "asthma", "athlete", "atom", "attack", "attend", "attitude",
        "attract", "auction", "audit", "august", "aunt", "author", "auto", "autumn",
        "average", "avocado", "avoid", "awake", "aware", "away", "awesome", "awful",
        "awkward", "axis", "baby", "bachelor", "bacon", "badge", "bag", "balance",
        "balcony", "ball", "bamboo", "banana", "banner", "bar", "barely", "bargain",
        "barrel", "base", "basic", "basket", "battle", "beach", "bean", "beauty",
        "because", "become", "beef", "before", "begin", "behave", "behind", "believe",
        "below", "belt", "bench", "benefit", "best", "betray", "better", "between",
        "beyond", "bicycle", "bid", "bike", "bind", "biology", "bird", "birth",
        "bitter", "black", "blade", "blame", "blanket", "blast", "bleak", "bless",
        "blind", "blood", "blossom", "blouse", "blue", "blur", "blush", "board",
        "boat", "body", "boil", "bomb", "bone", "bonus", "book", "boost",
        "border", "boring", "borrow", "boss", "bottom", "bounce", "box", "boy",
        "bracket", "brain", "brand", "brass", "brave", "bread", "breeze", "brick",
        "bridge", "brief", "bright", "bring", "brisk", "broccoli", "broken", "bronze",
        "broom", "brother", "brown", "brush", "bubble", "buddy", "budget", "buffalo",
        "build", "bulb", "bulk", "bullet", "bundle", "bunker", "burden", "burger",
        "burst", "bus", "business", "busy", "butter", "buyer", "buzz", "cabbage",
        "cabin", "cable", "cactus", "cage", "cake", "call", "calm", "camera",
        "camp", "can", "canal", "cancel", "candy", "cannon", "canoe", "canvas",
        "canyon", "capable", "capital", "captain", "car", "carbon", "card", "cargo",
        "carpet", "carry", "cart", "case", "cash", "casino", "castle", "casual",
        "cat", "catalog", "catch", "category", "cattle", "caught", "cause", "caution",
        "cave", "ceiling", "celery", "cement", "census", "century", "cereal", "certain",
        "chair", "chalk", "champion", "change", "chaos", "chapter", "charge", "chase",
        "chat", "cheap", "check", "cheese", "chef", "cherry", "chest", "chicken",
        "chief", "child", "chimney", "choice", "choose", "chronic", "chuckle", "chunk",
        "churn", "cigar", "cinnamon", "circle", "citizen", "city", "civil", "claim",
        "clap", "clarify", "claw", "clay", "clean", "clerk", "clever", "click",
        "client", "cliff", "climb", "clinic", "clip", "clock", "clog", "close",
        "cloth", "cloud", "clown", "club", "clump", "cluster", "clutch", "coach",
        "coast", "coconut", "code", "coffee", "coil", "coin", "collect", "color",
        "column", "combine", "come", "comfort", "comic", "common", "company", "concert",
        "conduct", "confirm", "congress", "connect", "consider", "control", "convince", "cook",
        "cool", "copper", "copy", "coral", "core", "corn", "correct", "cost",
        "cotton", "couch", "country", "couple", "course", "cousin", "cover", "coyote",
        "crack", "cradle", "craft", "cram", "crane", "crash", "crater", "crawl",
        "crazy", "cream", "credit", "creek", "crew", "cricket", "crime", "crisp",
        "critic", "crop", "cross", "crouch", "crowd", "crucial", "cruel", "cruise",
        "crumble", "crunch", "crush", "cry", "crystal", "cube", "culture", "cup",
        "cupboard", "curious", "current", "curtain", "curve", "cushion", "custom", "cute",
        "cycle", "dad", "damage", "damp", "dance", "danger", "daring", "dash",
        "daughter", "dawn", "day", "deal", "debate", "debris", "decade", "december",
        "decide", "decline", "decorate", "decrease", "deer", "defense", "define", "defy",
        "degree", "delay", "deliver", "demand", "demise", "denial", "dentist", "deny",
        "depart", "depend", "deposit", "depth", "deputy", "derive", "describe", "desert",
        "design", "desk", "despair", "destroy", "detail", "detect", "develop", "device",
        "devote", "diagram", "dial", "diamond", "diary", "dice", "diesel", "diet",
        "differ", "digital", "dignity", "dilemma", "dinner", "dinosaur", "direct", "dirt",
        "disagree", "discover", "disease", "dish", "dismiss", "disorder", "display", "distance",
        "divert", "divide", "divorce", "dizzy", "doctor", "document", "dog", "doll",
        "dolphin", "domain", "donate", "donkey", "donor", "door", "dose", "double",
        "dove", "draft", "dragon", "drama", "drastic", "draw", "dream", "dress",
        "drift", "drill", "drink", "drip", "drive", "drop", "drum", "dry",
        "duck", "dumb", "dune", "during", "dust", "dutch", "duty", "dwarf",
        "dynamic", "eager", "eagle", "early", "earn", "earth", "easily", "east",
        "easy", "echo", "ecology", "economy", "edge", "edit", "educate", "effort",
        "egg", "eight", "either", "elbow", "elder", "electric", "elegant", "element",
        "elephant", "elevator", "elite", "else", "embark", "embody", "embrace", "emerge",
        "emotion", "employ", "empower", "empty", "enable", "enact", "end", "endless",
        "endorse", "enemy", "energy", "enforce", "engage", "engine", "enhance", "enjoy",
        "enlist", "enough", "enrich", "enroll", "ensure", "enter", "entire", "entry",
        "envelope", "episode", "equal", "equip", "era", "erase", "erode", "erosion",
        "error", "erupt", "escape", "essay", "essence", "estate", "eternal", "ethics",
        "evidence", "evil", "evoke", "evolve", "exact", "example", "excess", "exchange",
        "excite", "exclude", "excuse", "execute", "exercise", "exhaust", "exhibit", "exile",
        "exist", "exit", "exotic", "expand", "expect", "expire", "explain", "expose",
        "express", "extend", "extra", "eye", "eyebrow", "fabric", "face", "faculty",
        "fade", "faint", "faith", "fall", "false", "fame", "family", "famous",
        "fan", "fancy", "fantasy", "farm", "fashion", "fat", "fatal", "father",
        "fatigue", "fault", "favorite", "feature", "february", "federal", "fee", "feed",
        "feel", "female", "fence", "festival", "fetch", "fever", "few", "fiber",
        "fiction", "field", "figure", "file", "film", "filter", "final", "find",
        "fine", "finger", "finish", "fire", "firm", "first", "fiscal", "fish",
        "fit", "fitness", "fix", "flag", "flame", "flash", "flat", "flavor",
        "flee", "flight", "flip", "float", "flock", "floor", "flower", "fluid",
        "flush", "fly", "foam", "focus", "fog", "foil", "fold", "follow",
        "food", "foot", "force", "forest", "forget", "fork", "fortune", "forum",
        "forward", "fossil", "foster", "found", "fox", "fragile", "frame", "frequent",
        "fresh", "friend", "fringe", "frog", "front", "frost", "frown", "frozen",
        "fruit", "fuel", "fun", "funny", "furnace", "fury", "future", "gadget",
        "gain", "galaxy", "gallery", "game", "gap", "garage", "garbage", "garden",
        "garlic", "garment", "gas", "gasp", "gate", "gather", "gauge", "gaze",
        "general", "genius", "genre", "gentle", "genuine", "gesture", "ghost", "giant",
        "gift", "giggle", "ginger", "giraffe", "girl", "give", "glad", "glance",
        "glare", "glass", "glide", "glimpse", "globe", "gloom", "glory", "glove",
        "glow", "glue", "goat", "goddess", "gold", "good", "goose", "gorilla",
        "gospel", "gossip", "govern", "gown", "grab", "grace", "grain", "grant",
        "grape", "grass", "gravity", "great", "green", "grid", "grief", "grit",
        "grocery", "group", "grow", "grunt", "guard", "guess", "guide", "guilt",
        "guitar", "gun", "gym", "habit", "hair", "half", "hammer", "hamster",
        "hand", "happy", "harbor", "hard", "harsh", "harvest", "hat", "have",
        "hawk", "hazard", "head", "health", "heart", "heavy", "hedgehog", "height",
        "hello", "helmet", "help", "hen", "hero", "hidden", "high", "hill",
        "hint", "hip", "hire", "history", "hobby", "hockey", "hold", "hole",
        "holiday", "hollow", "home", "honey", "hood", "hope", "horn", "horror",
        "horse", "hospital", "host", "hotel", "hour", "hover", "hub", "huge",
        "human", "humble", "humor", "hundred", "hunt", "hurdle", "hurry", "hurt",
        "husband", "hybrid", "ice", "icon", "idea", "identify", "idle", "ignore",
        "ill", "illegal", "illness", "image", "imitate", "immense", "immune", "impact",
        "impose", "improve", "impulse", "inch", "include", "income", "increase", "index",
        "indicate", "indoor", "industry", "infant", "inflict", "inform", "inhale", "inherit",
        "initial", "inject", "injury", "inmate", "inner", "innocent", "input", "inquiry",
        "insane", "insect", "inside", "inspire", "install", "intact", "interest", "into",
        "invest", "invite", "involve", "iron", "island", "isolate", "issue", "item",
        "ivory", "jacket", "jaguar", "jar", "jazz", "jealous", "jeans", "jelly",
        "jewel", "job", "join", "joke", "journey", "joy", "judge", "juice",
        "jump", "jungle", "junior", "junk", "just", "kangaroo", "keen", "keep",
        "ketchup", "key", "kick", "kid", "kidney", "kind", "kingdom", "kiss",
        "kit", "kitchen", "kite", "kitten", "kiwi", "knee", "knife", "knock",
        "know", "lab", "label", "labor", "ladder", "lady", "lake", "lamp",
        "language", "laptop", "large", "later", "latin", "laugh", "laundry", "lava",
        "law", "lawn", "lawsuit", "layer", "lazy", "leader", "leaf", "learn",
        "leave", "lecture", "left", "leg", "legal", "legend", "leisure", "lemon",
        "lend", "length", "lens", "leopard", "lesson", "letter", "level", "liar",
        "liberty", "library", "license", "life", "lift", "light", "like", "limb",
        "limit", "link", "lion", "liquid", "list", "little", "live", "lizard",
        "load", "loan", "lobster", "local", "lock", "logic", "lonely", "long",
        "loop", "lottery", "loud", "lounge", "love", "loyal", "lucky", "luggage",
        "lumber", "lunar", "lunch", "luxury", "lyrics", "machine", "mad", "magic",
        "magnet", "maid", "mail", "main", "major", "make", "mammal", "man",
        "manage", "mandate", "mango", "mansion", "manual", "maple", "marble", "march",
        "margin", "marine", "market", "marriage", "mask", "mass", "master", "match",
        "material", "math", "matrix", "matter", "maximum", "maze", "meadow", "mean",
        "measure", "meat", "mechanic", "medal", "media", "melody", "melt", "member",
        "memory", "mention", "menu", "mercy", "merge", "merit", "merry", "mesh",
        "message", "metal", "method", "middle", "midnight", "milk", "million", "mimic",
        "mind", "minimum", "minor", "minute", "miracle", "mirror", "misery", "miss",
        "mistake", "mix", "mixed", "mixture", "mobile", "model", "modify", "mom",
        "moment", "monitor", "monkey", "monster", "month", "moon", "moral", "more",
        "morning", "mosquito", "mother", "motion", "motor", "mountain", "mouse", "move",
        "movie", "much", "muffin", "mule", "multiply", "muscle", "museum", "mushroom",
        "music", "must", "mutual", "myself", "mystery", "myth", "naive", "name",
        "napkin", "narrow", "nasty", "nation", "nature", "near", "neck", "need",
        "negative", "neglect", "neither", "nephew", "nerve", "nest", "net", "network",
        "neutral", "never", "news", "next", "nice", "night", "noble", "noise",
        "nominee", "noodle", "normal", "north", "nose", "notable", "note", "nothing",
        "notice", "novel", "now", "nuclear", "number", "nurse", "nut", "oak",
        "obey", "object", "oblige", "obscure", "observe", "obtain", "obvious", "occur",
        "ocean", "october", "odor", "off", "offer", "office", "often", "oil",
        "okay", "old", "olive", "olympic", "omit", "once", "one", "onion",
        "online", "only", "open", "opera", "opinion", "oppose", "option", "orange",
        "orbit", "orchard", "order", "ordinary", "organ", "orient", "original", "orphan",
        "ostrich", "other", "outdoor", "outer", "output", "outside", "oval", "oven",
        "over", "own", "owner", "oxygen", "oyster", "ozone", "pact", "paddle",
        "page", "pair", "palace", "palm", "panda", "panel", "panic", "panther",
        "paper", "parade", "parent", "park", "parrot", "party", "pass", "patch",
        "path", "patient", "patrol", "pattern", "pause", "pave", "payment", "peace",
        "peanut", "pear", "peasant", "pelican", "pen", "penalty", "pencil", "people",
        "pepper", "perfect", "permit", "person", "pet", "phone", "photo", "phrase",
        "physical", "piano", "picnic", "picture", "piece", "pig", "pigeon", "pill",
        "pilot", "pink", "pioneer", "pipe", "pistol", "pitch", "pizza", "place",
        "planet", "plastic", "plate", "play", "please", "pledge", "pluck", "plug",
        "plunge", "poem", "poet", "point", "polar", "pole", "police", "pond",
        "pony", "pool", "popular", "portion", "position", "possible", "post", "potato",
        "pottery", "poverty", "powder", "power", "practice", "praise", "predict", "prefer",
        "prepare", "present", "pretty", "prevent", "price", "pride", "primary", "print",
        "priority", "prison", "private", "prize", "problem", "process", "produce", "profit",
        "program", "project", "promote", "proof", "property", "prosper", "protect", "proud",
        "provide", "public", "pudding", "pull", "pulp", "pulse", "pumpkin", "punch",
        "pupil", "puppy", "purchase", "purity", "purpose", "purse", "push", "put",
        "puzzle", "pyramid", "quality", "quantum", "quarter", "question", "quick", "quit",
        "quiz", "quote", "rabbit", "raccoon", "race", "rack", "radar", "radio",
        "rail", "rain", "raise", "rally", "ramp", "ranch", "random", "range",
        "rapid", "rare", "rate", "rather", "raven", "raw", "razor", "ready",
        "real", "reason", "rebel", "rebuild", "recall", "receive", "recipe", "record",
        "recycle", "reduce", "reflect", "reform", "refuse", "region", "regret", "regular",
        "reject", "relax", "release", "relief", "rely", "remain", "remember", "remind",
        "remove", "render", "renew", "rent", "reopen", "repair", "repeat", "replace",
        "report", "require", "rescue", "resemble", "resist", "resource", "response", "result",
        "retire", "retreat", "return", "reunion", "reveal", "review", "reward", "rhythm",
        "rib", "ribbon", "rice", "rich", "ride", "ridge", "rifle", "right",
        "rigid", "ring", "riot", "ripple", "risk", "ritual", "rival", "river",
        "road", "roast", "robot", "robust", "rocket", "romance", "roof", "rookie",
        "room", "rose", "rotate", "rough", "round", "route", "royal", "rubber",
        "rude", "rug", "rule", "run", "runway", "rural", "sad", "saddle",
        "sadness", "safe", "sail", "salad", "salmon", "salon", "salt", "salute",
        "same", "sample", "sand", "satisfy", "satoshi", "sauce", "sausage", "save",
        "say", "scale", "scan", "scare", "scatter", "scene", "scheme", "school",
        "science", "scissors", "scorpion", "scout", "scrap", "screen", "script", "scrub",
        "sea", "search", "season", "seat", "second", "secret", "section", "security",
        "seed", "seek", "segment", "select", "sell", "seminar", "senior", "sense",
        "sentence", "series", "service", "session", "settle", "setup", "seven", "shadow",
        "shaft", "shallow", "share", "shed", "shell", "sheriff", "shield", "shift",
        "shine", "ship", "shiver", "shock", "shoe", "shoot", "shop", "short",
        "shoulder", "shove", "shrimp", "shrug", "shuffle", "shy", "sibling", "sick",
        "side", "siege", "sight", "sign", "silent", "silk", "silly", "silver",
        "similar", "simple", "since", "sing", "siren", "sister", "situate", "six",
        "size", "skate", "sketch", "ski", "skill", "skin", "skirt", "skull",
        "slab", "slam", "sleep", "slender", "slice", "slide", "slight", "slim",
        "slogan", "slot", "slow", "slush", "small", "smart", "smile", "smoke",
        "smooth", "snack", "snake", "snap", "sniff", "snow", "soap", "soccer",
        "social", "sock", "soda", "soft", "solar", "soldier", "solid", "solution",
        "solve", "someone", "song", "soon", "sorry", "sort", "soul", "sound",
        "soup", "source", "south", "space", "spare", "spatial", "spawn", "speak",
        "special", "speed", "spell", "spend", "sphere", "spice", "spider", "spike",
        "spin", "spirit", "split", "spoil", "sponsor", "spoon", "sport", "spot",
        "spray", "spread", "spring", "spy", "square", "squeeze", "squirrel", "stable",
        "stadium", "staff", "stage", "stairs", "stamp", "stand", "start", "state",
        "stay", "steak", "steel", "stem", "step", "stereo", "stick", "still",
        "sting", "stock", "stomach", "stone", "stool", "story", "stove", "strategy",
        "street", "strike", "strong", "struggle", "student", "stuff", "stumble", "style",
        "subject", "submit", "subway", "success", "such", "sudden", "suffer", "sugar",
        "suggest", "suit", "summer", "sun", "sunny", "sunset", "super", "supply",
        "supreme", "sure", "surface", "surge", "surprise", "surround", "survey", "suspect",
        "sustain", "swallow", "swamp", "swap", "swarm", "swear", "sweet", "swift",
        "swim", "swing", "switch", "sword", "symbol", "symptom", "syrup", "system",
        "table", "tackle", "tag", "tail", "talent", "talk", "tank", "tape",
        "target", "task", "taste", "tattoo", "taxi", "teach", "team", "tell",
        "ten", "tenant", "tennis", "tent", "term", "test", "text", "thank",
        "that", "theme", "then", "theory", "there", "they", "thing", "this",
        "thought", "three", "thrive", "throw", "thumb", "thunder", "ticket", "tide",
        "tiger", "tilt", "timber", "time", "tiny", "tip", "tired", "tissue",
        "title", "toast", "tobacco", "today", "toddler", "toe", "together", "toilet",
        "token", "tomato", "tomorrow", "tone", "tongue", "tonight", "tool", "tooth",
        "top", "topic", "topple", "torch", "tornado", "tortoise", "toss", "total",
        "tourist", "toward", "tower", "town", "toy", "track", "trade", "traffic",
        "tragic", "train", "transfer", "trap", "trash", "travel", "tray", "treat",
        "tree", "trend", "trial", "tribe", "trick", "trigger", "trim", "trip",
        "trophy", "trouble", "truck", "true", "truly", "trumpet", "trust", "truth",
        "try", "tube", "tuition", "tumble", "tuna", "tunnel", "turkey", "turn",
        "turtle", "twelve", "twenty", "twice", "twin", "twist", "two", "type",
        "typical", "ugly", "umbrella", "unable", "unaware", "uncle", "uncover", "under",
        "undo", "unfair", "unfold", "unhappy", "uniform", "unique", "unit", "universe",
        "unknown", "unlock", "until", "unusual", "unveil", "update", "upgrade", "uphold",
        "upon", "upper", "upset", "urban", "urge", "usage", "use", "used",
        "useful", "useless", "usual", "utility", "vacant", "vacuum", "vague", "valid",
        "valley", "valve", "van", "vanish", "vapor", "various", "vast", "vault",
        "vehicle", "velvet", "vendor", "venture", "venue", "verb", "verify", "version",
        "very", "vessel", "veteran", "viable", "vibrant", "vicious", "victory", "video",
        "view", "village", "vintage", "violin", "virtual", "virus", "visa", "visit",
        "visual", "vital", "vivid", "vocal", "voice", "void", "volcano", "volume",
        "vote", "voyage", "wage", "wagon", "wait", "walk", "wall", "walnut",
        "want", "warfare", "warm", "warrior", "wash", "wasp", "waste", "water",
        "wave", "way", "wealth", "weapon", "wear", "weasel", "weather", "web",
        "wedding", "weekend", "weird", "welcome", "west", "wet", "whale", "what",
        "wheat", "wheel", "when", "where", "whip", "whisper", "wide", "width",
        "wife", "wild", "will", "win", "window", "wine", "wing", "wink",
        "winner", "winter", "wire", "wisdom", "wise", "wish", "witness", "wolf",
        "woman", "wonder", "wood", "wool", "word", "work", "world", "worry",
        "worth", "wrap", "wreck", "wrestle", "wrist", "write", "wrong", "yard",
        "year", "yellow", "you", "young", "youth", "zebra", "zero", "zone",
        "zoo"
    ]

    /// Generate a 12-word BIP39 mnemonic from 128 bits of entropy.
    public static func generate() -> [String] {
        var bytes = (0..<16).map { _ in UInt8.random(in: .min ... .max) }
        let entropy = Data(bytes)
        // BIP39: checksum = first (entropy_bits / 32) bits of SHA-256(entropy)
        let hash = SHA256.hash(data: entropy)
        var withChecksum = entropy
        withChecksum.append(Data(hash).first!) // 8 bits of checksum for 128-bit entropy
        // Convert to 11-bit words
        var words: [String] = []
        var bits = 0
        var value = 0
        for byte in withChecksum {
            value = (value << 8) | Int(byte)
            bits += 8
            while bits >= 11 {
                bits -= 11
                let idx = (value >> bits) & 0x7ff
                words.append(wordlist[idx])
            }
        }
        // Should have consumed exactly 132 bits = 12 words
        while words.count < 12, bits > 0 {
            let idx = (value << (11 - bits)) & 0x7ff
            words.append(wordlist[idx])
            bits = 0
        }
        return Array(words.prefix(12))
    }

    /// Derive a 64-byte seed from a BIP39 mnemonic using PBKDF2-HMAC-SHA512.
    public static func seed(from words: [String]) -> Data? {
        let mnemonic = words.joined(separator: " ")
        guard let passwordData = mnemonic.data(using: .utf8) else { return nil }
        let salt = "mnemonic"
        guard let saltData = salt.data(using: .utf8) else { return nil }

        let keyLength = 64
        #if canImport(CommonCrypto)
        var derived = Data(repeating: 0, count: keyLength)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
            saltData.withUnsafeBytes { saltBytes in
                passwordData.withUnsafeBytes { passwordBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress,
                        passwordData.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        saltData.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512),
                        2048,
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        keyLength
                    )
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        return derived
        #else
        func hmacSHA512(key: Data, message: Data) -> Data {
            Data(HMAC<SHA512>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        }
        let blockCount = (keyLength + 63) / 64
        var derived = Data()
        for block in 1...blockCount {
            var input = saltData
            input.append(withUnsafeBytes(of: UInt32(block).bigEndian) { Data($0) })
            var u = hmacSHA512(key: passwordData, message: input)
            var accumulator = u
            for _ in 1..<2048 {
                u = hmacSHA512(key: passwordData, message: u)
                for byteIndex in 0..<u.count {
                    accumulator[byteIndex] ^= u[byteIndex]
                }
            }
            derived.append(accumulator)
        }
        return Data(derived.prefix(keyLength))
        #endif
    }
}

// MARK: - Import (placeholder types for parsers)

public struct ImportedItem {
    public var kind: String
    public var title: String
    public var account: String
    public var secret: String
    public var notes: String
    public var tags: [String]
    public var baseURL: String
    public var model: String
}

public enum ImportParser {
    public static func parseBitwarden(_ data: Data) throws -> [ImportedItem] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else {
            return []
        }
        return items.compactMap { item in
            guard let name = item["name"] as? String else { return nil }
            let login = item["login"] as? [String: Any]
            let username = login?["username"] as? String ?? ""
            let password = login?["password"] as? String ?? ""
            let uris = login?["uris"] as? [[String: Any]]
            let url = uris?.first?["uri"] as? String ?? ""
            let notes = item["notes"] as? String ?? ""
            let kind: String = CredentialKind.password.rawValue
            return ImportedItem(kind: kind, title: name, account: username,
                                secret: password, notes: notes, tags: [],
                                baseURL: url, model: "")
        }
    }

    public static func parseChromeCSV(_ data: Data) -> [ImportedItem] {
        guard let csv = String(data: data, encoding: .utf8) else { return [] }
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > 1 else { return [] } // header
        // Columns: name,url,username,password
        return lines.dropFirst().compactMap { line in
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard cols.count >= 4 else { return nil }
            return ImportedItem(kind: CredentialKind.password.rawValue,
                                title: cols[0], account: cols[2],
                                secret: cols[3], notes: "", tags: [],
                                baseURL: cols[1], model: "")
        }
    }

    public static func parseGenericCSV(_ data: Data) -> [ImportedItem] {
        guard let csv = String(data: data, encoding: .utf8) else { return [] }
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > 1 else { return [] }
        // Columns: kind,title,account,secret,notes,tags,baseURL,model
        return lines.dropFirst().compactMap { line in
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard cols.count >= 4 else { return nil }
            let kind = cols.count > 0 ? cols[0] : CredentialKind.password.rawValue
            let tagsStr = cols.count > 5 ? cols[5] : ""
            let tags = tagsStr.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return ImportedItem(kind: kind.isEmpty ? CredentialKind.password.rawValue : kind,
                                title: cols[1], account: cols[2],
                                secret: cols[3],
                                notes: cols.count > 4 ? cols[4] : "",
                                tags: tags,
                                baseURL: cols.count > 6 ? cols[6] : "",
                                model: cols.count > 7 ? cols[7] : "")
        }
    }
}
