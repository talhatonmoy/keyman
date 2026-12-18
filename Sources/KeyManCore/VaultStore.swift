#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

public enum VaultStoreError: LocalizedError {
    case noActiveVault
    case weakMasterPassword
    case secretMissing
    case vaultInUse
    case staleLockFile

    public var errorDescription: String? {
        switch self {
        case .noActiveVault:
            return "No unlocked vault is available."
        case .weakMasterPassword:
            return "Use a master password with at least 8 characters."
        case .secretMissing:
            return "No secret is stored for this item. Re-enter it or import a backup."
        case .vaultInUse:
            return "KeyMan is already running with an unlocked vault."
        case .staleLockFile:
            return "A stale lock file was found. The previous instance may have crashed."
        }
    }
}

public final class VaultStore {
    private let keychain: KeychainService
    public var password: String?
    public var cachedKey: SymmetricKey?
    public var cachedSalt: Data?
    public var payload: VaultPayload?
    /// Number of secrets that could not be migrated from the Keychain during the
    /// most recent unlock (items whose Keychain entry was unreadable, e.g. due
    /// to a signature-bound ACL after an app rebuild). Zero when not set.
    public var lastMigrationLossCount: Int = 0
    public private(set) var lastBackupError: Error?
    private let currentPID = ProcessInfo.processInfo.processIdentifier

    public init(keychain: KeychainService = .shared) {
        self.keychain = keychain
    }

