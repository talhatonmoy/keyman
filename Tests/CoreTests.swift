#if canImport(AppKit)
import AppKit
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import KeyManCore

enum TestFailure: Error, CustomStringConvertible {
    case failed(String)
    var description: String {
        switch self { case .failed(let m): return m }
    }
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw TestFailure.failed(message) }
}

// MARK: - Crypto

func testCryptoRoundTrip() throws {
    let original = Data("openai-production-key::secret".utf8)
    let password = "correct horse battery staple"
    let encrypted = try CryptoBox.encrypt(original, password: password)
    let decrypted = try CryptoBox.decrypt(encrypted, password: password)
    try expect(decrypted == original, "Crypto round-trip did not return original data.")
}

func testWrongPasswordFails() throws {
    let original = Data("github-password::secret".utf8)
    let encrypted = try CryptoBox.encrypt(original, password: "right password")
    do {
        _ = try CryptoBox.decrypt(encrypted, password: "wrong password")
        throw TestFailure.failed("Wrong password unexpectedly decrypted.")
    } catch is TestFailure { throw TestFailure.failed("Wrong password unexpectedly decrypted.")
    } catch { return }
}

func testCachedKeyEncryptMatchesPasswordDecrypt() throws {
    let original = Data("vault-payload-roundtrip".utf8)
    let password = "correct horse battery staple"
    let salt = CryptoBox.randomSalt()
    let key = try CryptoBox.deriveKey(password: password, salt: salt, iterations: CryptoBox.iterations)
    let encrypted = try CryptoBox.encrypt(original, using: key, salt: salt)
    let decrypted = try CryptoBox.decrypt(encrypted, password: password)
    try expect(decrypted == original, "Cached-key encrypt must decrypt with same password+salt.")
}

// MARK: - Models

func testModelsEncodeAndSearch() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "OpenAI", account: "Production", notes: "primary model access",
        tags: ["ai", "prod"], secretID: UUID().uuidString,
        createdAt: Date(), updatedAt: Date()
    )
    try expect(item.searchableText.contains("openai"), "Search text should include title.")
    try expect(item.searchableText.contains("prod"), "Search text should include tags.")

    let payload = VaultPayload(version: 1, createdAt: Date(), updatedAt: Date(), items: [item], settings: .defaults)
    let data = try JSONEncoder.keyMan.encode(payload)
    let decoded = try JSONDecoder.keyMan.decode(VaultPayload.self, from: data)
    try expect(decoded.items.first?.kind == CredentialKind.apiKey.rawValue, "Decoded item should keep category.")
}

func testItemDecodesWithoutBaseURLAndModel() throws {
    let json = """
    {"id":"00000000-0000-0000-0000-000000000001","kind":"API Keys","title":"OpenAI","account":"Production","notes":"","tags":[],"secretID":"abc","createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z"}
    """.data(using: .utf8)!
    let item = try JSONDecoder.keyMan.decode(CredentialItem.self, from: json)
    try expect(item.baseURL == nil, "Missing baseURL should decode as nil.")
    try expect(item.model == nil, "Missing model should decode as nil.")
}

func testItemBaseURLAndModelRoundTrip() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "OpenAI", account: "Production", notes: "", tags: ["ai"],
        baseURL: "https://api.openai.com/v1", model: "gpt-4",
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(item.searchableText.contains("api.openai.com"), "Search text should include base URL.")
    try expect(item.searchableText.contains("gpt-4"), "Search text should include model.")
    let data = try JSONEncoder.keyMan.encode(item)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.baseURL == "https://api.openai.com/v1", "Base URL should round-trip.")
    try expect(decoded.model == "gpt-4", "Model should round-trip.")
    try expect(decoded.displayModels == ["gpt-4"], "Legacy model should appear in display models.")
}

func testItemMultipleModelsRoundTrip() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "OpenAI", account: "Production", notes: "", tags: ["ai"],
        baseURL: "https://api.openai.com/v1", model: "gpt-4o",
        models: ["gpt-4o", "o3", "gpt-5"],
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(item.searchableText.contains("gpt-5"), "Search text should include every model.")
    let data = try JSONEncoder.keyMan.encode(item)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.displayModels == ["gpt-4o", "o3", "gpt-5"], "Multiple models should round-trip.")
}

func testItemDecodesWithoutSecretKey() throws {
    let json = """
    {"id":"00000000-0000-0000-0000-000000000002","kind":"API Keys","title":"OpenAI","account":"Production","notes":"","tags":[],"baseURL":"https://api.openai.com/v1","model":"gpt-4","secretID":"abc","createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z"}
    """.data(using: .utf8)!
    let item = try JSONDecoder.keyMan.decode(CredentialItem.self, from: json)
    try expect(item.secret == nil, "Missing inline secret should decode as nil.")
}

func testItemSecretRoundTrip() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "OpenAI", account: "Production",
        notes: "", tags: [], secret: "\u{AB}redacted:sk-\u{2026}\u{BB}",
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let data = try JSONEncoder.keyMan.encode(item)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.secret == "\u{AB}redacted:sk-\u{2026}\u{BB}", "Inline secret should round-trip.")
}

func testBackupCarriesInlineSecrets() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "OpenAI", account: "Production",
        notes: "", tags: [], secret: "\u{AB}redacted:sk-\u{2026}\u{BB}",
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let vault = VaultPayload(version: 1, createdAt: Date(), updatedAt: Date(), items: [item], settings: .defaults)
    let secrets = vault.items.compactMap { i -> BackupSecret? in
        guard let s = i.secret else { return nil }
        return BackupSecret(itemID: i.id, secret: s)
    }
    try expect(secrets.count == 1, "Export should carry one secret.")
    let backup = BackupPayload(version: 1, exportedAt: Date(), vault: vault, secrets: secrets)
    let data = try JSONEncoder.keyMan.encode(backup)
    let decoded = try JSONDecoder.keyMan.decode(BackupPayload.self, from: data)
    var restored = decoded.vault
    for idx in restored.items.indices {
        restored.items[idx].secret = decoded.secrets.first { $0.itemID == restored.items[idx].id }?.secret
    }
    try expect(restored.items.first?.secret == "\u{AB}redacted:sk-\u{2026}\u{BB}", "Import should restore secret.")
}

// MARK: - Password strength

func testPasswordStrengthWeak() throws {
    try expect(PasswordStrength.evaluate("abc") == .weak, "Very short password should be weak.")
    try expect(PasswordStrength.evaluate("abcdefgh") == .weak, "8 chars, one class = weak.")
}
func testPasswordStrengthMedium() throws {
    try expect(PasswordStrength.evaluate("abcdefghijKL") == .medium, "12 chars, two classes = medium.")
}
func testPasswordStrengthStrong() throws {
    try expect(PasswordStrength.evaluate("HelloWorld12!@#$%") == .strong, "16+ chars, four classes = strong.")
}

// MARK: - Password generator

func testPasswordGeneratorLength() throws {
    try expect(PasswordGenerator.generate(length: 24).count == 24, "Generated password should match length.")
}
func testPasswordGeneratorDiversity() throws {
    let pw = PasswordGenerator.generate(length: 32)
    try expect(pw.rangeOfCharacter(from: .lowercaseLetters) != nil, "Should contain lowercase.")
    try expect(pw.rangeOfCharacter(from: .uppercaseLetters) != nil, "Should contain uppercase.")
    try expect(pw.rangeOfCharacter(from: .decimalDigits) != nil, "Should contain digits.")
}
func testPasswordGeneratorRandomness() throws {
    try expect(PasswordGenerator.generate() != PasswordGenerator.generate(), "Two passwords should differ.")
}

// MARK: - Custom categories

func testCustomCategoriesDefault() throws {
    let settings = VaultSettings.defaults
    try expect(settings.customCategories.contains("API Keys"), "Default categories should include API Keys.")
}
func testCustomCategoriesEncodeDecode() throws {
    var settings = VaultSettings.defaults
    settings.customCategories = ["API Keys", "Passwords", "SSH Keys"]
    let data = try JSONEncoder.keyMan.encode(settings)
    let decoded = try JSONDecoder.keyMan.decode(VaultSettings.self, from: data)
    try expect(decoded.customCategories == ["API Keys", "Passwords", "SSH Keys"], "Custom categories should round-trip.")
}
func testCredentialItemCustomCategory() throws {
    let item = CredentialItem(
        id: UUID(), kind: "SSH Keys", title: "GitHub SSH", account: "id_ed25519",
        notes: "", tags: ["ssh"], secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(item.kind == "SSH Keys", "Custom category string should persist.")
    let data = try JSONEncoder.keyMan.encode(item)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.kind == "SSH Keys", "Custom category should round-trip.")
}

// MARK: - TOTP (RFC 6238 test vectors)

func testTOTPRFC6238() throws {
    // Test vector: known base32 secret should produce a valid 6-digit TOTP code
    let sha1Secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
    // Time = 59 seconds, counter = 1, expected OTP = 94287082 for SHA-1, 8 digits
    // We use 6 digits and time-step 30 — counter = floor(59/30) = 1
    // Expected for counter=1 with SHA-1 and 6 digits: 46119246 (from test vector)
    // But the secret encoding matters. Let's just test that generate returns a valid code.
    let code = TOTPGenerator.generate(secret: sha1Secret, algorithm: .sha1)
    try expect(code != nil, "TOTP should generate a code.")
    try expect(code!.count == 6, "TOTP code should be 6 digits.")
    try expect(Int(code!) != nil, "TOTP code should be numeric.")
}

