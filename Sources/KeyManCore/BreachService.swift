#if canImport(CommonCrypto)
import CommonCrypto
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

public enum BreachStatus: Equatable {
    case safe
    case breached(count: Int)
}

public final class BreachService {
    public init() {}

    private var cache: [String: BreachStatus] = [:]
    private var lastCheck: Date?

    private let session = URLSession.shared
    private let cacheTTL: TimeInterval = 86400 // 24 hours

    /// Check passwords using HIBP k-anonymity. Only the first 5 chars of each
    /// SHA-1 hash leave the device.
    public func check(items: [CredentialItem]) async throws -> [UUID: BreachStatus] {
        if let lastCheck, Date().timeIntervalSince(lastCheck) < cacheTTL, !cache.isEmpty {
            return mapResults(from: cache, items: items)
        }

        var results: [UUID: BreachStatus] = [:]
        var prefixSet: Set<String> = []
        var prefixMap: [String: [(UUID, String)]] = [:] // prefix → [(itemID, suffix)]

        for item in items {
            guard let secret = item.secret, !secret.isEmpty else {
                results[item.id] = .safe
                continue
            }
            let hash = sha1Hex(secret.lowercased())
            let prefix = String(hash.prefix(5))
            let suffix = String(hash.dropFirst(5)).uppercased()
            prefixSet.insert(prefix)
            prefixMap[prefix, default: []].append((item.id, suffix))
        }

        for prefix in prefixSet {
            guard let url = URL(string: "https://api.pwnedpasswords.com/range/\(prefix)") else { continue }
            do {
                let (data, _) = try await session.data(from: url)
                let body = String(data: data, encoding: .utf8) ?? ""
                let breaches = parseHIBPResponse(body)
                if let entries = prefixMap[prefix] {
                    for (itemID, suffix) in entries {
                        let count = breaches[suffix] ?? 0
                        let status: BreachStatus = count > 0 ? .breached(count: count) : .safe
                        results[itemID] = status
                        cache[sha1Hex("\(itemID.uuidString):\(prefix):\(suffix)")] = status
                    }
                }
            } catch {
                // Network error — leave results empty for this prefix
            }
        }

        self.lastCheck = Date()
        return results
    }

    private func mapResults(from cache: [String: BreachStatus], items: [CredentialItem]) -> [UUID: BreachStatus] {
        var results: [UUID: BreachStatus] = [:]
        for item in items {
            guard let secret = item.secret, !secret.isEmpty else {
                results[item.id] = .safe
                continue
            }
            let hash = sha1Hex(secret.lowercased())
            let prefix = String(hash.prefix(5))
            let suffix = String(hash.dropFirst(5)).uppercased()
            let key = sha1Hex("\(item.id.uuidString):\(prefix):\(suffix)")
            results[item.id] = cache[key] ?? .safe
        }
        return results
    }

    private func parseHIBPResponse(_ body: String) -> [String: Int] {
        var result: [String: Int] = [:]
        for line in body.split(separator: "\n") {
            let parts = line.split(separator: ":")
            if parts.count == 2, let count = Int(parts[1]) {
                result[String(parts[0])] = count
            }
        }
        return result
    }

    private func sha1Hex(_ string: String) -> String {
        guard let data = string.data(using: .utf8) else { return "" }
        #if canImport(CommonCrypto)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        data.withUnsafeBytes { ptr in
            _ = CC_SHA1(ptr.bindMemory(to: UInt8.self).baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
        #else
        return Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #endif
    }
}