    public var appSupportDirectory: URL {
        #if DEBUG
        // Isolated support directory for UI/regression fixtures. Never read a
        // real user vault when this is explicitly supplied to a test launch.
        if let override = ProcessInfo.processInfo.environment["KEYMAN_APP_SUPPORT"],
           !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
                .appendingPathComponent("KeyMan", isDirectory: true)
        }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("KeyMan", isDirectory: true)
    }

    public var vaultURL: URL {
        appSupportDirectory.appendingPathComponent("keyman.vault")
    }

    public var lockFileURL: URL {
        appSupportDirectory.appendingPathComponent("keyman.lock")
    }

    public var hasVault: Bool {
        FileManager.default.fileExists(atPath: vaultURL.path)
    }

    // MARK: - Lock file

    public func acquireLock() throws {
        if FileManager.default.fileExists(atPath: lockFileURL.path) {
            if let parsed = parsedLock(), let pid = parsed.pid, let timestamp = parsed.timestamp {
                let isRunning = kill(pid, 0) == 0
                let isStale = Date().timeIntervalSince(timestamp) > 1800 // 30 min
                if pid == currentPID {
                    // Our own lock: refresh it instead of treating it as a
                    // conflict or a stale lock left by another instance.
                    writeLockFile()
                    return
                }
                if isRunning && !isStale {
                    throw VaultStoreError.vaultInUse
                }
                if !isRunning || isStale {
                    // Stale lock — caller must confirm break via alert.
                    // We signal this as a specific error; the caller handles the dialog.
                    throw VaultStoreError.staleLockFile
                }
            }
            // If we can't parse the lock file, treat as stale and remove
        }
        writeLockFile()
    }

    /// True when a lock file exists that belongs to a dead process or is older
    /// than the stale threshold. Used by AppState to offer a confirmed break
    /// instead of silently failing every unlock attempt.
    public func hasStaleLock() -> Bool {
        guard FileManager.default.fileExists(atPath: lockFileURL.path) else { return false }
        guard let parsed = parsedLock(), let pid = parsed.pid, let timestamp = parsed.timestamp else {
            return true
        }
        if pid == currentPID { return false }
        let isRunning = kill(pid, 0) == 0
        let isStale = Date().timeIntervalSince(timestamp) > 1800
        return !isRunning || isStale
    }

    private func parsedLock() -> (pid: Int32?, timestamp: Date?)? {
        guard let contents = try? String(contentsOf: lockFileURL, encoding: .utf8) else { return nil }
        var pid: Int32?
        var timestamp: Date?
        let fmt = ISO8601DateFormatter()
        for line in contents.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                let key = parts[0].trimmingCharacters(in: .whitespaces)
                let val = parts[1].trimmingCharacters(in: .whitespaces)
                if key == "pid" { pid = Int32(val) }
                if key == "timestamp" { timestamp = fmt.date(from: val) }
            }
        }
        return (pid, timestamp)
    }

    public func breakStaleLock() throws {
        try? FileManager.default.removeItem(at: lockFileURL)
        writeLockFile()
    }

    public func releaseLock() {
        try? FileManager.default.removeItem(at: lockFileURL)
    }

    /// Refresh the timestamp of a lock this process already owns. Without a
    /// heartbeat, a long unlocked session looks stale after the 30-minute
    /// threshold and another instance can break a live lock.
    public func refreshLockHeartbeat() {
        guard FileManager.default.fileExists(atPath: lockFileURL.path),
              let parsed = parsedLock(), let pid = parsed.pid, pid == currentPID else { return }
        writeLockFile()
    }

    private func writeLockFile() {
        let fmt = ISO8601DateFormatter()
        let content = "pid=\(currentPID)\ntimestamp=\(fmt.string(from: Date()))\n"
        try? content.write(to: lockFileURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Vault operations

    public func create(masterPassword: String) throws -> VaultPayload {
        guard masterPassword.count >= 8 else { throw VaultStoreError.weakMasterPassword }
        try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        let salt = CryptoBox.randomSalt()
        password = masterPassword
        cachedSalt = salt
        cachedKey = try CryptoBox.deriveKey(password: masterPassword, salt: salt, iterations: CryptoBox.iterations)
        var vault = VaultPayload.empty()
        vault.updatedAt = Date()
        try commit(vault)
        return vault
    }

    public func unlock(masterPassword: String) throws -> VaultPayload {
        let encrypted = try Data(contentsOf: vaultURL)
        let decrypted = try CryptoBox.decrypt(encrypted, password: masterPassword)
        var vault = try JSONDecoder.keyMan.decode(VaultPayload.self, from: decrypted)
        // The single-writer lock is taken automatically on unlock; a live
        // instance already holding it is respected. A wrong password fails
        // above, before this line, so it can never leak the lock.
        try acquireLock()
        password = masterPassword
        cachedSalt = try CryptoBox.salt(of: encrypted)
        cachedKey = try CryptoBox.deriveKey(from: encrypted, password: masterPassword)

        // Migrate legacy customCategories if needed
        if vault.settings.customCategories.isEmpty {
            let kinds = Set(vault.items.map { $0.kind })
            let builtIns = CredentialKind.builtInCases.map { $0.rawValue }
            var merged = builtIns
            for k in kinds where !merged.contains(k) {
                merged.append(k)
            }
            vault.settings.customCategories = merged
        }

        let migration = try migrateSecretsFromKeychain(into: &vault)
        // Normalize legacy API-key records to canonical entries only after
        // Keychain-backed secrets have been restored, so each legacy secret
        // gains one stable key identity. Persist the normalization once.
        let normalized = normalizeAPIKeyEntries(into: &vault)
        if migration.didMutate || normalized {
            payload = vault
            try save()
        } else {
            payload = vault
        }
        self.lastMigrationLossCount = migration.lostCount
        return vault
    }

    public func lock() {
        releaseLock()
        password = nil
        cachedKey = nil
        cachedSalt = nil
        payload = nil
    }

    // MARK: - Backup rotation

    private func rotateBackups() throws {
        let bakURL = vaultURL.appendingPathExtension("bak")
        let bak1URL = vaultURL.appendingPathExtension("bak.1")
        let bak2URL = vaultURL.appendingPathExtension("bak.2")
        if FileManager.default.fileExists(atPath: bak2URL.path) {
            try FileManager.default.removeItem(at: bak2URL)
        }
        if FileManager.default.fileExists(atPath: bak1URL.path) {
            try FileManager.default.moveItem(at: bak1URL, to: bak2URL)
        }
        if FileManager.default.fileExists(atPath: bakURL.path) {
            try FileManager.default.moveItem(at: bakURL, to: bak1URL)
        }
        if FileManager.default.fileExists(atPath: vaultURL.path) {
            try FileManager.default.copyItem(at: vaultURL, to: bakURL)
        }
    }

    public func save() throws {
        guard var payload else { throw VaultStoreError.noActiveVault }
        try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        payload.updatedAt = Date()
        let data = try JSONEncoder.keyMan.encode(payload)

        try rotateBackups()

        let encrypted: Data
        if let cachedKey, let cachedSalt {
            encrypted = try CryptoBox.encrypt(data, using: cachedKey, salt: cachedSalt)
        } else if let password {
            encrypted = try CryptoBox.encrypt(data, password: password)
        } else {
            throw VaultStoreError.noActiveVault
        }
        try encrypted.write(to: vaultURL, options: [.atomic])
        self.payload = payload
    }

    private func commit(_ newPayload: VaultPayload) throws {
        let previous = payload
        do {
            payload = newPayload
            try save()
        } catch {
            payload = previous
            throw error
        }
    }

    private func backupAfterCommit() {
        lastBackupError = nil
        do { try autoBackupIfEnabled() }
        catch { lastBackupError = error }
    }

    public func replacePayload(_ newPayload: VaultPayload) throws {
        try commit(newPayload)
    }

    public func upsert(item: CredentialItem, secret: String, preserveFavorite: Bool = true) throws {
        guard var payload else { throw VaultStoreError.noActiveVault }
        let now = Date()
        if let index = payload.items.firstIndex(where: { $0.id == item.id }) {
            let existing = payload.items[index]
            var updated = item
            updated.createdAt = existing.createdAt
            updated.secretID = existing.secretID

            // Empty values from an editor draft mean “leave unchanged”. Never
            // turn an omitted secret into a blank persisted value.
            let incomingPrimary = item.kind == CredentialKind.apiKey.rawValue
                ? item.apiKeys?.first(where: { !$0.secret.isEmpty })?.secret
                : secret.isEmpty ? nil : secret
            let oldPrimary = existing.primaryAPIKey
            let effectivePrimary = incomingPrimary ?? oldPrimary

            if let oldSecret = oldPrimary, let newSecret = effectivePrimary,
               !oldSecret.isEmpty, oldSecret != newSecret {
                updated.secretHistory = Array(([SecretEntry(secret: oldSecret, changedAt: now)] + existing.secretHistory).prefix(5))
            } else {
                updated.secretHistory = existing.secretHistory
            }

            if item.kind == CredentialKind.apiKey.rawValue {
                let oldKeys = existing.apiKeys ?? existing.normalizedAPIKeys() ?? []
                if let submittedKeys = item.apiKeys {
                    // Existing rows with an empty replacement retain their key;
                    // blank new rows are discarded.
                    let mergedKeys = submittedKeys.compactMap { row -> APIKeyEntry? in
                        guard row.secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
                            guard let stored = oldKeys.first(where: { $0.id == row.id }) else { return nil }
                            return APIKeyEntry(id: stored.id, reference: row.reference, secret: stored.secret)
                        }
                        return row
                    }
                    updated.apiKeys = mergedKeys
                } else {
                    updated.apiKeys = existing.apiKeys
                }
                updated.secret = item.apiKeys != nil
                    ? updated.apiKeys?.first(where: { !$0.secret.isEmpty })?.secret
                    : effectivePrimary
            } else {
                updated.secret = effectivePrimary
            }
            if updated.totpSecret?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
                updated.totpSecret = existing.totpSecret
            }
            if updated.tags.isEmpty { updated.tags = existing.tags }
            updated.isFavorite = preserveFavorite ? (item.isFavorite || existing.isFavorite) : item.isFavorite
            updated.updatedAt = now
            payload.items[index] = updated
        } else {
            var inserted = item
            inserted.updatedAt = now
            if item.kind == CredentialKind.apiKey.rawValue {
                if let submittedKeys = item.apiKeys {
                    inserted.apiKeys = submittedKeys.filter { !$0.secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    inserted.secret = inserted.apiKeys?.first?.secret
                } else {
                    inserted.secret = secret.isEmpty ? nil : secret
                }
            } else {
                inserted.secret = secret.isEmpty ? nil : secret
            }
            inserted.totpSecret = inserted.totpSecret?.trimmingCharacters(in: .whitespacesAndNewlines)
            if inserted.totpSecret?.isEmpty == true { inserted.totpSecret = nil }
            payload.items.insert(inserted, at: 0)
        }
        try commit(payload)
        backupAfterCommit()
    }

    /// Updates only favorite metadata, avoiding any secret-bearing write.
    public func updateFavorite(itemID: UUID, isFavorite: Bool) throws {
        guard var payload, let index = payload.items.firstIndex(where: { $0.id == itemID }) else {
            throw VaultStoreError.secretMissing
        }
        payload.items[index].isFavorite = isFavorite
        payload.items[index].updatedAt = Date()
        try commit(payload)
        backupAfterCommit()
    }

    public func delete(item: CredentialItem) throws {
        guard var payload else { throw VaultStoreError.noActiveVault }
        payload.items.removeAll { $0.id == item.id }
        try commit(payload)
        backupAfterCommit()
    }

    public func updateSettings(_ settings: VaultSettings) throws {
        guard var payload else { throw VaultStoreError.noActiveVault }
        payload.settings = settings
        try commit(payload)
    }

    public func secret(for item: CredentialItem) throws -> String {
        guard let payload else { throw VaultStoreError.noActiveVault }
        // API-key credentials read their first stored key for legacy fallback.
        if item.kind == CredentialKind.apiKey.rawValue, let keys = payload.items.first(where: { $0.id == item.id })?.apiKeys {
            guard let first = keys.first(where: { !$0.secret.isEmpty }), !first.secret.isEmpty else {
                throw VaultStoreError.secretMissing
            }
            return first.secret
        }
        if let secret = payload.items.first(where: { $0.id == item.id })?.secret, !secret.isEmpty {
            return secret
        }
        throw VaultStoreError.secretMissing
    }

    /// Reads one specific stored API key by credential/key identity. This is
    /// the operational boundary: public views pass IDs, never secret text.
    /// Legacy records fall back to secret-only normalization when necessary.
    public func secret(for itemID: UUID, keyID: UUID) throws -> String {
        guard let payload else { throw VaultStoreError.noActiveVault }
        guard let item = payload.items.first(where: { $0.id == itemID }),
              item.kind == CredentialKind.apiKey.rawValue else {
            throw VaultStoreError.secretMissing
        }
        let keys = item.apiKeys ?? item.normalizedAPIKeys() ?? []
        guard let entry = keys.first(where: { $0.id == keyID }), !entry.secret.isEmpty else {
            throw VaultStoreError.secretMissing
        }
        return entry.secret
    }

    /// Compatibility overload for existing single-item callers.
    public func secret(for item: CredentialItem, keyID: UUID) throws -> String {
        try secret(for: item.id, keyID: keyID)
    }

    /// Replaces the canonical API-key entries of an item and mirrors the first
    /// key into the legacy secret field so older builds can still read it.
    public func upsertAPIKeys(item: CredentialItem, keys: [APIKeyEntry]) throws {
        guard var payload else { throw VaultStoreError.noActiveVault }
        guard let index = payload.items.firstIndex(where: { $0.id == item.id }) else {
            throw VaultStoreError.secretMissing
        }
        var updated = payload.items[index]
        let previousPrimary = updated.primaryAPIKey
        updated.apiKeys = keys.filter { !$0.secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        updated.secret = updated.apiKeys?.first?.secret
        updated.updatedAt = Date()
        if let old = previousPrimary, !old.isEmpty, old != updated.secret {
            updated.secretHistory = Array(([SecretEntry(secret: old, changedAt: updated.updatedAt)] + updated.secretHistory).prefix(5))
        }
        payload.items[index] = updated
        try commit(payload)
        backupAfterCommit()
    }

    public func exportBackup(to url: URL) throws {
        guard let payload else { throw VaultStoreError.noActiveVault }
        let backup = try makeBackupPayload(from: payload)
        let data = try JSONEncoder.keyMan.encode(backup)
        let encrypted = try CryptoBox.encrypt(data, password: password ?? "")
        try encrypted.write(to: url, options: [.atomic])
    }

    public func importBackup(from url: URL, masterPassword: String) throws -> VaultPayload {
        let encrypted = try Data(contentsOf: url)
        let decrypted = try CryptoBox.decrypt(encrypted, password: masterPassword)
        let backup = try JSONDecoder.keyMan.decode(BackupPayload.self, from: decrypted)
        let previous = (payload, password, cachedKey, cachedSalt, lastMigrationLossCount)
        var vault = backup.vault
        for item in vault.items.indices {
            let id = vault.items[item].id
            if let secret = backup.secrets.first(where: { $0.itemID == id })?.secret {
                vault.items[item].secret = secret
            }
        }
        password = masterPassword
        for index in vault.items.indices where vault.items[index].kind == CredentialKind.apiKey.rawValue {
            if vault.items[index].apiKeys == nil {
                vault.items[index].apiKeys = vault.items[index].normalizedAPIKeys() ?? []
            }
        }
        let newSalt = CryptoBox.randomSalt()
        cachedSalt = newSalt
        cachedKey = try CryptoBox.deriveKey(password: masterPassword, salt: newSalt, iterations: CryptoBox.iterations)
        do {
            try commit(vault)
            lastMigrationLossCount = 0
            // Delete migration fallbacks only after the encrypted replacement is committed.
            if let current = previous.0 {
                for item in current.items { try? keychain.delete(account: item.secretID) }
            }
            backupAfterCommit()
            return vault
        } catch {
            payload = previous.0
            password = previous.1
            cachedKey = previous.2
            cachedSalt = previous.3
            lastMigrationLossCount = previous.4
            throw error
        }
    }

    public func autoBackupIfEnabled() throws {
        guard let payload, let folderPath = payload.settings.backupFolderPath, !folderPath.isEmpty else {
            return
        }
        let folder = URL(fileURLWithPath: folderPath, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let filename = "keyman-backup-\(formatter.string(from: Date())).keymanbackup"
        try exportBackup(to: folder.appendingPathComponent(filename))
        try pruneBackups(in: folder)
    }

    private func makeBackupPayload(from payload: VaultPayload) throws -> BackupPayload {
        let secrets = payload.items.compactMap { item -> BackupSecret? in
            guard let secret = item.secret else { return nil }
            return BackupSecret(itemID: item.id, secret: secret)
        }
        return BackupPayload(version: 1, exportedAt: Date(), vault: payload, secrets: secrets)
    }

    private func migrateSecretsFromKeychain(into vault: inout VaultPayload) throws -> (didMutate: Bool, lostCount: Int) {
        var didMutate = false
        var lostCount = 0
        for index in vault.items.indices {
            guard vault.items[index].secret == nil else { continue }
            if vault.items[index].kind == CredentialKind.apiKey.rawValue,
               vault.items[index].apiKeys != nil { continue }
            let account = vault.items[index].secretID
            do {
                let value = try keychain.read(account: account)
                vault.items[index].secret = value
                didMutate = true
            } catch KeychainServiceError.missingSecret {
                continue
            } catch {
                lostCount += 1
            }
        }
        return (didMutate, lostCount)
    }

    /// Fills in canonical `apiKeys` for API-key credentials that still rely on
    /// the legacy single-secret field (including values just restored from the
    /// Keychain). Returns true when the payload changed and should be saved.
    @discardableResult
    private func normalizeAPIKeyEntries(into vault: inout VaultPayload) -> Bool {
        var didChange = false
        for index in vault.items.indices where vault.items[index].kind == CredentialKind.apiKey.rawValue {
            guard vault.items[index].apiKeys == nil else { continue }
            let normalized = vault.items[index].normalizedAPIKeys()
            vault.items[index].apiKeys = normalized ?? []
            didChange = true
        }
        return didChange
    }

    private func pruneBackups(in folder: URL) throws {
        let files = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )
        let backups = files
            .filter { $0.pathExtension == "keymanbackup" }
            .sorted { lhs, rhs in
                let lDate = (try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let rDate = (try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return lDate > rDate
            }
        for oldBackup in backups.dropFirst(10) {
            try? FileManager.default.removeItem(at: oldBackup)
        }
    }
}