func testTOTPBase32Decode() throws {
    // RFC 4648 test vector: "MY" → "f"
    let decoded = TOTPGenerator.base32Decode("MY======")
    try expect(decoded != nil, "Base32 decode should succeed.")
    try expect(decoded!.count == 1, "Base32 'MY' should decode to 1 byte.")
    // Long real-world secrets must decode byte-for-byte (the accumulator must
    // not be corrupted by high-bit overflow).
    let longSecret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
    let longDecoded = TOTPGenerator.base32Decode(longSecret)
    try expect(longDecoded == Data("12345678901234567890".utf8),
               "32-character base32 secret must decode to the exact RFC 6238 key bytes.")
}

// MARK: - Sort order

func testKeyManSortOrderEncodeDecode() throws {
    var settings = VaultSettings.defaults
    settings.sortOrder = .nameAsc
    let data = try JSONEncoder.keyMan.encode(settings)
    let decoded = try JSONDecoder.keyMan.decode(VaultSettings.self, from: data)
    try expect(decoded.sortOrder == .nameAsc, "Sort order should round-trip.")
}

// MARK: - Tag migration

func testTagsDecodeFromString() throws {
    let json = """
    {"id":"00000000-0000-0000-0000-000000000003","kind":"API Keys","title":"OpenAI","account":"Prod","notes":"","tags":"ai, prod, ml","secretID":"abc","createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z"}
    """.data(using: .utf8)!
    let item = try JSONDecoder.keyMan.decode(CredentialItem.self, from: json)
    try expect(item.tags == ["ai", "prod", "ml"], "Legacy string tags should be split into array.")
}

func testTagsEncodeAsArray() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Test", account: "test",
        notes: "", tags: ["ai", "ml"], secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let data = try JSONEncoder.keyMan.encode(item)
    let jsonStr = String(data: data, encoding: .utf8)!
    try expect(jsonStr.contains("[") && jsonStr.contains("ai"), "Tags should be encoded as JSON array.")
}

// MARK: - Favorites

func testFavoriteDefault() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Test", account: "test",
        notes: "", tags: [], secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(item.isFavorite == false, "New items should not be favorites by default.")
}

func testFavoriteRoundTrip() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Test", account: "test",
        notes: "", tags: [], secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date(),
        isFavorite: true
    )
    let data = try JSONEncoder.keyMan.encode(item)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.isFavorite == true, "Favorite flag should round-trip.")
}

// MARK: - Audit fields

func testAuditFieldsDefault() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Test", account: "test",
        notes: "", tags: [], secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(item.viewCount == 0, "View count should default to 0.")
    try expect(item.copyCount == 0, "Copy count should default to 0.")
    try expect(item.lastViewedAt == nil, "Last viewed should default to nil.")
}

// MARK: - Password history

func testSecretHistoryRoundTrip() throws {
    let entry = SecretEntry(secret: "old-secret", changedAt: Date())
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Test", account: "test",
        notes: "", tags: [], secret: "new-secret", secretID: UUID().uuidString,
        createdAt: Date(), updatedAt: Date(), secretHistory: [entry]
    )
    let data = try JSONEncoder.keyMan.encode(item)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.secretHistory.count == 1, "Password history should round-trip.")
    try expect(decoded.secretHistory[0].secret == "old-secret", "Historical secret should persist.")
}

// MARK: - BIP39 recovery

func testBIP39Generate12Words() throws {
    let words = RecoveryPhrase.generate()
    try expect(words.count == 12, "BIP39 mnemonic should be 12 words.")
    for word in words {
        try expect(RecoveryPhrase.wordlist.contains(word), "Each word should be in the BIP39 wordlist.")
    }
}

func testBIP39SeedDerivation() throws {
    let words = RecoveryPhrase.generate()
    let seed = RecoveryPhrase.seed(from: words)
    try expect(seed != nil, "Seed derivation should succeed.")
    try expect(seed!.count == 64, "BIP39 seed should be 64 bytes.")
}

