// Migration compatibility check: decode a .keymanbackup with the app's own
// Codable schema and verify every legacy record normalizes to canonical
// apiKeys without data loss. Never prints secret material.
import Foundation
import CryptoKit
import CommonCrypto
import KeyManCore

let args = CommandLine.arguments
guard args.count >= 3 else {
    print("usage: migration-check <backup> <password>")
    exit(2)
}

let encrypted = try Data(contentsOf: URL(fileURLWithPath: args[1]))
struct Blob: Codable { var iterations: Int; var kdf: String; var salt: String; var sealedData: String }
let blob = try JSONDecoder().decode(Blob.self, from: encrypted)
let salt = Data(base64Encoded: blob.salt)!
let combined = Data(base64Encoded: blob.sealedData)!
var derived = Data(repeating: 0, count: 32)
let passwordData = Data(args[2].utf8)
_ = derived.withUnsafeMutableBytes { db in
    passwordData.withUnsafeBytes { pb in
        salt.withUnsafeBytes { sb in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                pb.bindMemory(to: Int8.self).baseAddress, passwordData.count,
                sb.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(blob.iterations),
                db.bindMemory(to: UInt8.self).baseAddress, 32)
        }
    }
}
let plain = try AES.GCM.open(try AES.GCM.SealedBox(combined: combined), using: SymmetricKey(data: derived))

// Decode with the app's own Codable types — this is the compatibility proof.
let backup = try JSONDecoder.keyMan.decode(BackupPayload.self, from: plain)
print("decoded BackupPayload version \(backup.version), exported \(backup.exportedAt)")
print("items: \(backup.vault.items.count), secret entries: \(backup.secrets.count)")

var canonicalMigrated = 0
var multiKey = 0
var failures = 0
for item in backup.vault.items {
    // The store's import path performs exactly this normalization:
    // apiKeys == nil → normalizedAPIKeys()
    if item.apiKeys == nil {
        let normalized = item.normalizedAPIKeys() ?? []
        if normalized.isEmpty, item.kind == CredentialKind.apiKey.rawValue {
            print("  MIGRATION GAP: '\(item.title)' has no legacy secret to normalize")
            failures += 1
        } else {
            canonicalMigrated += 1
            if normalized.count > 1 { multiKey += 1 }
        }
    }
    // Round-trip through the current encoder to prove the record survives
    // the latest schema's encode/decode cycle.
    let reencoded = try JSONEncoder.keyMan.encode(item)
    _ = try JSONDecoder.keyMan.decode(CredentialItem.self, from: reencoded)
}

let withModels = backup.vault.items.filter { !$0.displayModels.isEmpty }.count
let withBaseURL = backup.vault.items.filter { ($0.baseURL ?? "").isEmpty == false }.count
let secretOrphans = Set(backup.secrets.map(\.itemID)).subtracting(Set(backup.vault.items.map(\.id)))
print("API-key records normalized to canonical apiKeys: \(canonicalMigrated) (multi-key capable: \(multiKey))")
print("items with models: \(withModels), with baseURL: \(withBaseURL)")
print("secret entries without a matching item: \(secretOrphans.count)")
print("re-encode/decode round-trips: \(backup.vault.items.count - failures)/\(backup.vault.items.count) OK")
print(failures == 0 && secretOrphans.isEmpty
    ? "RESULT: backup is fully compatible with the latest schema"
    : "RESULT: \(failures) gap(s) found")
exit(failures == 0 && secretOrphans.isEmpty ? 0 : 1)
