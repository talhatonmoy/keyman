#if canImport(CommonCrypto)
import CommonCrypto
#endif
#if canImport(Security)
import Security
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

public enum CryptoBoxError: LocalizedError {
    case keyDerivationFailed
    case invalidBlob

    public var errorDescription: String? {
        switch self {
        case .keyDerivationFailed:
            return "Could not derive an encryption key."
        case .invalidBlob:
            return "The encrypted file is invalid or corrupted."
        }
    }
}

public struct EncryptedBlob: Codable {
    public var version: Int
    public var kdf: String
    public var iterations: Int
    public var salt: Data
    public var sealedData: Data
}

public enum CryptoBox {
    public static let iterations = 210_000

    public static func encrypt(_ data: Data, password: String) throws -> Data {
        let salt = randomData(count: 16)
        let key = try deriveKey(password: password, salt: salt, iterations: iterations)
        return try seal(data, using: key, salt: salt)
    }

    /// Encrypt using a pre-derived key and a fixed salt. The salt MUST be the same
    /// salt used to derive `key` (and the same across every save for one unlocked
    /// vault), so the next unlock re-derives an identical key.
    public static func encrypt(_ data: Data, using key: SymmetricKey, salt: Data) throws -> Data {
        try seal(data, using: key, salt: salt)
    }

    /// Derive a key from a password and a chosen salt. Used at vault creation to
    /// pin the vault's salt for its lifetime.
    public static func deriveKey(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        try keyDerivation(password: password, salt: salt, iterations: iterations)
    }

    /// Derive the key an existing encrypted blob was sealed with, given the password.
    public static func deriveKey(from encryptedData: Data, password: String) throws -> SymmetricKey {
        let blob = try JSONDecoder.keyMan.decode(EncryptedBlob.self, from: encryptedData)
        guard blob.version == 1 else { throw CryptoBoxError.invalidBlob }
        return try keyDerivation(password: password, salt: blob.salt, iterations: blob.iterations)
    }

    public static func salt(of encryptedData: Data) throws -> Data {
        let blob = try JSONDecoder.keyMan.decode(EncryptedBlob.self, from: encryptedData)
        return blob.salt
    }

    public static func randomSalt() -> Data {
        randomData(count: 16)
    }

    private static func seal(_ data: Data, using key: SymmetricKey, salt: Data) throws -> Data {
        let sealedBox = try AES.GCM.seal(data, using: key)
        guard let combined = sealedBox.combined else {
            throw CryptoBoxError.invalidBlob
        }
        let blob = EncryptedBlob(
            version: 1,
            kdf: "PBKDF2-HMAC-SHA256",
            iterations: iterations,
            salt: salt,
            sealedData: combined
        )
        return try JSONEncoder.keyMan.encode(blob)
    }

    public static func decrypt(_ encryptedData: Data, password: String) throws -> Data {
        let blob = try JSONDecoder.keyMan.decode(EncryptedBlob.self, from: encryptedData)
        guard blob.version == 1 else { throw CryptoBoxError.invalidBlob }
        let key = try deriveKey(password: password, salt: blob.salt, iterations: blob.iterations)
        let sealedBox = try AES.GCM.SealedBox(combined: blob.sealedData)
        return try AES.GCM.open(sealedBox, using: key)
    }

    private static func keyDerivation(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        guard let passwordData = password.data(using: .utf8) else {
            throw CryptoBoxError.keyDerivationFailed
        }

        let keyLength = 32
        #if canImport(CommonCrypto)
        var derived = Data(repeating: 0, count: keyLength)
        let result = derived.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                passwordData.withUnsafeBytes { passwordBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress,
                        passwordData.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        keyLength
                    )
                }
            }
        }

        guard result == kCCSuccess else {
            throw CryptoBoxError.keyDerivationFailed
        }
        return SymmetricKey(data: derived)
        #else
        // Linux: PBKDF2-HMAC-SHA256 implemented with CryptoKit HMAC so vault
        // derivation stays byte-identical to the Apple CommonCrypto path.
        return pbkdf2SHA256(password: passwordData, salt: salt, iterations: iterations, keyLength: keyLength)
        #endif
    }

    #if !canImport(CommonCrypto)
    /// PBKDF2-HMAC-SHA256 per RFC 2898, matching CommonCrypto's output.
    private static func pbkdf2SHA256(password: Data, salt: Data, iterations: Int, keyLength: Int) -> SymmetricKey {
        func hmacSHA256(key: Data, message: Data) -> Data {
            Data(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        }
        let blockCount = Int(ceil(Double(keyLength) / 32.0))
        var derived = Data()
        var saltBlock = salt
        for block in 1...max(blockCount, 1) {
            saltBlock.append(withUnsafeBytes(of: UInt32(block).bigEndian) { Data($0) })
            var u = hmacSHA256(key: password, message: saltBlock)
            var accumulator = u
            for _ in 1..<max(iterations, 1) {
                u = hmacSHA256(key: password, message: u)
                for byteIndex in 0..<u.count {
                    accumulator[byteIndex] ^= u[byteIndex]
                }
            }
            derived.append(accumulator)
        }
        return SymmetricKey(data: Data(derived.prefix(keyLength)))
    }
    #endif

    private static func randomData(count: Int) -> Data {
        portableRandomBytes(count: count)
    }

    /// Cryptographically secure random bytes on every supported platform.
    static func portableRandomBytes(count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        #if canImport(Security)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        #else
        var generator = SystemRandomNumberGenerator()
        for index in bytes.indices {
            bytes[index] = UInt8.random(in: .min ... .max, using: &generator)
        }
        #endif
        return Data(bytes)
    }
}

extension JSONEncoder {
    public static var keyMan: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    public static var keyMan: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