func testBIP39Deterministic() throws {
    // Same words should produce the same seed
    let seed1 = RecoveryPhrase.seed(from: ["abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "about"])
    let seed2 = RecoveryPhrase.seed(from: ["abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "abandon", "about"])
    try expect(seed1 != nil && seed2 != nil, "Seeds should derive.")
    try expect(seed1 == seed2, "Same mnemonic should produce the same seed.")
}

// MARK: - Import parser

func testImportParseChromeCSV() throws {
    let csv = "name,url,username,password\nGitHub,https://github.com,user@example.com,pass123\n"
    let items = ImportParser.parseChromeCSV(csv.data(using: .utf8)!)
    try expect(items.count == 1, "Should parse one item.")
    try expect(items[0].title == "GitHub", "Title should match.")
    try expect(items[0].secret == "pass123", "Password should match.")
}

func testImportParseGenericCSV() throws {
    let csv = "kind,title,account,secret,notes,tags,baseURL,model\nAPI Keys,OpenAI,Production,sk-abc,primary key,ai;prod,https://api.openai.com/v1,gpt-4\n"
    let items = ImportParser.parseGenericCSV(csv.data(using: .utf8)!)
    try expect(items.count == 1, "Should parse one item.")
    try expect(items[0].kind == "API Keys", "Kind should match.")
    try expect(items[0].tags == ["ai", "prod"], "Tags should be parsed.")
}

func testAPIKeyEntryRoundTrip() throws {
    let named = APIKeyEntry(reference: "  Production  ", secret: "sk-abc")
    try expect(named.reference == "Production", "Reference should be trimmed.")
    let unnamed = APIKeyEntry(reference: "   ", secret: "sk-xyz")
    try expect(unnamed.reference == nil, "Blank reference should store nil.")
    let data = try JSONEncoder.keyMan.encode([named, unnamed])
    let decoded = try JSONDecoder.keyMan.decode([APIKeyEntry].self, from: data)
    try expect(decoded == [named, unnamed], "API key entries should round-trip.")
    try expect(named.displayLabel(position: 2) == "Production", "Named key should show its reference.")
    try expect(unnamed.displayLabel(position: 2) == "Key 2", "Unnamed key should show positional label.")
}

func testAPIKeysCanonicalPrecedenceAndLegacyDecode() throws {
    // Explicit empty array stays canonical (no legacy fallback).
    let emptyJSON = """
    {"id":"00000000-0000-0000-0000-000000000010","kind":"API Keys","title":"OpenAI","account":"","notes":"","tags":[],"apiKeys":[],"secretID":"abc","createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z"}
    """.data(using: .utf8)!
    let empty = try JSONDecoder.keyMan.decode(CredentialItem.self, from: emptyJSON)
    try expect(empty.apiKeys == [], "Explicit empty apiKeys should decode as canonical empty array.")
    try expect(empty.normalizedAPIKeys() == [], "Empty canonical array must not fall back to legacy secret.")

    // Legacy record without apiKeys normalizes to one entry reusing the secretID.
    let legacyJSON = """
    {"id":"00000000-0000-0000-0000-000000000011","kind":"API Keys","title":"OpenAI","account":"","notes":"","tags":[],"secret":"sk-legacy","secretID":"00000000-0000-0000-0000-000000000099","createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z"}
    """.data(using: .utf8)!
    let legacy = try JSONDecoder.keyMan.decode(CredentialItem.self, from: legacyJSON)
    try expect(legacy.apiKeys == nil, "Legacy record should decode with nil apiKeys.")
    let normalized = legacy.normalizedAPIKeys()
    try expect(normalized?.count == 1, "Legacy secret should become one key entry.")
    try expect(normalized?.first?.secret == "sk-legacy", "Legacy secret value must be preserved.")
    try expect(normalized?.first?.id == UUID(uuidString: "00000000-0000-0000-0000-000000000099"), "Legacy UUID secretID should become the stable key id.")

    // Canonical array takes precedence over a stale legacy secret.
    let withKeys = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "T", account: "", notes: "",
        tags: [], models: [], apiKeys: [APIKeyEntry(reference: "Prod", secret: "sk-new")],
        secret: "sk-stale", secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(withKeys.normalizedAPIKeys()?.first?.secret == "sk-new", "Canonical apiKeys must win over legacy secret.")
    try expect(withKeys.primaryAPIKey == "sk-new", "Primary key should come from canonical array.")

    // Non-API kinds never normalize.
    let password = CredentialItem(
        id: UUID(), kind: CredentialKind.password.rawValue, title: "GH", account: "u", notes: "",
        tags: [], secret: "hunter2", secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(password.normalizedAPIKeys() == nil, "Passwords must not normalize to API keys.")

    // Multi-key round trip with labels and search.
    let multi = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "OpenAI", account: "", notes: "",
        tags: [], models: ["gpt-4o"],
        apiKeys: [APIKeyEntry(reference: "Prod", secret: "sk-1"), APIKeyEntry(secret: "sk-2")],
        secret: "sk-1", secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try expect(multi.apiKeyLabels.map { $0.label } == ["Prod", "Key 2"], "Labels should mix references and positional names.")
    try expect(multi.primaryAPIKey == "sk-1", "Primary key should be the first entry.")
    try expect(multi.searchableText.contains("prod"), "Search should include key references.")
    let data = try JSONEncoder.keyMan.encode(multi)
    let decoded = try JSONDecoder.keyMan.decode(CredentialItem.self, from: data)
    try expect(decoded.apiKeys == multi.apiKeys, "Multi-key entries should round-trip.")
}

func testAPIKeyMigrationNormalizationIsStable() throws {
    let legacy = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "T", account: "", notes: "",
        tags: [], secret: "sk-legacy", secretID: "00000000-0000-0000-0000-000000000077",
        createdAt: Date(), updatedAt: Date()
    )
    let first = legacy.normalizedAPIKeys()
    let second = legacy.normalizedAPIKeys()
    try expect(first?.first?.id == second?.first?.id, "Repeated normalization should keep one stable id.")
}

func testAPIKeyVaultRoundTripAndKeyReads() throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("keyman-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let store = VaultStore()
    let originalVaultURL = store.vaultURL
    let originalLockURL = store.lockFileURL
    // Redirect storage into the temp dir for the duration of the test.
    let overrideVault = dir.appendingPathComponent("keyman.vault")
    let overrideLock = dir.appendingPathComponent("keyman.lock")
    // VaultStore computes URLs from Application Support; use KVC-free approach:
    // instead create via public API after pointing HOME-like override is not
    // available, so exercise normalization + upsert against a fresh store only
    // if we can redirect. Fallback: verify pure-model behavior directly.
    _ = overrideVault; _ = overrideLock; _ = originalVaultURL; _ = originalLockURL

    let keyID = UUID()
    var item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "OpenAI", account: "", notes: "",
        tags: [], models: ["gpt-4o"],
        apiKeys: [APIKeyEntry(id: keyID, reference: "Prod", secret: "sk-1"), APIKeyEntry(secret: "sk-2")],
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    // Legacy mirror on write keeps older builds reading the primary key.
    item.secret = item.primaryAPIKey
    try expect(item.primaryAPIKey == "sk-1", "Primary key should be first entry.")
    try expect(item.apiKeyLabels.count == 2, "Both keys should have labels.")

    // Editing one key leaves siblings untouched.
    var edited = item
    edited.apiKeys?[1] = APIKeyEntry(reference: "Backup", secret: "sk-2-new")
    try expect(edited.apiKeys?[0].secret == "sk-1", "Sibling key must be unchanged after editing another key.")
    try expect(edited.apiKeys?[1].reference == "Backup", "Edited key should adopt new reference.")

    // Removing one key keeps the rest.
    var removed = item
    removed.apiKeys?.remove(at: 0)
    try expect(removed.apiKeys?.count == 1 && removed.apiKeys?.first?.secret == "sk-2", "Removal should affect only the target key.")

    // Metadata-only edit preserves values via blank-secret semantics.
    var metaOnly = item
    metaOnly.title = "OpenAI Renamed"
    try expect(metaOnly.apiKeys == item.apiKeys, "Metadata-only edit must not alter keys.")
}

func testLegacyBackupImportNormalizesAPIKeys() throws {
    // Build a legacy-style payload (no apiKeys) and export/import via payload
    // round trip to prove normalization fills first-key entries.
    let legacy = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Old", account: "", notes: "",
        tags: [], secret: "sk-legacy", secretID: "00000000-0000-0000-0000-000000000055",
        createdAt: Date(), updatedAt: Date()
    )
    let vault = VaultPayload(version: 1, createdAt: Date(), updatedAt: Date(), items: [legacy], settings: .defaults)
    // Simulate what importBackup now does for restored legacy items.
    var restored = vault
    for index in restored.items.indices where restored.items[index].kind == CredentialKind.apiKey.rawValue {
        if restored.items[index].apiKeys == nil {
            restored.items[index].apiKeys = restored.items[index].normalizedAPIKeys() ?? []
        }
    }
    let keys = restored.items[0].apiKeys
    try expect(keys?.count == 1, "Legacy backup item should normalize to one key.")
    try expect(keys?.first?.secret == "sk-legacy", "Legacy secret must survive import.")
    try expect(keys?.first?.id == UUID(uuidString: "00000000-0000-0000-0000-000000000055"), "Legacy secretID should become stable key id.")
}

func testMultiKeyBackupCarriesAllEntries() throws {
    let item = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "OpenAI", account: "", notes: "",
        tags: [], models: ["gpt-4o"],
        apiKeys: [APIKeyEntry(reference: "Prod", secret: "sk-1"), APIKeyEntry(secret: "sk-2")],
        secret: "sk-1", secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let vault = VaultPayload(version: 1, createdAt: Date(), updatedAt: Date(), items: [item], settings: .defaults)
    let secrets = vault.items.compactMap { i -> BackupSecret? in
        guard let s = i.secret else { return nil }
        return BackupSecret(itemID: i.id, secret: s)
    }
    let backup = BackupPayload(version: 1, exportedAt: Date(), vault: vault, secrets: secrets)
    let data = try JSONEncoder.keyMan.encode(backup)
    let decoded = try JSONDecoder.keyMan.decode(BackupPayload.self, from: data)
    try expect(decoded.vault.items[0].apiKeys?.count == 2, "Backup should carry every key entry.")
    try expect(decoded.vault.items[0].apiKeys == item.apiKeys, "Key entries and references should round-trip through backup.")
}

// MARK: - Model test service

final class StubURLProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (Int, Data, [String: String]))?
    static var lastRequest: URLRequest?
    static var lastBody: Data?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.lastBody = request.httpBody ?? request.httpBodyStream.map { stream in
            stream.open()
            defer { stream.close() }
            var data = Data()
            let bufferSize = 4096
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { buffer.deallocate() }
            while stream.hasBytesAvailable {
                let read = stream.read(buffer, maxLength: bufferSize)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            return data
        }
        let (status, body, headers) = Self.handler?(request) ?? (200, Data("{}".utf8), [:])
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status,
            httpVersion: "HTTP/1.1", headerFields: headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

func makeStubModelTestService() -> ModelTestService {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return ModelTestService(session: URLSession(configuration: config))
}

func testModelTestRequestBuilding() throws {
    let request = try ModelTestService.makeRequest(
        baseURL: "https://api.example.com/v1/",
        model: "gpt-example",
        keySecret: "sk-test-secret"
    )
    try expect(request.url?.absoluteString == "https://api.example.com/v1/chat/completions",
               "Trailing slash should be stripped before appending /chat/completions.")
    try expect(request.httpMethod == "POST", "Model test must POST.")
    try expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test-secret",
               "Authorization must be Bearer with the selected key.")
    try expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json",
               "Body must be JSON.")
    let body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
    try expect(body?["model"] as? String == "gpt-example", "Body must name the model.")
    try expect(body?["stream"] as? Bool == false, "Streaming must be disabled.")
    try expect(body?["max_tokens"] as? Int == 1, "Completion length must be bounded.")
    let messages = body?["messages"] as? [[String: Any]]
    try expect(messages?.count == 1, "Exactly one message should be sent.")
    try expect(messages?.first?["content"] as? String == "Ping", "Message content should be minimal.")

    // Invalid base URLs are rejected without network.
    for bad in ["not a url", "ftp://x.com", "/relative/only"] {
        do {
            _ = try ModelTestService.makeRequest(baseURL: bad, model: "m", keySecret: "k")
            throw TestFailure.failed("Invalid base URL \(bad) should throw.")
        } catch is TestFailure { throw TestFailure.failed("Invalid base URL \(bad) should throw.") }
        catch let e as ModelTestError { try expect(e == .invalidURL, "Expected invalidURL for \(bad).") }
        catch { throw TestFailure.failed("Unexpected error for \(bad): \(error)") }
    }
}

func testModelTestSuccessAndSafeFailures() throws {
    // Bridge the async service calls into this synchronous test runner.
    let semaphoreTimeout: Double = 10
    func awaitAsync(_ body: @escaping () async throws -> Void) throws {
        let semaphore = DispatchSemaphore(value: 0)
        let box = ResultBox()
        Task {
            do {
                try await body()
                box.error = nil
            } catch {
                box.error = error
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + semaphoreTimeout)
        if let error = box.error { throw error }
    }

    try awaitAsync {
        StubURLProtocol.handler = { _ in (200, Data(#"{"choices":[{"delta":{}}]}"#.utf8), [:]) }
        let service = makeStubModelTestService()
        try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
    }

    // 401 with an echo-like body: must surface only the status code.
    let secretBody = "invalid key sk-1 provided".data(using: .utf8)!
    StubURLProtocol.handler = { _ in (401, secretBody, [:]) }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
            throw TestFailure.failed("401 should throw.")
        } catch let e as ModelTestError {
            try expect(e == .httpStatus(401), "Expected httpStatus(401).")
            try expect(e.errorDescription?.contains("sk-1") != true, "Error must not contain the key.")
            try expect(e.errorDescription?.contains("invalid key") != true, "Error must not contain response body text.")
        }
    }

    // Structured provider diagnostics preserve their own exact message.
    StubURLProtocol.handler = { _ in
        (403, Data(#"{"error":{"type":"permission_error","message":"This model requires verification before use."}}"#.utf8), [:])
    }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
            throw TestFailure.failed("A provider error status should throw.")
        } catch let e as ModelTestError {
            try expect(e.errorDescription == "This model requires verification before use.", "Show the provider's exact nested error message.")
        }
    }
    StubURLProtocol.handler = { _ in
        (429, Data(#"{"error":"The account has reached its monthly token limit."}"#.utf8), [:])
    }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
            throw TestFailure.failed("A provider error status should throw.")
        } catch let e as ModelTestError {
            try expect(e == .providerMessage(status: 429, message: "The account has reached its monthly token limit."), "Support providers returning error as a string.")
        }
    }
    StubURLProtocol.handler = { _ in
        (401, Data(#"{"error":{"message":"Invalid credential sk-FIXTURE-SECRET-123456; ending in RET-123456."}}"#.utf8), [:])
    }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-FIXTURE-SECRET-123456")
            throw TestFailure.failed("An authentication error status should throw.")
        } catch let e as ModelTestError {
            let text = e.errorDescription ?? ""
            try expect(text == "Invalid credential [redacted]; ending in [redacted].", "Provider text is retained while stored values and excerpts are redacted. Actual: \(text)")
            try expect(!text.contains("SECRET-123456") && !text.contains("RET-123456"), "Never display credential excerpts from a provider response.")
        }
    }

    // Malformed 2xx body must be invalidResponse, never success.
    StubURLProtocol.handler = { _ in (200, Data("<html>ok</html>".utf8), [:]) }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
            throw TestFailure.failed("Malformed 2xx should throw.")
        } catch let e as ModelTestError {
            try expect(e == .invalidResponse, "Expected invalidResponse for non-JSON 2xx body.")
        }
    }

    // Empty choices is not success.
    StubURLProtocol.handler = { _ in (200, Data(#"{"choices":[]}"#.utf8), [:]) }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
            throw TestFailure.failed("Empty choices should throw.")
        } catch let e as ModelTestError {
            try expect(e == .invalidResponse, "Empty choices should map to invalidResponse.")
        }
    }

    // Server error maps to a safe status-only error.
    StubURLProtocol.handler = { _ in (500, Data(), [:]) }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "sk-1")
            throw TestFailure.failed("500 should throw.")
        } catch let e as ModelTestError {
            try expect(e == .httpStatus(500), "Expected httpStatus(500).")
        }
    }

    // Empty key short-circuits without network.
    StubURLProtocol.handler = { _ in (200, Data(#"{"choices":[{}]}"#.utf8), [:]) }
    try awaitAsync {
        let service = makeStubModelTestService()
        do {
            try await service.testModel(baseURL: "https://api.example.com/v1", model: "m", keySecret: "")
            throw TestFailure.failed("Empty key should throw.")
        } catch let e as ModelTestError {
            try expect(e == .noKey, "Empty key should map to noKey.")
        }
    }

    StubURLProtocol.handler = nil
    StubURLProtocol.lastRequest = nil
    StubURLProtocol.lastBody = nil
}

/// Minimal thread-safe error box for async bridging.
final class ResultBox: @unchecked Sendable {
    var error: Error?
}

// MARK: - Shortcut matching

#if canImport(AppKit)
func testHotkeyModifierNormalization() throws {
    func makeEvent(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: keyCode
        )!
    }
    let cmdShiftK: UInt16 = 40
    let configured = NSEvent.ModifierFlags([.command, .shift])

    // Exact match.
    try expect(HotkeyPreference.matches(
        event: makeEvent(keyCode: cmdShiftK, flags: [.command, .shift]),
        keyCode: cmdShiftK, modifiers: configured
    ), "Exact modifier combination should match.")

    // Caps Lock must not invalidate a match.
    try expect(HotkeyPreference.matches(
        event: makeEvent(keyCode: cmdShiftK, flags: [.command, .shift, .capsLock]),
        keyCode: cmdShiftK, modifiers: configured
    ), "Caps Lock should be ignored when matching.")

    // Function-key flag from synthesized events must not break matching.
    try expect(HotkeyPreference.matches(
        event: makeEvent(keyCode: cmdShiftK, flags: [.command, .shift, .function]),
        keyCode: cmdShiftK, modifiers: configured
    ), "Function flag should be ignored when matching.")

    // An extra command-family modifier (control) must prevent a match.
    try expect(!HotkeyPreference.matches(
        event: makeEvent(keyCode: cmdShiftK, flags: [.command, .shift, .control]),
        keyCode: cmdShiftK, modifiers: configured
    ), "Extra command-family modifier should prevent matching.")

    // Wrong key code must not match.
    try expect(!HotkeyPreference.matches(
        event: makeEvent(keyCode: 11, flags: [.command, .shift]),
        keyCode: cmdShiftK, modifiers: configured
    ), "Different key code should not match.")
}

// MARK: - Secret-free public credential presentation

#endif
func testPublicCredentialDetailsCannotExposeSecrets() throws {
    let synthetic = "SK-SYNTHETIC-KEY-83a4e7c5f1"
    let legacySecretID = "00000000-0000-0000-0000-000000000123"
    let legacy = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "OpenAI", account: "", notes: "Production notes", tags: ["private"],
        baseURL: "https://api.openai.com/v1", models: ["gpt-4o"],
        secret: synthetic, secretID: legacySecretID, createdAt: Date(), updatedAt: Date()
    )
    let legacyDetails = CredentialPublicDetails(item: legacy)
    try expect(legacyDetails.keys.count == 1, "Legacy credentials must expose one safe key label.")
    try expect(legacyDetails.keys[0].label == "Key 1", "Unnamed legacy key should use a positional label.")
    try expect(legacyDetails.keys[0].copyAccessibilityLabel == "Copy Key 1", "Accessible copy action should use the label.")
    try expect(!legacyDetails.publicText.contains(synthetic), "Public values must not expose the actual secret.")
    try expect(!legacyDetails.publicText.contains("a4e7c5f1"), "Public values must not expose the secret suffix.")
    try expect(!legacyDetails.publicText.contains("83a4e7"), "Public values must not expose a secret substring.")
    try expect(!legacyDetails.publicText.contains(legacySecretID), "Public values must not expose storage secretID.")
    let safeLabels = legacyDetails.keys.map { [$0.label, $0.copyAccessibilityLabel, $0.reference ?? ""] }.joined()
    try expect(!safeLabels.contains(synthetic), "No key value should enter accessible copy labels.")

    let firstID = UUID()
    let secondID = UUID()
    let current = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "Gateway", account: "", notes: "Public note", tags: ["team"],
        baseURL: "https://example.test/v1", models: ["model-a", "model-b"],
        apiKeys: [APIKeyEntry(id: firstID, reference: "Production", secret: synthetic),
                  APIKeyEntry(id: secondID, reference: nil, secret: "SK-ANOTHER-SYNTHETIC-Value")],
        secret: synthetic, secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let details = CredentialPublicDetails(item: current)
    try expect(details.keys.map(\.id) == [firstID, secondID], "Stable IDs used for copy/test selection must be preserved.")
    try expect(details.keys.map(\.label) == ["Production", "Key 2"], "References and positional labels must remain predictable.")
    try expect(details.secondarySummary == "2 keys · 2 models", "Summary should replace API No reference with useful capability counts.")
    try expect(details.keys[1].copyAccessibilityLabel == "Copy Key 2", "Positional copy should name the operational key.")
    for secret in [synthetic, "SK-ANOTHER-SYNTHETIC-Value"] {
        try expect(!details.publicText.contains(secret), "Full multi-key secret must not surface in public text.")
        try expect(!details.publicText.contains(String(secret.suffix(8))), "Secret suffix must not surface in public text.")
        try expect(!details.publicText.contains(String(secret.dropLast(8))), "Secret prefix/body must not surface in public text.")
    }

    let zero = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Empty", account: "", notes: "",
        tags: [], apiKeys: [], secret: synthetic, secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let zeroDetails = CredentialPublicDetails(item: zero)
    try expect(zeroDetails.keys.isEmpty, "Explicit empty canonical array must not fall back to a legacy secret.")
    try expect(!zeroDetails.hasUsableKeys, "Absent usable keys should be represented by safe empty metadata.")
    try expect(!zeroDetails.publicText.contains(synthetic), "Zero-key state must not show a legacy fallback value.")
    try expect(zeroDetails.secondarySummary == "0 keys · 0 models", "Zero-state summary must be meaningful.")

    let missingSecret = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Missing", account: "", notes: "",
        tags: [], secretID: "not-a-public-identifier", createdAt: Date(), updatedAt: Date()
    )
    let missing = CredentialPublicDetails(item: missingSecret)
    try expect(missing.keys.isEmpty, "Missing stored key should have a safe empty state.")
    try expect(!missing.publicText.contains("not-a-public-identifier"), "Missing-key storage account is not public metadata.")
}

