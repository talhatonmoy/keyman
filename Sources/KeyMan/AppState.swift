import AppKit
import CryptoKit
import Foundation
import KeyManCore
import ServiceManagement
import SwiftUI

enum SaveOutcome {
    case success
    case cancelled
    case failure(Error)
}

enum DuplicateResolution {
    case addAnyway
    case merge
    case cancel
}

@MainActor
final class AppState: ObservableObject {
    @Published var isUnlocked = false
    @Published var needsSetup = false
    @Published var vault = VaultPayload.empty()
    @Published var selectedKind: String? = nil
    @Published var searchText = ""
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var isWorking = false
    @Published var workingMessage: String?
    @Published var showingEditor = false
    @Published var editingItem: CredentialItem?
    @Published var editorDraft: CredentialDraft?
    @Published var revealedSecrets: [UUID: String] = [:]
    @Published var showingSettings = false
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled
    @Published var unlockAutomatically = UserDefaults.standard.object(forKey: "unlockAutomatically") as? Bool ?? true
    @Published var toggleShortcut = HotkeyPreference.load()

    // TOTP
    @Published var totpTick = Date()
    private var totpTimer: Timer?

    // Tags
    @Published var activeTagFilter: String?

    // Import
    @Published var showingImportPreview = false
    @Published var importItems: [ImportedItem] = []
    @Published var selectedImportIndices: Set<Int> = []

    // Recovery
    @Published var showingRecoveryPhrase = false
    @Published var recoveryPhrase: [String]?

    // Touch ID
    @Published var touchIDEnabled = false

    // Breach
    @Published var breachResults: [UUID: BreachStatus] = [:]
    @Published var isCheckingBreaches = false
    private let breachService = BreachService()

    // Model testing
    #if DEBUG
    var saveFailureForTesting: Error?
    var duplicateResolutionForTesting: DuplicateResolution?
    #endif
    @Published var modelTestStates: [String: ModelTestState] = [:]
    @Published var selectedTestKeyIDs: [UUID: UUID] = [:]
    private let modelTestService = ModelTestService.shared
    private var modelTestTasks: [String: Task<Void, Never>] = [:]

    public enum ModelTestState: Equatable {
        case idle
        case testing
        case succeeded
        case failed(String)
    }

    /// Stable key for one model test: credential + key + model.
    static func modelTestKey(credentialID: UUID, keyID: UUID, model: String) -> String {
        "\(credentialID.uuidString)|\(keyID.uuidString)|\(model)"
    }

    func modelTestState(credentialID: UUID, keyID: UUID?, model: String) -> ModelTestState {
        guard let keyID else { return .idle }
        return modelTestStates[AppState.modelTestKey(credentialID: credentialID, keyID: keyID, model: model)] ?? .idle
    }

    /// Labels and IDs are read from public metadata; secret values remain in
    /// the vault. Legacy records are normalized at this controller boundary.
    func selectedTestKeyID(for details: CredentialPublicDetails) -> UUID? {
        guard let item = vault.items.first(where: { $0.id == details.id }) else { return nil }
        let keys = (item.apiKeys ?? item.normalizedAPIKeys() ?? []).filter { !$0.secret.isEmpty }
        guard let first = keys.first else { return nil }
        if let chosenID = selectedTestKeyIDs[item.id], keys.contains(where: { $0.id == chosenID }) {
            return chosenID
        }
        return first.id
    }

    func selectTestKey(_ keyID: UUID, for details: CredentialPublicDetails) {
        guard let item = vault.items.first(where: { $0.id == details.id }),
              (item.apiKeys ?? item.normalizedAPIKeys() ?? []).contains(where: { $0.id == keyID }) else {
            return
        }
        selectedTestKeyIDs[details.id] = keyID
    }

    func canTestModel(for details: CredentialPublicDetails) -> Bool {
        guard let item = vault.items.first(where: { $0.id == details.id }) else { return false }
        let keys = item.apiKeys ?? item.normalizedAPIKeys() ?? []
        return ModelTestService.isValidBaseURL(item.baseURL) && keys.contains { !$0.secret.isEmpty }
    }

    func modelTestUnavailableReason(for details: CredentialPublicDetails) -> String {
        guard let item = vault.items.first(where: { $0.id == details.id }) else {
            return "This credential is no longer available."
        }
        let hasURL = ModelTestService.isValidBaseURL(item.baseURL)
        let keys = item.apiKeys ?? item.normalizedAPIKeys() ?? []
        let hasKey = keys.contains { !$0.secret.isEmpty }
        if !hasURL && !hasKey { return "Add a base URL and an API key in Edit before testing." }
        if !hasURL { return "Add a valid HTTP(S) base URL in Edit before testing." }
        if !hasKey { return "Add a usable API key in Edit before testing." }
        return ""
    }

