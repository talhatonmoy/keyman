#if canImport(AppKit) && canImport(Security)
import Foundation
import Security

public enum KeychainServiceError: LocalizedError {
    case unhandledStatus(OSStatus)
    case missingSecret
    case encodingFailed

    public var errorDescription: String? {
        switch self {
        case .unhandledStatus(let status):
            return "Keychain returned status \(status)."
        case .missingSecret:
            return "The secret was not found in Keychain."
        case .encodingFailed:
            return "Could not encode the secret."
        }
    }
}

/// Wraps the macOS Keychain for the optional master-password auto-unlock
/// account only.
///
/// Note: credential secrets used to be stored here (per-item accounts keyed by
/// `secretID`), but adhoc/linker-signed app rebuilds change the code signature
/// (`cdhash`), and macOS's implicit Keychain ACL binds each item to the creating
/// app's signature — so a rebuilt app could no longer read or update those
/// items (errSecAuthFailed / errSecUserCanceled, -128). Credential secrets now
/// live inline in the encrypted vault; see `VaultStore`. This service is kept
/// solely for the master-password account, which reads fine across rebuilds.
public final class KeychainService {
    public static let shared = KeychainService()
    private let service = "KeyMan"

    public func save(secret: String, account: String) throws {
        guard let data = secret.data(using: .utf8) else {
            throw KeychainServiceError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return }
        if status != errSecItemNotFound {
            throw KeychainServiceError.unhandledStatus(status)
        }

        var addQuery = query
        attributes.forEach { addQuery[$0.key] = $0.value }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainServiceError.unhandledStatus(addStatus)
        }
    }

    public func read(account: String) throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationUI as String: kSecUseAuthenticationUIFail
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else {
            if status == errSecItemNotFound { throw KeychainServiceError.missingSecret }
            throw KeychainServiceError.unhandledStatus(status)
        }
        guard let data = item as? Data, let secret = String(data: data, encoding: .utf8) else {
            throw KeychainServiceError.missingSecret
        }
        return secret
    }

    public func delete(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainServiceError.unhandledStatus(status)
        }
    }
}

#else
// Linux shim: replaces Apple Keychain with a permission-restricted file store.
import Foundation

public enum KeychainServiceError: Error {
    case missingSecret
    case unexpectedStatus(Int32)
}

public final class KeychainService {
    public static let shared = KeychainService()
    private let service: String
    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KeyMan", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("keyman-keychain.json")
    }

    public init(service: String = "KeyMan") { self.service = service }

    private func readAll() -> [String: String] {
        guard let data = try? Data(contentsOf: fileURL),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return dict
    }

    private func writeAll(_ dict: [String: String]) throws {
        let data = try JSONEncoder().encode(dict)
        try data.write(to: fileURL, options: [.atomic])
        // Restrict to owner-only, mirroring keychain sensitivity.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    public func save(secret: String, account: String) throws {
        var all = readAll()
        all[account] = secret
        try writeAll(all)
    }

    public func read(account: String) throws -> String {
        guard let value = readAll()[account] else { throw KeychainServiceError.missingSecret }
        return value
    }

    public func delete(account: String) throws {
        var all = readAll()
        guard all.removeValue(forKey: account) != nil else { return }
        try writeAll(all)
    }
}

#endif