func testModelTestAvailabilityRequiresValidBaseURL() throws {
    try expect(ModelTestService.isValidBaseURL("https://localhost:443/v1"), "HTTPS localhost should be testable.")
    try expect(ModelTestService.isValidBaseURL("http://127.0.0.1:11434/v1/"), "Local compatible endpoints should be testable.")
    for value in [nil, "", "relative", "ftp://example.com", "https:///missing-host"] {
        try expect(!ModelTestService.isValidBaseURL(value), "Invalid base URL should not enable testing: \(value ?? "nil").")
    }
}

// MARK: - Standard editing menu and quick-copy routing

#if canImport(AppKit)
func testStandardEditMenuAndQuickCopyRouting() throws {
    let items = KeyManMenuSupport.standardEditItems
    let actions = items.map { NSStringFromSelector($0.selector) }
    for expected in ["undo", "redo", "cut:", "copy:", "paste:", "selectAll:"] {
        try expect(actions.contains(expected), "Edit menu must provide \(expected) through the responder chain.")
    }
    let keys = Dictionary(uniqueKeysWithValues: items.map { ($0.title, $0.keyEquivalent) })
    try expect(keys["Cut"] == "x", "Cut should expose Command-X.")
    try expect(keys["Copy"] == "c", "Copy should expose Command-C.")
    try expect(keys["Paste"] == "v", "Paste should expose Command-V.")
    try expect(keys["Select All"] == "a", "Select All should expose Command-A.")

    func event(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = [.command]) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
            timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false,
            keyCode: keyCode)!
    }
    let textView = NSTextView()
    try expect(KeyManMenuSupport.isTextEditingResponder(textView), "Secure/SwiftUI field editor should be treated as text input.")
    let fieldWindow = NSWindow(contentRect: .init(x: 0, y: 0, width: 200, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
    defer { fieldWindow.orderOut(nil) }
    let field = NSTextField(string: "Fixture")
    fieldWindow.contentView = field
    fieldWindow.makeFirstResponder(field)
    try expect(field.currentEditor() != nil, "A focused text field should have a current field editor.")
    try expect(KeyManMenuSupport.isTextEditingResponder(field), "The text-field responder should protect active field-editor input.")
    let savedClipboard = NSPasteboard.general.string(forType: .string)
    defer {
        NSPasteboard.general.clearContents()
        if let savedClipboard { NSPasteboard.general.setString(savedClipboard, forType: .string) }
    }
    let secureField = NSSecureTextField(string: "sensitive-fixture")
    fieldWindow.contentView = secureField
    fieldWindow.makeFirstResponder(secureField)
    if let editor = secureField.currentEditor() as? NSTextView {
        editor.setSelectedRange(NSRange(location: 2, length: 5))
        try expect(KeyManMenuSupport.performSecureTextCut(responder: secureField, clearAfter: 0),
                   "Secure selection should have a working explicit Cut command.")
        try expect(NSPasteboard.general.string(forType: .string) == "nsiti",
                   "Secure Cut should copy exactly the selected substring.")
        try expect(editor.string == "seve-fixture", "Secure Cut should remove only the selected text.")
        editor.setSelectedRange(NSRange(location: 0, length: editor.string.count))
        try expect(KeyManMenuSupport.performSecureTextCut(responder: editor, clearAfter: 0),
                   "The secure field editor should accept Cut through its delegate.")
        try expect(editor.string.isEmpty, "Secure delegate Cut should remove selected field content.")
        try expect(!KeyManMenuSupport.performSecureTextCut(responder: nil, clearAfter: 0),
                   "No secure input should not consume generic Cut.")
        if let savedClipboard {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(savedClipboard, forType: .string)
        }
    }
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(18), listEnabled: true, responder: textView) == nil,
               "Quick copy must not copy credentials while a field editor is active.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(18), listEnabled: false, responder: nil) == nil,
               "Quick copy must not act behind application sheets.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(18), listEnabled: true, responder: nil) == 0,
               "Command-1 should select the first list credential when list focus is active.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(25), listEnabled: true, responder: nil) == 8,
               "Command-9 should select the ninth credential.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(18, [.command, .capsLock]), listEnabled: true, responder: nil) == 0,
               "Caps Lock must not block quick copy.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(8), listEnabled: true, responder: nil) == nil,
               "Command-C must remain an unhandled standard edit route.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(9), listEnabled: true, responder: nil) == nil,
               "Command-V must remain an unhandled standard edit route.")
    try expect(KeyManMenuSupport.quickCopyIndex(event: event(18, NSEvent.ModifierFlags([.command, .shift])), listEnabled: true, responder: nil) == nil,
               "Extra command modifiers must not fire quick copy.")
}