    /// Starts a user-initiated model test using only public credential/key IDs.
    /// Secret lookup occurs synchronously on the unlocked storage boundary.
    func testModel(_ model: String, for details: CredentialPublicDetails) {
        guard let itemID = vault.items.first(where: { $0.id == details.id })?.id,
              let keyID = selectedTestKeyID(for: details), canTestModel(for: details) else { return }
        let testKey = AppState.modelTestKey(credentialID: itemID, keyID: keyID, model: model)
        guard modelTestStates[testKey] != .testing else { return }
        let secret: String
        let baseURL: String
        do {
            secret = try store.secret(for: itemID, keyID: keyID)
            baseURL = vault.items.first(where: { $0.id == itemID })?.baseURL ?? ""
        } catch {
            modelTestStates[testKey] = .failed("The selected API key is unavailable. Choose another or edit the credential.")
            return
        }
        modelTestStates[testKey] = .testing
        let service = modelTestService
        modelTestTasks[testKey] = Task { @MainActor [weak self] in
            defer { self?.modelTestTasks[testKey] = nil }
            do {
                try await service.testModel(baseURL: baseURL, model: model, keySecret: secret)
                guard let self, self.stillExists(credentialID: itemID, keyID: keyID, model: model) else { return }
                self.modelTestStates[testKey] = .succeeded
            } catch is CancellationError {
                // Cancelled on lock/delete: leave no result behind.
            } catch let error as ModelTestError {
                guard let self, self.stillExists(credentialID: itemID, keyID: keyID, model: model) else { return }
                self.modelTestStates[testKey] = .failed(error.errorDescription ?? "Test failed.")
            } catch {
                guard let self, self.stillExists(credentialID: itemID, keyID: keyID, model: model) else { return }
                self.modelTestStates[testKey] = .failed("Test failed.")
            }
        }
    }

    private func stillExists(credentialID: UUID, keyID: UUID, model: String) -> Bool {
        guard let item = vault.items.first(where: { $0.id == credentialID }),
              (item.apiKeys ?? item.normalizedAPIKeys() ?? []).contains(where: { $0.id == keyID }),
              item.displayModels.contains(model) else {
            return false
        }
        return true
    }

    private func cancelModelTests(for credentialID: UUID) {
        for (key, task) in modelTestTasks where key.hasPrefix(credentialID.uuidString + "|") {
            task.cancel()
            modelTestTasks.removeValue(forKey: key)
        }
        for key in modelTestStates.keys where key.hasPrefix(credentialID.uuidString + "|") {
            modelTestStates.removeValue(forKey: key)
        }
        selectedTestKeyIDs.removeValue(forKey: credentialID)
    }

    let store = VaultStore()
    private var lockTimer: Timer?
    private var lockHeartbeatTimer: Timer?
    private let masterPasswordAccount = "vault-master-password"
    private var hasAttemptedAutoUnlock = false

    var displayCategories: [String] {
        let fromSettings = vault.settings.customCategories
        let fromItems = Set(vault.items.map { $0.kind })
        let builtIns = CredentialKind.builtInCases.map(\.rawValue)
        let merged = fromItems.union(fromSettings).union(builtIns)
        var result = builtIns
        for category in fromSettings where !result.contains(category) {
            result.append(category)
        }
        for cat in merged where !result.contains(cat) {
            result.append(cat)
        }
        return result
    }

    func itemCount(for category: String) -> Int {
        vault.items.filter { $0.kind == category }.count
    }

