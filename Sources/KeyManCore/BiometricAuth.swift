#if canImport(AppKit) && canImport(Security)
import Foundation
import LocalAuthentication

public enum BiometricAuth {
    public static func isAvailable() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    @MainActor
    public static func authenticate(reason: String = "Unlock KeyMan vault") async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = "Enter Master Password"
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            )
            return success
        } catch {
            return false
        }
    }

    /// Store the master password in Keychain protected by biometrics.
    public static func storeBiometricSecret(_ secret: String, account: String) throws {
        guard let data = secret.data(using: .utf8) else {
            throw KeychainServiceError.encodingFailed
        }

        // Try to delete existing first
        try? KeychainService.shared.delete(account: account)

        let access = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.biometryCurrentSet, .or, .devicePasscode],
            nil
        )!

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "KeyMan",
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessControl as String: access
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            if status == errSecDuplicateItem { return } // already exists
            throw KeychainServiceError.unhandledStatus(status)
        }
    }

    /// Read the biometric-protected master password from Keychain.
    /// Returns nil if biometric auth fails or entry doesn't exist.
    @MainActor
    public static func readBiometricSecret(account: String) async -> String? {
        let context = LAContext()
        context.localizedFallbackTitle = "Enter Master Password"

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "KeyMan",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let secret = String(data: data, encoding: .utf8) else {
            return nil
        }
        return secret
    }

    /// Delete the biometric Keychain entry.
    public static func deleteBiometricSecret(account: String) throws {
        try KeychainService.shared.delete(account: account)
    }
}

#endif