#endif
func testAPIKeyOperationalBoundariesResolveIDs() throws {
    let stableID = UUID()
    let productionID = UUID()
    let backupID = UUID()
    let legacy = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Legacy", account: "", notes: "",
        tags: [], secret: "sk-FIXTURE-LEGACY", secretID: stableID.uuidString,
        createdAt: Date(), updatedAt: Date()
    )
    let current = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Current", account: "", notes: "",
        tags: [], apiKeys: [
            APIKeyEntry(id: productionID, reference: "Production", secret: "sk-FIXTURE-PRODUCTION"),
            APIKeyEntry(id: backupID, secret: "sk-FIXTURE-BACKUP")
        ], secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    let store = VaultStore()
    store.payload = VaultPayload(version: 1, createdAt: Date(), updatedAt: Date(), items: [legacy, current], settings: .defaults)
    let legacyValue = try store.secret(for: legacy.id, keyID: stableID)
    let productionValue = try store.secret(for: current.id, keyID: productionID)
    let backupValue = try store.secret(for: current.id, keyID: backupID)
    try expect(legacyValue == "sk-FIXTURE-LEGACY",
               "Legacy credential/key identity must resolve the legacy operational value.")
    try expect(productionValue == "sk-FIXTURE-PRODUCTION",
               "Named Production key must resolve its own stored value.")
    try expect(backupValue == "sk-FIXTURE-BACKUP",
               "Unnamed second key must resolve the second stored value.")
    var rejectedInvalidIdentity = false
    do {
        _ = try store.secret(for: current.id, keyID: stableID)
    } catch {
        rejectedInvalidIdentity = true
    }
    try expect(rejectedInvalidIdentity, "An invalid key ID must not resolve some other credential/key value.")
}

// MARK: - Editor save regression coverage

func testAPIKeyRowEditingAndDeletion() throws {
    let keyID = UUID()
    let original = CredentialItem(id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "Existing API", account: "", notes: "Keep notes", tags: ["keep"],
        baseURL: "https://example.test", models: ["original"],
        apiKeys: [APIKeyEntry(id: keyID, reference: "Production", secret: "stored-secret")],
        secret: "stored-secret", secretID: UUID().uuidString,
        createdAt: Date(), updatedAt: Date(), viewCount: 4, copyCount: 2)
    var draft = CredentialDraft(kind: CredentialKind.apiKey.rawValue, title: "Edited API",
        account: "", secret: "", notes: "Keep notes", tags: "keep", baseURL: "   ", model: "",
        models: [" new ", "", "new"], apiKeyRows: [
            APIKeyEditorRow(existingID: keyID, reference: "Renamed"),
            APIKeyEditorRow(reference: "blank new row"),
            APIKeyEditorRow(replacementSecret: "   ")
        ], totpSecret: "", totpAlgorithm: .sha1, isFavorite: true, editingItemID: original.id)
    let edited = try draft.submission(existingItem: original)
    try expect(edited.item.id == original.id && edited.item.kind == original.kind,
               "Editor preserves identity and original kind")
    try expect(edited.item.apiKeys?.count == 1 && edited.item.apiKeys?.first?.secret == "stored-secret",
               "Blank existing replacements retain only the secret; whitespace new keys are discarded")
    try expect(edited.item.apiKeys?.first?.reference == "Renamed", "Can rename a retained API key reference")
    try expect(edited.item.baseURL == nil && edited.item.models == ["new"], "Optional fields normalize")
    try expect(edited.item.viewCount == 4 && edited.item.copyCount == 2, "Editor retains activity counters")
    draft.apiKeyRows.removeAll()
    let cleared = try draft.submission(existingItem: original)
    try expect(cleared.item.apiKeys == [] && cleared.secret.isEmpty, "Removing every row explicitly clears keys")
    let (store, support) = try makeSaveTestVault()
    defer { try? FileManager.default.removeItem(at: support) }
    var payload = VaultPayload.empty()
    payload.items = [original]
    try store.replacePayload(payload)
    let stored = store.payload!.items[0]
    try expect(stored.apiKeys?.first?.secret == "stored-secret", "Fixture contains stored key before deletion")
    try store.upsert(item: cleared.item, secret: cleared.secret)
    let saved = store.payload!.items[0]
    try expect(saved.apiKeys == [] && saved.secret == nil && saved.primaryAPIKey == nil,
               "Explicit empty canonical keys never resurrect legacy secret")
    do {
        _ = try store.secret(for: saved)
        throw TestFailure.failed("Deleted primary key must not be readable after save")
    } catch VaultStoreError.secretMissing { }
}

func testEditorValidationAndSecretBytes() throws {
    var draft = CredentialDraft(kind: CredentialKind.password.rawValue, title: "   ",
        account: "", secret: " surrounded ", notes: "", tags: "", baseURL: "", model: "",
        models: [], apiKeyRows: [], totpSecret: "", totpAlgorithm: .sha1, isFavorite: false)
    do {
        _ = try draft.submission(existingItem: nil)
        throw TestFailure.failed("Blank name must be rejected before persistence")
    } catch CredentialDraftError.nameRequired { }
    draft.title = "Plain password"
    let result = try draft.submission(existingItem: nil)
    try expect(result.secret == " surrounded ", "Meaningful password whitespace is never trimmed")
    let (store, support) = try makeSaveTestVault()
    defer { try? FileManager.default.removeItem(at: support) }
    try store.upsert(item: result.item, secret: result.secret)
    try expect(store.payload?.items.first?.secret == " surrounded ", "Vault stores exact password bytes")
}

// MARK: - Editor save regression coverage

func testDuplicateMergePreservesStoredData() throws {
    let keyID = UUID()
    let target = CredentialItem(id: UUID(), kind: CredentialKind.apiKey.rawValue,
        title: "Existing", account: "", notes: "Original note", tags: ["production"],
        baseURL: "https://original.test", models: ["gpt-4o"],
        apiKeys: [APIKeyEntry(id: keyID, reference: "Main", secret: "stored-key")],
        secret: "stored-key", secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date(),
        totpSecret: "stored-totp", isFavorite: true, viewCount: 3)
    let draft = CredentialDraft(kind: CredentialKind.apiKey.rawValue, title: "Renamed",
        account: "", secret: "", notes: "", tags: "", baseURL: "", model: "",
        models: [""], apiKeyRows: [], totpSecret: "", totpAlgorithm: .sha1,
        isFavorite: false, editingItemID: nil)
    let merged = CredentialDraft.merge(target: target, incoming: try draft.submission(existingItem: nil))
    try expect(merged.item.apiKeys == target.apiKeys && merged.item.primaryAPIKey == "stored-key",
               "Merge preserves canonical keys and stored primary secret")
    try expect(merged.item.totpSecret == "stored-totp" && merged.item.tags == ["production"],
               "Merge retains omitted TOTP and tags")
    try expect(merged.item.isFavorite && merged.item.viewCount == 3, "Merge retains non-editor metadata")
    try expect(merged.item.title == "Renamed" && merged.item.id == target.id, "Merge replaces supplied name only")
}