    var allTags: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in vault.items {
            for tag in item.tags where seen.insert(tag).inserted {
                result.append(tag)
            }
        }
        return result.sorted()
    }

    init() {
        needsSetup = !store.hasVault
    }

    // MARK: - Filtered items (with sort, favorites, tag filter)

    var filteredItems: [CredentialItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var items = vault.items
            .filter { selectedKind == nil || $0.kind == selectedKind }
            .filter { query.isEmpty || $0.searchableText.contains(query) }

        if let tag = activeTagFilter {
            items = items.filter { $0.tags.contains(tag) }
        }

        let sorted: [CredentialItem]
        switch vault.settings.sortOrder {
        case .updatedAtDesc:
            sorted = items.sorted { $0.updatedAt > $1.updatedAt }
        case .nameAsc:
            sorted = items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .nameDesc:
            sorted = items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        case .createdAtDesc:
            sorted = items.sorted { $0.createdAt > $1.createdAt }
        case .mostUsed:
            sorted = items.sorted {
                let a = $0.viewCount + $0.copyCount
                let b = $1.viewCount + $1.copyCount
                if a != b { return a > b }
                return $0.updatedAt > $1.updatedAt
            }
        }

        let favs = sorted.filter { $0.isFavorite }
        let rest = sorted.filter { !$0.isFavorite }
        return favs + rest
    }

    // MARK: - Vault lifecycle

    /// Called when the popover first opens. Silently attempts auto-unlock once.
    /// If the Keychain read fails (no entry / permission denied / not found),
    /// the unlock view is already visible and the user can type their password.
    func tryAutoUnlockOnAppear() {
        guard !hasAttemptedAutoUnlock else { return }
        hasAttemptedAutoUnlock = true
        guard !needsSetup, !isUnlocked, unlockAutomatically else { return }
        attemptAutomaticUnlock()
    }

    /// If a stale lock exists, ask the user before breaking it. Returns whether
    /// the operation may continue and whether this call actually broke a lock
    /// (so a failed password attempt can release the lock it just claimed).
    private func breakStaleLockIfNeeded() -> (allowed: Bool, broke: Bool) {
        guard store.hasStaleLock() else { return (true, false) }
        let alert = NSAlert()
        alert.messageText = "A stale KeyMan lock was found."
        alert.informativeText = "The previous KeyMan instance may have crashed. Break the stale lock and continue?"
        alert.addButton(withTitle: "Break Lock")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return (false, false) }
        do {
            try store.breakStaleLock()
            return (true, true)
        } catch {
            self.errorMessage = friendly(error)
            return (false, false)
        }
    }

    func createVault(masterPassword: String) {
        let stale = breakStaleLockIfNeeded()
        guard stale.allowed else { return }
        let store = store
        let shouldRemember = unlockAutomatically
        let passwordAccount = masterPasswordAccount
        runBusy("Creating encrypted vault...") {
            try store.acquireLock()
            do {
                let payload = try store.create(masterPassword: masterPassword)
                if shouldRemember {
                    try? KeychainService.shared.save(secret: masterPassword, account: passwordAccount)
                }
                return payload
            } catch {
                store.releaseLock()
                throw error
            }
        } onSuccess: { payload in
            self.vault = payload
            self.isUnlocked = true
            self.needsSetup = false
            self.selectedKind = self.vault.settings.customCategories.first
            self.resetAutoLock()
            self.startTOTPTimer()
            self.registerSSHKeys()
        }
    }

    func unlock(masterPassword: String) {
        let stale = breakStaleLockIfNeeded()
        guard stale.allowed else { return }
        let store = store
        let shouldRemember = unlockAutomatically
        let passwordAccount = masterPasswordAccount
        runBusy("Unlocking vault...", work: {
            let payload = try store.unlock(masterPassword: masterPassword)
            if shouldRemember {
                try? KeychainService.shared.save(secret: masterPassword, account: passwordAccount)
            }
            return payload
        }, onSuccess: { payload in
            self.vault = payload
            self.isUnlocked = true
            self.needsSetup = false
            self.selectedKind = self.vault.settings.customCategories.first
            self.resetAutoLock()
            self.reportMigrationLoss()
            self.startTOTPTimer()
            self.registerSSHKeys()
        }, onFailure: { _ in
            // We broke a stale lock before validating the password; do not
            // leave our own lock behind if the password was wrong.
            if stale.broke { store.releaseLock() }
        })
    }

    /// Unlock using a BIP39 recovery seed phrase.
    func unlockWithRecoveryPhrase(_ words: [String]) {
        guard let seed = RecoveryPhrase.seed(from: words) else {
            errorMessage = "Invalid recovery phrase."
            return
        }
        let seedHash = Data(SHA256.hash(data: seed))
        let _ = seedHash // used in validation check below
        // We need to read the vault file header to get salt/iterations for key derivation
        // The seed acts as the "password" for PBKDF2
        let stale = breakStaleLockIfNeeded()
        guard stale.allowed else { return }
        let store = store
        runBusy("Recovering vault...", work: {
            // Decrypt the vault using the seed as the master password
            let seedPassword = seed.base64EncodedString()
            let payload = try store.unlock(masterPassword: seedPassword)
            // Re-key the vault: save with a new master password path
            // Actually, just unlock with the seed-derived password — the vault file
            // uses PBKDF2 on whichever password we pass. The seed hash check is
            // for validation that these words are correct.
            if payload.settings.recoverySeedHash != seedHash {
                // Hash mismatch — wrong phrase
                store.lock()
                return Optional<VaultPayload>.none
            }
            return Optional(payload)
        }, onSuccess: { payload in
            guard let payload else {
                self.errorMessage = "Recovery phrase does not match this vault."
                return
            }
            self.vault = payload
            self.isUnlocked = true
            self.needsSetup = false
            self.selectedKind = self.vault.settings.customCategories.first
            self.resetAutoLock()
            self.startTOTPTimer()
            self.statusMessage = "Vault recovered. Set a new master password in Settings."
        }, onFailure: { _ in
            if stale.broke { store.releaseLock() }
        })
    }

    /// Complete recovery phrase setup: generate, store hash, display words.
    func setupRecoveryPhrase() {
        let words = RecoveryPhrase.generate()
        guard let seed = RecoveryPhrase.seed(from: words) else {
            errorMessage = "Failed to generate recovery phrase."
            return
        }
        let hash = Data(SHA256.hash(data: seed))
        var settings = vault.settings
        settings.recoverySeedHash = hash
        updateSettingsRaw(settings)
        recoveryPhrase = words
        showingRecoveryPhrase = true
    }

    func dismissRecoveryPhrase() {
        recoveryPhrase = nil
        showingRecoveryPhrase = false
        statusMessage = "Recovery phrase saved. Keep it safe."
    }

    func lock() {
        stopTOTPTimer()
        removeSSHKeys()
        store.lock()
        isUnlocked = false
        searchText = ""
        activeTagFilter = nil
        editingItem = nil
        editorDraft = nil
        revealedSecrets.removeAll()
        showingEditor = false
        lockTimer?.invalidate()
        modelTestStates.removeAll()
        selectedTestKeyIDs.removeAll()
        for task in modelTestTasks.values { task.cancel() }
        modelTestTasks.removeAll()
    }

    // MARK: - TOTP timer

    private func startTOTPTimer() {
        stopTOTPTimer()
        totpTick = Date()
        // Refresh the single-writer lock timestamp every 5 minutes so a live
        // unlocked session never looks stale to another instance. Started and
        // stopped alongside the TOTP timer (i.e. only while unlocked).
        lockHeartbeatTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.store.refreshLockHeartbeat()
            }
        }
        totpTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.totpTick = Date()
            }
        }
    }

    private func stopTOTPTimer() {
        totpTimer?.invalidate()
        totpTimer = nil
        lockHeartbeatTimer?.invalidate()
        lockHeartbeatTimer = nil
    }

    // MARK: - CRUD with audit + duplicate detection

    /// Persists an editor draft and reports the outcome on the main actor.
    /// The completion is intentionally optional to preserve existing callers.
    func save(item: CredentialItem, secret: String, completion: ((SaveOutcome) -> Void)? = nil) {
        guard !isWorking else {
            let message = "A save is already in progress."
            errorMessage = message
            completion?(.failure(NSError(domain: "AppState.Save", code: 1, userInfo: [NSLocalizedDescriptionKey: message])))
            return
        }
        // Duplicate detection for new items
        if editingItem == nil || item.id != editingItem?.id {
            let normalizedTitle = item.title.lowercased().trimmingCharacters(in: .whitespaces)
            let normalizedAccount = item.account.lowercased().trimmingCharacters(in: .whitespaces)
            if let existing = vault.items.first(where: {
                $0.id != item.id
                && $0.kind == item.kind
                && $0.title.lowercased().trimmingCharacters(in: .whitespaces) == normalizedTitle
                && $0.account.lowercased().trimmingCharacters(in: .whitespaces) == normalizedAccount
            }) {
                var resolution: DuplicateResolution {
                    #if DEBUG
                    if let override = duplicateResolutionForTesting { return override }
                    #endif
                    let alert = NSAlert()
                    alert.messageText = "An item with this name and account already exists."
                    alert.informativeText = "\"\(existing.title)\" / \"\(existing.account)\""
                    alert.addButton(withTitle: "Add Anyway")
                    alert.addButton(withTitle: "Merge")
                    alert.addButton(withTitle: "Cancel")
                    switch alert.runModal() {
                    case .alertFirstButtonReturn: return .addAnyway
                    case .alertSecondButtonReturn: return .merge
                    default: return .cancel
                    }
                }
                if resolution == .cancel {
                    completion?(.cancelled)
                    return
                }
                if resolution == .merge { // Merge
                    let incoming = CredentialSubmission(item: item, secret: secret)
                    let merged = CredentialDraft.merge(target: existing, incoming: incoming)
                    performSave(item: merged.item, secret: merged.secret, completion: completion)
                    return
                }
                // Add Anyway falls through
            }
        }
        performSave(item: item, secret: secret, completion: completion)
    }

    private func performSave(item: CredentialItem, secret: String, completion: ((SaveOutcome) -> Void)? = nil) {
        let store = store
        let warning = { [weak self] in
            guard let self, let error = store.lastBackupError else { return "Saved." }
            return "Saved. Automatic backup failed: \(self.friendly(error))"
        }
        runBusy("Saving item...") {
            #if DEBUG
            if let error = self.saveFailureForTesting { throw error }
            #endif
            try store.upsert(item: item, secret: secret, preserveFavorite: false)
            return store.payload
        } onSuccess: { payload in
            if let payload { self.vault = payload }
            self.editorDraft = nil
            self.statusMessage = warning()
            self.resetAutoLock()
            completion?(.success)
        } onFailure: { message in
            completion?(.failure(NSError(domain: "AppState.Save", code: 1, userInfo: [NSLocalizedDescriptionKey: message])))
        }
    }

    func delete(item: CredentialItem) {
        cancelModelTests(for: item.id)
        let store = store
        let hasBackupFolder = vault.settings.backupFolderPath?.isEmpty == false
        if hasBackupFolder {
            runBusy("Deleting item...") {
                try store.delete(item: item)
                return store.payload
            } onSuccess: { payload in
                if let payload { self.vault = payload }
                self.statusMessage = "Deleted."
                self.resetAutoLock()
            }
        } else {
            run {
                try store.delete(item: item)
                if let payload = store.payload { self.vault = payload }
                self.statusMessage = "Deleted."
                self.resetAutoLock()
            }
        }
    }

    func copySecret(for item: CredentialItem) {
        run {
            let secret = try store.secret(for: item)
            ClipboardManager.shared.copy(secret, clearAfter: vault.settings.clipboardClearSeconds)
            // Audit: update in-memory vault (persisted on next save/auto-lock)
            if let idx = vault.items.firstIndex(where: { $0.id == item.id }) {
                vault.items[idx].copyCount += 1
                vault.items[idx].lastCopiedAt = Date()
            }
            statusMessage = "Copied. Clipboard clears in \(vault.settings.clipboardClearSeconds)s."
            resetAutoLock()
        }
    }

    /// Copies one stored API key by identity, without any public reveal.
    func copyAPIKey(_ keyID: UUID, credentialID: UUID) {
        run {
            let secret = try store.secret(for: credentialID, keyID: keyID)
            ClipboardManager.shared.copy(secret, clearAfter: vault.settings.clipboardClearSeconds)
            if let idx = vault.items.firstIndex(where: { $0.id == credentialID }) {
                vault.items[idx].copyCount += 1
                vault.items[idx].lastCopiedAt = Date()
            }
            statusMessage = "Copied. Clipboard clears in \(vault.settings.clipboardClearSeconds)s."
            resetAutoLock()
        }
    }

    func copyItemContent(for item: CredentialItem) {
        if item.kind == CredentialKind.note.rawValue {
            copyField(item.notes)
        } else {
            copySecret(for: item)
        }
    }

    func revealSecret(for item: CredentialItem) -> String? {
        resetAutoLock()
        if let cached = revealedSecrets[item.id] { return cached }
        do {
            let secret = try store.secret(for: item)
            revealedSecrets[item.id] = secret
            // Audit: update in-memory vault
            if let idx = vault.items.firstIndex(where: { $0.id == item.id }) {
                vault.items[idx].viewCount += 1
                vault.items[idx].lastViewedAt = Date()
            }
            return secret
        } catch {
            errorMessage = friendly(error)
            return nil
        }
    }

    func toggleReveal(for item: CredentialItem) {
        resetAutoLock()
        if revealedSecrets[item.id] != nil {
            revealedSecrets.removeValue(forKey: item.id)
        } else if let secret = revealSecret(for: item) {
            revealedSecrets[item.id] = secret
        }
    }

    func hideSecret(for item: CredentialItem) {
        revealedSecrets.removeValue(forKey: item.id)
        resetAutoLock()
    }

    func toggleFavorite(for item: CredentialItem) {
        guard let current = vault.items.first(where: { $0.id == item.id }) else { return }
        run {
            try store.updateFavorite(itemID: current.id, isFavorite: !current.isFavorite)
            if let payload = store.payload { self.vault = payload }
        }
    }

    func copyField(_ value: String) {
        ClipboardManager.shared.copy(value, clearAfter: 0, isSecret: false)
        statusMessage = "Copied."
        resetAutoLock()
    }

    func beginEditor(for item: CredentialItem?, defaultKind: String?) {
        let kind = defaultKind ?? CredentialKind.apiKey.rawValue
        if let item {
            let rows: [APIKeyEditorRow] = {
                let keys = item.apiKeys ?? item.normalizedAPIKeys() ?? []
                if keys.isEmpty, item.kind == CredentialKind.apiKey.rawValue {
                    return [APIKeyEditorRow()]
                }
                return keys.map { APIKeyEditorRow(existingID: $0.id, reference: $0.reference ?? "") }
            }()
            editorDraft = CredentialDraft(
                kind: item.kind,
                title: item.title,
                account: item.account,
                secret: "",
                notes: item.notes,
                tags: item.tags.joined(separator: ", "),
                baseURL: item.baseURL ?? "",
                model: item.displayModels.first ?? "",
                models: item.displayModels.isEmpty ? [""] : item.displayModels,
                apiKeyRows: rows,
                totpSecret: item.totpSecret ?? "",
                totpAlgorithm: item.totpAlgorithm,
                isFavorite: item.isFavorite,
                editingItemID: item.id
            )
        } else {
            editorDraft = CredentialDraft(
                kind: kind,
                title: "",
                account: "",
                secret: "",
                notes: "",
                tags: "",
                baseURL: "",
                model: "",
                models: [""],
                apiKeyRows: [APIKeyEditorRow()],
                totpSecret: "",
                totpAlgorithm: .sha1,
                isFavorite: false,
                editingItemID: nil
            )
        }
        editingItem = item
        showingEditor = true
    }


    // MARK: - Category management

    func selectCategory(_ category: String?) {
        selectedKind = category
    }

    func addCategory(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !vault.settings.customCategories.contains(trimmed) else { return }
        var settings = vault.settings
        settings.customCategories.append(trimmed)
        updateSettingsRaw(settings)
        statusMessage = "Category \"\(trimmed)\" added."
    }

    func deleteCategory(_ name: String) {
        let itemsInCategory = vault.items.filter { $0.kind == name }
        if !itemsInCategory.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Delete category \"\(name)\"?"
            alert.informativeText = "\(itemsInCategory.count) item(s) are in this category. Choose a new category for them."
            alert.addButton(withTitle: "Delete and Reassign")
            alert.addButton(withTitle: "Cancel")
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
            let otherCategories = vault.settings.customCategories.filter { $0 != name }
            picker.addItems(withTitles: otherCategories.isEmpty ? [CredentialKind.apiKey.rawValue] : otherCategories)
            alert.accessoryView = picker
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            let target = picker.titleOfSelectedItem ?? otherCategories.first ?? CredentialKind.apiKey.rawValue
            runBusy("Reassigning items...") {
                var payload = self.store.payload ?? self.vault
                for i in payload.items.indices where payload.items[i].kind == name {
                    payload.items[i].kind = target
                }
                var settings = payload.settings
                settings.customCategories.removeAll { $0 == name }
                payload.settings = settings
                try self.store.replacePayload(payload)
                return self.store.payload
            } onSuccess: { payload in
                if let payload { self.vault = payload }
                if self.selectedKind == name { self.selectedKind = target }
                self.statusMessage = "Category \"\(name)\" deleted."
            }
        } else {
            var settings = vault.settings
            settings.customCategories.removeAll { $0 == name }
            updateSettingsRaw(settings)
            if selectedKind == name { selectedKind = vault.settings.customCategories.first }
            statusMessage = "Category \"\(name)\" deleted."
        }
    }

    // MARK: - Sort

    func setKeyManSortOrder(_ order: KeyManSortOrder) {
        var settings = vault.settings
        settings.sortOrder = order
        updateSettingsRaw(settings)
    }

    // MARK: - Import

    func beginImport() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .json,
            .commaSeparatedText,
            .init(filenameExtension: "1pux")!
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        runBusy("Parsing import file...") {
            let data = try Data(contentsOf: url)
            let items: [ImportedItem]
            switch url.pathExtension.lowercased() {
            case "json":
                items = try ImportParser.parseBitwarden(data)
            case "csv":
                // Try Chrome format first, fall back to generic
                let chrome = ImportParser.parseChromeCSV(data)
                if !chrome.isEmpty {
                    items = chrome
                } else {
                    items = ImportParser.parseGenericCSV(data)
                }
            case "1pux":
                items = [] // 1PUX requires zip parsing; stub for now
            default:
                items = ImportParser.parseGenericCSV(data)
            }
            return items
        } onSuccess: { items in
            self.importItems = items
            self.selectedImportIndices = Set(0..<items.count)
            self.showingImportPreview = true
        }
    }

    func confirmImport() {
        let selected = selectedImportIndices.sorted().compactMap { idx in
            idx < importItems.count ? importItems[idx] : nil
        }
        guard !selected.isEmpty else { return }
        let now = Date()
        runBusy("Importing \(selected.count) items...") {
            var payload = self.store.payload ?? self.vault
            var addedCount = 0
            for item in selected {
                // Skip duplicates
                let normTitle = item.title.lowercased().trimmingCharacters(in: .whitespaces)
                let normAccount = item.account.lowercased().trimmingCharacters(in: .whitespaces)
                if payload.items.contains(where: {
                    $0.title.lowercased().trimmingCharacters(in: .whitespaces) == normTitle
                    && $0.account.lowercased().trimmingCharacters(in: .whitespaces) == normAccount
                }) { continue }

                let newItem = CredentialItem(
                    id: UUID(),
                    kind: item.kind,
                    title: item.title,
                    account: item.account,
                    notes: item.notes,
                    tags: item.tags,
                    baseURL: item.baseURL.isEmpty ? nil : item.baseURL,
                    model: item.model.isEmpty ? nil : item.model,
                    models: item.model.isEmpty ? [] : [item.model],
                    secret: item.secret,
                    secretID: UUID().uuidString,
                    createdAt: now,
                    updatedAt: now
                )
                payload.items.insert(newItem, at: 0)
                addedCount += 1
            }
            try self.store.replacePayload(payload)
            return (addedCount, selected.count - addedCount)
        } onSuccess: { counts in
            if let payload = self.store.payload { self.vault = payload }
            self.showingImportPreview = false
            let (added, skipped) = counts
            self.statusMessage = "Imported \(added) item(s) (\(skipped) skipped)."
        }
    }

    // MARK: - Backup / settings

    // MARK: - Touch ID

    func attemptBiometricUnlock(account: String) async {
        // The vault is still locked here, so `vault.settings.touchIDEnabled`
        // is the empty default (false). The durable opt-in is the presence of
        // the biometric-protected keychain entry itself: if Touch ID was
        // enabled, `readBiometricSecret` prompts; if it was disabled, the
        // entry was deleted and this returns nil without prompting.
        guard BiometricAuth.isAvailable() else { return }
        guard let password = await BiometricAuth.readBiometricSecret(account: account) else { return }
        await MainActor.run {
            self.unlock(masterPassword: password)
        }
    }

    func setTouchIDEnabled(_ enabled: Bool) {
        let account = "vault-biometric"
        if enabled {
            guard let password = store.password else {
                errorMessage = "Unlock the vault first to enable Touch ID."
                return
            }
            do {
                try BiometricAuth.storeBiometricSecret(password, account: account)
                var settings = vault.settings
                settings.touchIDEnabled = true
                updateSettingsRaw(settings)
                statusMessage = "Touch ID enabled."
            } catch {
                errorMessage = "Failed to enable Touch ID: \(friendly(error))"
            }
        } else {
            do {
                try BiometricAuth.deleteBiometricSecret(account: account)
                var settings = vault.settings
                settings.touchIDEnabled = false
                updateSettingsRaw(settings)
                statusMessage = "Touch ID disabled."
            } catch {
                errorMessage = "Failed to disable Touch ID: \(friendly(error))"
            }
        }
    }

    // MARK: - Breach

    func checkForBreaches() {
        guard !isCheckingBreaches else { return }
        isCheckingBreaches = true
        let items = vault.items
        Task { @MainActor in
            do {
                let results = try await breachService.check(items: items)
                self.breachResults = results
                let breached = results.values.filter { if case .breached = $0 { return true }; return false }.count
                let unknown = results.values.filter { if case .unknown = $0 { return true }; return false }.count
                // Only record a completed check when nothing was left unknown.
                if unknown == 0 {
                    var settings = self.vault.settings
                    settings.lastBreachCheck = Date()
                    self.updateSettingsRaw(settings)
                }
                if breached > 0 {
                    self.statusMessage = "\(breached) password(s) found in breaches."
                        + (unknown > 0 ? " \(unknown) could not be checked." : "")
                } else if unknown > 0 {
                    self.statusMessage = "No breaches found for checked passwords. \(unknown) could not be checked."
                } else {
                    self.statusMessage = "No passwords found in known breaches."
                }
            } catch {
                self.errorMessage = "Breach check failed: \(friendly(error))"
            }
            self.isCheckingBreaches = false
        }
    }

    func setBreachCheckEnabled(_ enabled: Bool) {
        var settings = vault.settings
        settings.breachCheckEnabled = enabled
        updateSettingsRaw(settings)
    }

    // MARK: - SSH Agent

    func registerSSHKeys() {
        let sshItems = vault.items.filter { $0.kind.lowercased().contains("ssh") }
        guard !sshItems.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async {
            for item in sshItems {
                guard let key = item.secret, !key.isEmpty else { continue }
                do {
                    try SSHAgentService.addIdentity(privateKey: key, comment: item.title)
                } catch {
                    // Silently skip — agent might not be running
                }
            }
        }
    }

    func removeSSHKeys() {
        DispatchQueue.global(qos: .utility).async {
            try? SSHAgentService.removeAllIdentities()
        }
    }

    // MARK: - Backup / settings (continued)

    func exportBackup() {
        resetAutoLock()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.init(filenameExtension: "keymanbackup")!]
        panel.nameFieldStringValue = defaultBackupName()
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            let store = store
            runBusy("Exporting encrypted backup...") {
                try store.exportBackup(to: url)
            } onSuccess: {
                self.statusMessage = "Backup exported."
            }
        }
    }

    func importBackup() {
        resetAutoLock()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "keymanbackup")!]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            let alert = NSAlert()
            alert.messageText = "Import backup?"
            alert.informativeText = "This replaces the current KeyMan vault on this Mac."
            alert.addButton(withTitle: "Import")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }

            let password = PasswordPrompt.ask(title: "Master Password", message: "Enter the backup master password.")
            guard let password, !password.isEmpty else { return }

            let store = store
            runBusy("Importing encrypted backup...") {
                try store.importBackup(from: url, masterPassword: password)
            } onSuccess: { payload in
                self.vault = payload
                self.isUnlocked = true
                self.needsSetup = false
                self.selectedKind = self.vault.settings.customCategories.first
                self.statusMessage = "Backup imported."
                self.resetAutoLock()
            }
        }
    }

    func chooseBackupFolder() {
        resetAutoLock()
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            let store = store
            let currentSettings = vault.settings
            runBusy("Setting up auto-backup...") {
                var settings = currentSettings
                settings.backupFolderPath = url.path
                try store.updateSettings(settings)
                return store.payload
            } onSuccess: { payload in
                if let payload { self.vault = payload }
                self.statusMessage = "Auto-backup folder saved. Next changes will back up."
            }
        }
    }

    func clearBackupFolder() {
        updateSettings(message: "Clearing backup folder...") { $0.backupFolderPath = nil }
    }

    func updateAutoLock(seconds: Int) {
        updateSettings(message: "Saving auto-lock setting...") { $0.autoLockSeconds = seconds }
        resetAutoLock()
    }

    func updateClipboardClear(seconds: Int) {
        updateSettings(message: "Saving clipboard setting...") { $0.clipboardClearSeconds = seconds }
    }

    func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            openAtLogin = SMAppService.mainApp.status == .enabled
            statusMessage = openAtLogin ? "KeyMan will open at login." : "Open at login disabled."
            errorMessage = nil
        } catch {
            openAtLogin = SMAppService.mainApp.status == .enabled
            errorMessage = friendly(error)
        }
    }

    func setUnlockAutomatically(_ enabled: Bool) {
        unlockAutomatically = enabled
        UserDefaults.standard.set(enabled, forKey: "unlockAutomatically")
        let password = store.password
        let passwordAccount = masterPasswordAccount
        run {
            if enabled, let password {
                try KeychainService.shared.save(secret: password, account: passwordAccount)
            } else if !enabled {
                try KeychainService.shared.delete(account: passwordAccount)
            }
            self.statusMessage = enabled ? "Automatic unlock enabled." : "Automatic unlock disabled."
        }
    }

    /// Registration error surfaced in Settings; set by the delegate when the
    /// global hotkey cannot be registered, cleared on success.
    @Published var shortcutRegistrationError: String?

    /// Applies a recorded shortcut only after successful registration;
    /// the delegate calls back via `finishShortcutRegistration`.
    func requestToggleShortcut(_ shortcut: HotkeyPreference, register: (HotkeyPreference) -> Bool) {
        if register(shortcut) {
            toggleShortcut = shortcut
            shortcut.save()
            statusMessage = "Shortcut saved."
        }
        // On failure the delegate keeps the previous registration and has
        // already set `shortcutRegistrationError`; preference stays unchanged.
    }

    func openAppSupportFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.vaultURL])
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }

    func resetAutoLock() {
        lockTimer?.invalidate()
        guard isUnlocked, vault.settings.autoLockSeconds > 0 else { return }
        lockTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(vault.settings.autoLockSeconds), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.lock() }
        }
    }

    func updateSettingsRaw(_ settings: VaultSettings) {
        run {
            try store.updateSettings(settings)
            if let payload = store.payload { self.vault = payload }
        }
    }

    private func updateSettings(message: String, _ mutate: @escaping (inout VaultSettings) -> Void) {
        let store = store
        var settings = vault.settings
        mutate(&settings)
        run {
            try store.updateSettings(settings)
            if let payload = store.payload { self.vault = payload }
            self.statusMessage = "Settings saved."
        }
    }

    /// Silent auto-unlock — no overlay, no BusyOverlay, no isWorking blocking.
    /// Called on first popover open. Fails fast if Keychain is unavailable.
    private func attemptAutomaticUnlock() {
        guard !needsSetup, !isUnlocked, unlockAutomatically else { return }
        let passwordAccount = masterPasswordAccount
        let store = store
        DispatchQueue.global(qos: .default).async {
            let password: String
            do {
                password = try KeychainService.shared.read(account: passwordAccount)
            } catch {
                return  // Keychain read failed → no auto-unlock; user sees UnlockView
            }
            do {
                let payload = try store.unlock(masterPassword: password)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.vault = payload
                    self.isUnlocked = true
                    self.needsSetup = false
                    self.selectedKind = self.vault.settings.customCategories.first
                    self.resetAutoLock()
                    self.reportMigrationLoss()
                    self.startTOTPTimer()
                    self.registerSSHKeys()
                }
            } catch {
                // Password wrong or vault corrupted → stay on UnlockView
            }
        }
    }

    private func reportMigrationLoss() {
        let lost = store.lastMigrationLossCount
        guard lost > 0 else { return }
        statusMessage = "\(lost) secret\(lost == 1 ? "" : "s") could not be recovered. Re-enter or import a backup."
    }

    private func run(_ work: () throws -> Void) {
        do {
            errorMessage = nil
            try work()
        } catch {
            errorMessage = friendly(error)
        }
    }

    private func runBusy<T>(
        _ message: String,
        work: @escaping () throws -> T,
        onSuccess: @escaping (T) -> Void,
        onFailure: ((String) -> Void)? = nil
    ) {
        guard !isWorking else { return }
        isWorking = true
        workingMessage = message
        errorMessage = nil
        statusMessage = nil

        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try work() }
            DispatchQueue.main.async {
                Task { @MainActor in
                    self.isWorking = false
                    self.workingMessage = nil

                    switch result {
                    case .success(let value):
                        onSuccess(value)
                    case .failure(let error):
                        let message = self.friendly(error)
                        self.errorMessage = message
                        onFailure?(message)
                    }
                }
            }
        }
    }

    private func runBusy(
        _ message: String,
        work: @escaping () throws -> Void,
        onSuccess: @escaping () -> Void
    ) {
        runBusy(message, work: {
            try work()
            return ()
        }, onSuccess: { _ in
            onSuccess()
        })
    }

    private func friendly(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }

    private func defaultBackupName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        return "keyman-backup-\(formatter.string(from: Date())).keymanbackup"
    }
}

enum PasswordPrompt {
    static func ask(title: String, message: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")

        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        alert.accessoryView = field
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return nil }
        return field.stringValue
    }
}