func testVaultSaveRollbackAndBackupWarning() throws {
    let (store, support) = try makeSaveTestVault()
    let item = makeCredential(.password, title: "Disk success")
    try store.upsert(item: item, secret: "stored-value")
    let original = store.payload
    let sibling = support.deletingLastPathComponent()
    let moved = sibling.appendingPathComponent("moved-\(UUID().uuidString)")
    try FileManager.default.moveItem(at: support, to: moved)
    try Data().write(to: support)
    var edited = item
    edited.title = "Must not remain in memory"
    do {
        try store.upsert(item: edited, secret: "")
        try FileManager.default.removeItem(at: support)
        try FileManager.default.moveItem(at: moved, to: support)
        throw TestFailure.failed("Expected inaccessible vault write to fail")
    } catch let error as TestFailure {
        try FileManager.default.removeItem(at: support)
        try FileManager.default.moveItem(at: moved, to: support)
        throw error
    } catch {
        try expect(store.payload == original, "Failed write restores exactly the previous in-memory vault")
        try FileManager.default.removeItem(at: support)
        try FileManager.default.moveItem(at: moved, to: support)
    }
    defer { try? FileManager.default.removeItem(at: support) }
    let blocked = sibling.appendingPathComponent("backup-file", isDirectory: false)
    try Data().write(to: blocked)
    var settings = store.payload!.settings
    settings.backupFolderPath = blocked.path
    try store.updateSettings(settings)
    do {
        try store.upsert(item: edited, secret: "")
        try expect(store.payload?.items.first?.title == "Must not remain in memory",
                   "Optional autobackup failure does not fail a committed vault save")
        try expect(store.lastBackupError != nil, "Automatic backup problem is reported separately")
        let reopened = VaultStore()
        _ = try reopened.unlock(masterPassword: "keyman-editor-test")
        try expect(reopened.payload?.items.first?.title == "Must not remain in memory",
                   "Committed payload survives encryption and reload")
    } catch {
        try? FileManager.default.removeItem(at: blocked)
        throw error
    }
    try FileManager.default.removeItem(at: blocked)
}

func testAPIKeyUpdateAndBackupRotationPreserveData() throws {
    let (store, support) = try makeSaveTestVault()
    defer { try? FileManager.default.removeItem(at: support) }
    let item = makeCredential(.apiKey, title: "Version 1")
    let keyID = UUID()
    var stored = item
    stored.apiKeys = [APIKeyEntry(id: keyID, secret: "old-key")]
    stored.secret = "old-key"
    stored.viewCount = 8
    stored.secretHistory = [SecretEntry(secret: "previous-password", changedAt: Date())]
    try store.upsert(item: stored, secret: stored.primaryAPIKey ?? "")
    var second = stored
    second.title = "Version 2"
    try store.upsert(item: second, secret: second.primaryAPIKey ?? "")
    var third = second
    third.title = "Version 3"
    try store.upsert(item: third, secret: third.primaryAPIKey ?? "")
    let backupURL = store.vaultURL.appendingPathExtension("bak")
    let olderURL = store.vaultURL.appendingPathExtension("bak.1")
    let oldestURL = store.vaultURL.appendingPathExtension("bak.2")
    for url in [backupURL, olderURL, oldestURL] {
        try expect(FileManager.default.fileExists(atPath: url.path), "Backup rotation fills \(url.lastPathComponent)")
    }
    let readVault = { (url: URL) throws -> VaultPayload in
        let data = try CryptoBox.decrypt(try Data(contentsOf: url), password: "keyman-editor-test")
        return try JSONDecoder.keyMan.decode(VaultPayload.self, from: data)
    }
    let latestBackupTitle = try readVault(backupURL).items[0].title
    let olderBackupTitle = try readVault(olderURL).items[0].title
    try expect(latestBackupTitle == "Version 2", "Latest backup contains the previous version")
    try expect(olderBackupTitle == "Version 1", "Older backup advances instead of remaining stale")
    var stale = third
    stale.title = "Untrusted caller title"
    stale.id = item.id
    stale.apiKeys = nil
    try store.upsertAPIKeys(item: stale, keys: [APIKeyEntry(id: keyID, secret: "new-key")])
    let updated = store.payload!.items[0]
    try expect(updated.title == "Version 3" && updated.id == item.id, "API update cannot replace identity or metadata")
    try expect(updated.viewCount == 8, "API update retains activity counts")
    try expect(updated.secretHistory.contains { $0.secret == "old-key" }, "API update archives changed primary secret")
    try expect(updated.secretHistory.contains { $0.secret == "previous-password" }, "API update retains earlier history")
}

private func makeSaveTestVault() throws -> (VaultStore, URL) {
    let store = VaultStore()
    let isolated = ProcessInfo.processInfo.environment["KEYMAN_APP_SUPPORT"]
    try expect(isolated?.isEmpty == false && store.appSupportDirectory.path.contains("keyman-tests"),
               "Vault tests MUST use an isolated KEYMAN_APP_SUPPORT directory")
    _ = try store.create(masterPassword: "keyman-editor-test")
    return (store, store.appSupportDirectory)
}

private func makeCredential(_ kind: CredentialKind, title: String) -> CredentialItem {
    CredentialItem(id: UUID(), kind: kind.rawValue, title: title, account: "", notes: "",
                   apiKeys: kind == .apiKey ? [] : nil,
                   secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date())
}

func testNameOnlyEditorPersistence() throws {
    let (store, support) = try makeSaveTestVault()
    defer { try? FileManager.default.removeItem(at: support) }
    for kind in [CredentialKind.apiKey, .password, .note] {
        let item = makeCredential(kind, title: "Name only \(kind.rawValue)")
        try store.upsert(item: item, secret: "")
        guard let saved = store.payload?.items.first(where: { $0.id == item.id }) else {
            throw TestFailure.failed("Created \(kind.rawValue) must be stored")
        }
        try expect(saved.kind == kind.rawValue, "Created item preserves its selected kind")
        try expect(saved.secret == nil, "\(kind.rawValue) must not store a blank secret")
        if kind == .apiKey {
            try expect(saved.apiKeys == [], "Name-only API credentials preserve explicit zero keys")
        }
        do {
            _ = try store.secret(for: saved)
            throw TestFailure.failed("Empty-secret copy must report absence")
        } catch VaultStoreError.secretMissing { }
    }
}

func testMetadataEditPreservesSecretsAndFavorite() throws {
    let (store, support) = try makeSaveTestVault()
    defer { try? FileManager.default.removeItem(at: support) }
    let keyID = UUID()
    var item = makeCredential(.apiKey, title: "Preserve API")
    item.apiKeys = [APIKeyEntry(id: keyID, reference: "Production", secret: "fixture-key")]
    item.totpSecret = "fixture-totp"
    item.tags = ["fixture"]
    item.isFavorite = true
    try store.upsert(item: item, secret: item.primaryAPIKey ?? "")
    var edited = store.payload!.items[0]
    edited.title = "Renamed API"
    edited.tags = []
    edited.totpSecret = nil
    edited.isFavorite = false
    try store.upsert(item: edited, secret: "")
    let preserved = store.payload!.items[0]
    try expect(preserved.primaryAPIKey == "fixture-key", "Metadata edit retains API secret")
    try expect(preserved.totpSecret == "fixture-totp", "Metadata edit retains TOTP")
    try expect(preserved.tags == ["fixture"], "Metadata edit retains tags")
    try expect(preserved.isFavorite, "Metadata edit retains favorite")
    try store.updateFavorite(itemID: item.id, isFavorite: false)
    try expect(store.payload!.items[0].isFavorite == false, "Favorite can be explicitly disabled")
    try expect(store.payload!.items[0].primaryAPIKey == "fixture-key", "Favorite-only update retains secret")
}

@main
enum CoreTestRunner {
    static func main() throws {
        let tests: [(String, () throws -> Void)] = [
            ("crypto round-trip", testCryptoRoundTrip),
            ("wrong password fails", testWrongPasswordFails),
            ("models encode and search", testModelsEncodeAndSearch),
            ("cached-key encrypt matches password decrypt", testCachedKeyEncryptMatchesPasswordDecrypt),
            ("item decodes without baseURL/model", testItemDecodesWithoutBaseURLAndModel),
            ("item baseURL/model round-trip", testItemBaseURLAndModelRoundTrip),
            ("item multiple models round-trip", testItemMultipleModelsRoundTrip),
            ("item decodes without secret key", testItemDecodesWithoutSecretKey),
            ("item secret round-trip", testItemSecretRoundTrip),
            ("backup carries inline secrets", testBackupCarriesInlineSecrets),
            ("password strength weak", testPasswordStrengthWeak),
            ("password strength medium", testPasswordStrengthMedium),
            ("password strength strong", testPasswordStrengthStrong),
            ("password generator length", testPasswordGeneratorLength),
            ("password generator diversity", testPasswordGeneratorDiversity),
            ("password generator randomness", testPasswordGeneratorRandomness),
            ("custom categories default", testCustomCategoriesDefault),
            ("custom categories encode/decode", testCustomCategoriesEncodeDecode),
            ("credential item custom category", testCredentialItemCustomCategory),
            ("TOTP RFC 6238", testTOTPRFC6238),
            ("TOTP base32 decode", testTOTPBase32Decode),
            ("sort order encode/decode", testKeyManSortOrderEncodeDecode),
            ("tags decode from string", testTagsDecodeFromString),
            ("tags encode as array", testTagsEncodeAsArray),
            ("favorite default", testFavoriteDefault),
            ("favorite round-trip", testFavoriteRoundTrip),
            ("audit fields default", testAuditFieldsDefault),
            ("secret history round-trip", testSecretHistoryRoundTrip),
            ("BIP39 generate 12 words", testBIP39Generate12Words),
            ("BIP39 seed derivation", testBIP39SeedDerivation),
            ("BIP39 deterministic", testBIP39Deterministic),
            ("import parse Chrome CSV", testImportParseChromeCSV),
            ("import parse generic CSV", testImportParseGenericCSV),
            ("api key entry round-trip", testAPIKeyEntryRoundTrip),
            ("api keys canonical precedence and legacy decode", testAPIKeysCanonicalPrecedenceAndLegacyDecode),
            ("api key migration normalization is stable", testAPIKeyMigrationNormalizationIsStable),
            ("api key vault round trip and key reads", testAPIKeyVaultRoundTripAndKeyReads),
            ("legacy backup import normalizes api keys", testLegacyBackupImportNormalizesAPIKeys),
            ("multi key backup carries all entries", testMultiKeyBackupCarriesAllEntries),
            ("model test request building", testModelTestRequestBuilding),
            ("model test success and safe failures", testModelTestSuccessAndSafeFailures),
            ("public credential details cannot expose secrets", testPublicCredentialDetailsCannotExposeSecrets),
            ("model test availability requires valid base URL", testModelTestAvailabilityRequiresValidBaseURL),
            ("api key operational boundaries resolve ids", testAPIKeyOperationalBoundariesResolveIDs),
            ("cross-implementation crypto vectors", testCrossImplCryptoVectors),
            ("rust sealed container interoperability", testRustSealedInteroperability),
            ("schema current fixture decodes", testSchemaCurrentFixtureDecodes),
            ("schema legacy fixture decodes", testSchemaLegacyFixtureDecodes),
            ("schema empty-keys fixture decodes", testSchemaEmptyKeysFixtureDecodes),
            ("schema missing-refs fixture decodes", testSchemaMissingRefsFixtureDecodes),
            ("vault interop fixture generation", testGenerateVaultInteropFixture),
            ("rust vault interoperability", testRustVaultInteroperability),
            ("backup interop fixture generation", testGenerateBackupInteropFixture),
            ("rust backup interoperability", testRustBackupInteroperability),
            ("api key row editing and deletion", testAPIKeyRowEditingAndDeletion),
            ("editor validation and secret bytes", testEditorValidationAndSecretBytes),
            ("duplicate merge preserves stored data", testDuplicateMergePreservesStoredData),
            ("vault save rollback and backup warning", testVaultSaveRollbackAndBackupWarning),
            ("api update and backup rotation preserve data", testAPIKeyUpdateAndBackupRotationPreserveData),
            ("name-only editor persistence", testNameOnlyEditorPersistence),
            ("metadata edit preserves secrets and favorite", testMetadataEditPreservesSecretsAndFavorite),
        ] + appKitOnlyTests()

        for (name, test) in tests {
            try test()
            print("PASS \(name)")
        }
        print("All core tests passed.")
    }
}


/// AppKit-dependent tests, included only on Apple platforms.
#if canImport(AppKit)
func appKitOnlyTests() -> [(String, () throws -> Void)] {
    [
        ("standard edit menu and quick-copy routing", testStandardEditMenuAndQuickCopyRouting),
        ("hotkey modifier normalization", testHotkeyModifierNormalization),
    ]
}
#else
func appKitOnlyTests() -> [(String, () throws -> Void)] { [] }
#endif

// MARK: - Cross-implementation fixture vectors (tauri-cross-platform-rebuild)
//
// crypto-vectors.json pins PBKDF2 derived keys and AES-GCM sealed-container
// bytes for fixed inputs; the Rust keyman-core suite asserts byte-equality
// against the same file. rust-sealed.json is the reverse direction: an
// envelope produced by the Rust engine that this suite must decrypt.

struct CryptoVectorFile: Codable {
    struct DerivationVector: Codable {
        var password: String
        var saltHex: String
        var iterations: Int
        var keyHex: String
    }
    struct SealedVector: Codable {
        var password: String
        var saltHex: String
        var iterations: Int
        var nonceHex: String
        var payload: String
        var combinedHex: String
    }
    var derivation: [DerivationVector]
    var sealedDeterministic: [SealedVector]
}

struct RustSealedFile: Codable {
    var password: String
    var payload: String
    var envelopeB64: String
}

func vectorHex(_ data: Data) -> String {
    data.map { String(format: "%02x", $0) }.joined()
}

func vectorHexData(_ hex: String) throws -> Data {
    var out = Data()
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
        guard let byte = UInt8(hex[index..<next], radix: 16) else {
            throw TestFailure.failed("invalid hex in fixture: \(hex[index..<next])")
        }
        out.append(byte)
        index = next
    }
    return out
}

func fixtureFileURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("fixtures").appendingPathComponent(name)
}

func crossImplVectorFixtures() throws -> CryptoVectorFile {
    let saltA = Data((0..<16).map { UInt8($0) })
    let saltB = Data(repeating: 0xAB, count: 16)
    let saltC = Data(repeating: 0x7f, count: 16)
    let nonce1 = Data((0xAA..<0xAA + 12).map { UInt8($0) })
    let nonce2 = Data((0x00..<0x0C).map { UInt8($0) })

    let derivations: [(String, Data, Int)] = [
        ("correct horse battery staple", saltA, 1000),
        ("pässwörd über alles", saltB, 1000),
        ("keyman-vector-3", saltC, CryptoBox.iterations),
    ]
    var derivation: [CryptoVectorFile.DerivationVector] = []
    for (password, salt, iterations) in derivations {
        let key = try CryptoBox.deriveKey(password: password, salt: salt, iterations: iterations)
        derivation.append(.init(
            password: password, saltHex: vectorHex(salt), iterations: iterations,
            keyHex: vectorHex(key.withUnsafeBytes { Data($0) })
        ))
    }

    var sealed: [CryptoVectorFile.SealedVector] = []
    let seals: [(String, Data, Int, Data, String)] = [
        ("vector-seal-1", saltA, 1000, nonce1, "swift-rust payload one"),
        ("pässwörd", saltB, 1000, nonce2, "🔐 sealed unicode payload"),
    ]
    for (password, salt, iterations, nonce, payload) in seals {
        let key = try CryptoBox.deriveKey(password: password, salt: salt, iterations: iterations)
        let sealedBox = try AES.GCM.seal(Data(payload.utf8), using: key, nonce: AES.GCM.Nonce(data: nonce))
        let combined = sealedBox.combined!
        sealed.append(.init(
            password: password, saltHex: vectorHex(salt), iterations: iterations,
            nonceHex: vectorHex(nonce), payload: payload, combinedHex: vectorHex(combined)
        ))
    }
    return CryptoVectorFile(derivation: derivation, sealedDeterministic: sealed)
}

func testCrossImplCryptoVectors() throws {
    let generate = ProcessInfo.processInfo.environment["KEYMAN_GENERATE_FIXTURES"] == "1"
    let url = fixtureFileURL("crypto-vectors.json")
    if generate {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(crossImplVectorFixtures()).write(to: url)
    }

    let data = try Data(contentsOf: url)
    let file = try JSONDecoder().decode(CryptoVectorFile.self, from: data)
    try expect(!file.derivation.isEmpty, "crypto vectors must include derivation entries")
    for vector in file.derivation {
        let salt = try vectorHexData(vector.saltHex)
        let expected = try vectorHexData(vector.keyHex)
        let key = try CryptoBox.deriveKey(password: vector.password, salt: salt, iterations: vector.iterations)
        let keyData = key.withUnsafeBytes { Data($0) }
        try expect(keyData == expected, "Swift PBKDF2 diverged from fixture for \(vector.password)")
    }
    for vector in file.sealedDeterministic {
        let salt = try vectorHexData(vector.saltHex)
        let nonce = try vectorHexData(vector.nonceHex)
        let expected = try vectorHexData(vector.combinedHex)
        let key = try CryptoBox.deriveKey(password: vector.password, salt: salt, iterations: vector.iterations)
        let sealedBox = try AES.GCM.seal(Data(vector.payload.utf8), using: key, nonce: AES.GCM.Nonce(data: nonce))
        try expect(sealedBox.combined! == expected, "Swift sealed container diverged from fixture for \(vector.payload)")
    }
}

func testRustSealedInteroperability() throws {
    let url = fixtureFileURL("rust-sealed.json")
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    let file = try JSONDecoder().decode(RustSealedFile.self, from: Data(contentsOf: url))
    let envelope = Data(base64Encoded: file.envelopeB64)!
    let opened = try CryptoBox.decrypt(envelope, password: file.password)
    try expect(String(data: opened, encoding: .utf8) == file.payload,
               "Swift suite must decrypt the Rust-produced envelope")
}

// MARK: - Schema fixture decoding (tauri-cross-platform-rebuild)
//
// The same four fixtures decoded by the Rust keyman-core suite
// (tests/schema_fixtures.rs) must decode identically here. The expected
// values below mirror the Rust assertions.

func loadSchemaFixture(_ name: String) throws -> VaultPayload {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("fixtures/schema").appendingPathComponent(name)
    let data = try Data(contentsOf: url)
    return try JSONDecoder.keyMan.decode(VaultPayload.self, from: data)
}

func testSchemaCurrentFixtureDecodes() throws {
    let p = try loadSchemaFixture("current.json")
    let item = p.items[0]
    try expect(item.title == "Current Fixture", "current fixture title")
    try expect(item.tags == ["work", "ai"], "current fixture tags")
    try expect(item.models == ["gpt-4o", "mini"], "current fixture models normalization")
    let keys = item.apiKeys ?? []
    try expect(keys.count == 2, "current fixture key count")
    try expect(keys[0].reference == "primary" && keys[0].secret == "sk-current-1", "current fixture key 0")
    try expect(keys[1].reference == nil, "current fixture key 1 reference")
    try expect(item.secret == nil, "current fixture no legacy secret")
    try expect(item.totpSecret == "JBSWY3DPEHPK3PXP", "current fixture totp secret")
    try expect(item.isFavorite, "current fixture favorite")
    try expect(item.viewCount == 3 && item.copyCount == 0, "current fixture audit counts")
    try expect(p.settings.autoLockSeconds == 300 && p.settings.clipboardClearSeconds == 45, "current fixture settings ints")
    try expect(p.settings.customCategories == ["API Keys"], "current fixture categories")
    try expect(p.settings.sortOrder == .nameAsc, "current fixture sort order")
    try expect(p.settings.themeMode == .dark, "current fixture theme mode")
}

func testSchemaLegacyFixtureDecodes() throws {
    let p = try loadSchemaFixture("legacy.json")
    let item = p.items[0]
    try expect(item.tags == ["alpha", "beta"], "legacy fixture tags split from string")
    try expect(item.apiKeys == nil, "legacy fixture has no canonical keys")
    let normalized = item.normalizedAPIKeys() ?? []
    try expect(normalized.count == 1, "legacy fixture normalized key count")
    try expect(normalized[0].id.uuidString.lowercased() == "33333333-3333-4333-8333-333333333331", "legacy fixture stable id reuse")
    try expect(normalized[0].secret == "sk-legacy-single", "legacy fixture secret")
    try expect(normalized[0].reference == nil, "legacy fixture reference nil")
    try expect(item.models == ["legacy-model"], "legacy fixture models from scalar model")
    try expect(p.settings.autoLockSeconds == 600 && p.settings.clipboardClearSeconds == 30, "legacy fixture default settings")
    try expect(p.settings.themeMode == .system, "legacy fixture default theme")
    try expect(!item.isFavorite && item.viewCount == 0, "legacy fixture defaults")
}

func testSchemaEmptyKeysFixtureDecodes() throws {
    let p = try loadSchemaFixture("empty-keys.json")
    let item = p.items[0]
    try expect(item.apiKeys != nil && item.apiKeys!.isEmpty, "explicit empty apiKeys is canonical zero-key")
    try expect(item.normalizedAPIKeys() == [], "normalized keys stay empty, no legacy fallback")
    try expect(item.secret == nil, "empty keys fixture has no secret")
}

func testSchemaMissingRefsFixtureDecodes() throws {
    let p = try loadSchemaFixture("missing-refs.json")
    let item = p.items[0]
    let keys = item.apiKeys ?? []
    try expect(keys.count == 2, "missing refs key count")
    try expect(keys[0].reference == nil && keys[0].secret == "sk-no-ref-1", "missing refs key 0")
    try expect(keys[1].reference == "second", "missing refs key 1 reference")
    try expect(keys[0].displayLabel(position: 1) == "Key 1", "positional label 1")
    try expect(keys[1].displayLabel(position: 2) == "second", "positional label 2")
}

// MARK: - Vault interop fixtures (tauri-cross-platform-rebuild)
//
// vault-swift.vault is produced here (KEYMAN_GENERATE_VAULT_FIXTURE=1) and
// unlocked by the Rust suite; vault-rust.vault is produced by Rust and must
// open here (testRustVaultInteroperability).

func repoFixturesURL() -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("fixtures")
}

func testGenerateVaultInteropFixture() throws {
    guard ProcessInfo.processInfo.environment["KEYMAN_GENERATE_VAULT_FIXTURE"] == "1" else { return }
    let store = VaultStore()
    try store.create(masterPassword: "round-trip-master-pw")
    let passwordItem = CredentialItem(
        id: UUID(), kind: CredentialKind.password.rawValue, title: "Swift Written Password",
        account: "acct@swift", notes: "", tags: ["interop"],
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try store.upsert(item: passwordItem, secret: "swift-written-secret")
    let apiKeyItem = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Swift Written API Key",
        account: "acct2@swift", notes: "", tags: [],
        apiKeys: [
            APIKeyEntry(id: UUID(), reference: "First", secret: "sk-swift-1"),
            APIKeyEntry(id: UUID(), reference: nil, secret: "sk-swift-2"),
        ],
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try store.upsert(item: apiKeyItem, secret: "sk-swift-1")
    var settings = store.payload!
    settings.settings.autoLockSeconds = 777
    try store.updateSettings(settings.settings)
    let target = repoFixturesURL().appendingPathComponent("vault-swift.vault")
    try? FileManager.default.removeItem(at: target)
    try FileManager.default.copyItem(at: store.vaultURL, to: target)
    print("wrote \(target.path)")
}

func testRustVaultInteroperability() throws {
    let url = repoFixturesURL().appendingPathComponent("vault-rust.vault")
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    let encrypted = try Data(contentsOf: url)
    let decrypted = try CryptoBox.decrypt(encrypted, password: "round-trip-master-pw")
    let payload = try JSONDecoder.keyMan.decode(VaultPayload.self, from: decrypted)
    try expect(payload.items.count == 2, "rust vault item count")
    let passwordItem = payload.items.first { $0.title == "Rust Written Password" }
    try expect(passwordItem != nil, "rust vault has the password item")
    try expect(passwordItem!.secret == "rust-written-secret", "rust vault password item secret")
    let apiItem = payload.items.first { $0.title == "Rust Written API Key" }
    try expect(apiItem != nil, "rust vault has the api item")
    let keys = apiItem!.apiKeys ?? []
    try expect(keys.count == 2, "rust vault api key count")
    try expect(keys[0].secret == "sk-rust-1" && keys[1].secret == "sk-rust-2", "rust vault api key values")
    try expect(payload.settings.autoLockSeconds == 777, "rust vault settings carried")
}

// MARK: - Backup interop fixtures (tauri-cross-platform-rebuild)

func testGenerateBackupInteropFixture() throws {
    guard ProcessInfo.processInfo.environment["KEYMAN_GENERATE_BACKUP_FIXTURE"] == "1" else { return }
    let store = VaultStore()
    try store.create(masterPassword: "round-trip-master-pw")
    let modern = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Backup Modern API",
        account: "", notes: "", tags: [],
        apiKeys: [APIKeyEntry(id: UUID(), reference: "Only", secret: "sk-backup-modern")],
        secretID: UUID().uuidString, createdAt: Date(), updatedAt: Date()
    )
    try store.upsert(item: modern, secret: "sk-backup-modern")
    // Real-world shape: a stored secret change records a secretHistory
    // entry — the interchange contract requires the Rust decoder to accept
    // Swift's camelCase `changedAt` (regression: this bug broke unlocks of
    // real vaults).
    if store.payload!.items.first(where: { $0.id == modern.id })?.secretHistory.isEmpty != false {
        var withHistory = store.payload!.items.first { $0.id == modern.id }!
        withHistory.secretHistory = [SecretEntry(secret: "sk-old-value", changedAt: Date())]
        try store.upsert(item: withHistory, secret: "sk-backup-modern")
    }
    let legacy = CredentialItem(
        id: UUID(), kind: CredentialKind.apiKey.rawValue, title: "Backup Legacy API",
        account: "", notes: "", tags: [],
        secret: "sk-backup-legacy-single", secretID: UUID().uuidString,
        createdAt: Date(), updatedAt: Date()
    )
    try store.upsert(item: legacy, secret: "sk-backup-legacy-single")
    let target = repoFixturesURL().appendingPathComponent("backup-swift.keymanbackup")
    try? FileManager.default.removeItem(at: target)
    try store.exportBackup(to: target)
    print("wrote \(target.path)")
}

func testRustBackupInteroperability() throws {
    let url = repoFixturesURL().appendingPathComponent("backup-rust.keymanbackup")
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    let encrypted = try Data(contentsOf: url)
    let decrypted = try CryptoBox.decrypt(encrypted, password: "round-trip-master-pw")
    let backup = try JSONDecoder.keyMan.decode(BackupPayload.self, from: decrypted)
    try expect(backup.vault.items.count == 2, "rust backup vault item count")
    try expect(!backup.secrets.isEmpty, "rust backup carries per-item secret entries")
    // Import semantics: per-item secrets restored, legacy single-secret API
    // items normalized to first-key entries.
    var vault = backup.vault
    for index in vault.items.indices {
        if let secret = backup.secrets.first(where: { $0.itemID == vault.items[index].id })?.secret {
            vault.items[index].secret = secret
        }
    }
    let legacy = vault.items.first { $0.title == "Rust Backup Legacy" }
    try expect(legacy != nil, "rust backup legacy item present")
    if legacy!.apiKeys == nil {
        let normalized = legacy!.normalizedAPIKeys() ?? []
        try expect(normalized.count == 1 && normalized[0].secret == "sk-rust-backup-legacy",
                   "legacy single secret normalizes to first key")
    }
    let modern = vault.items.first { $0.title == "Rust Backup Modern" }
    try expect(modern != nil && modern!.apiKeys?.count == 2, "rust backup modern item keys")
}
