#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

/// User-presentable model-test failures, including provider-specific structured
/// messages with stored credential values removed before display.
public enum ModelTestError: Error, Equatable, LocalizedError {
    case invalidURL
    case httpStatus(Int)
    case providerMessage(status: Int, message: String)
    case timeout
    case transportFailure
    case invalidResponse
    case cancelled
    case noKey

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Base URL is not a valid HTTP(S) URL."
        case .httpStatus(let code): return "Request failed (HTTP \(code))."
        case .providerMessage(_, let message): return message
        case .timeout: return "Request timed out."
        case .transportFailure: return "Could not reach the provider."
        case .invalidResponse: return "Provider returned an unreadable response."
        case .cancelled: return "Test cancelled."
        case .noKey: return "No API key is available for this credential."
        }
    }
}

/// Minimal success surface: 2xx with at least one choice.
struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {}
    let choices: [Choice]
}

/// Sends one bounded, non-streaming OpenAI-compatible chat completion to
/// verify a model works with a selected stored key.
public final class ModelTestService {
    public static let shared = ModelTestService()
    private let session: URLSession

    static let requestTimeout: TimeInterval = 20
    static let resourceTimeout: TimeInterval = 30
    /// Upper bound for a provider response body, matching the Rust engine.
    /// Larger responses are treated as unreadable instead of being buffered.
    static let maxResponseBytes = 1_048_576

    public init(session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        #if DEBUG
        if ProcessInfo.processInfo.environment["KEYMAN_UI_FIXTURES"] == "1" {
            config.protocolClasses = [KeyManFixtureURLProtocol.self]
        }
        #endif
        return URLSession(configuration: config)
    }()) {
        self.session = session
    }

    /// Base-URL validation without loading credentials or starting a request.
    public static func isValidBaseURL(_ value: String?) -> Bool {
        guard let value,
              let base = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let scheme = base.scheme?.lowercased(), scheme == "http" || scheme == "https",
              base.host != nil else {
            return false
        }
        return true
    }

    /// True when the URL would send the API key over plaintext HTTP to a
    /// non-loopback host. Loopback gateways (localhost / 127.0.0.1 / ::1)
    /// are exempt because nothing leaves the machine.
    public static func isRemotePlaintextHTTP(_ value: String?) -> Bool {
        guard let value else { return false }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("http://"),
              let url = URL(string: trimmed),
              let host = url.host?.lowercased() else { return false }
        let loopback: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]
        return !loopback.contains(host)
    }

    /// Builds the request. Exposed for tests; no network is performed.
    public static func makeRequest(baseURL: String, model: String, keySecret: String) throws -> URLRequest {
        guard isValidBaseURL(baseURL),
              let base = URL(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw ModelTestError.invalidURL
        }
        var trimmed = base.absoluteString
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let endpoint = URL(string: trimmed + "/chat/completions") else {
            throw ModelTestError.invalidURL
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(keySecret)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": "Ping"]],
            "stream": false,
            "max_tokens": 1
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// Extracts only the provider's structured error message, without exposing
    /// response metadata, stack traces, authorization values, or full bodies.
    static func providerErrorMessage(from data: Data, keySecret: String) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var candidate: String?
        if let error = json["error"] as? [String: Any] {
            candidate = error["message"] as? String
        } else if let error = json["error"] as? String {
            candidate = error
        } else {
            candidate = json["message"] as? String ?? json["detail"] as? String
        }
        guard var message = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty else { return nil }
        // If a provider echoes a credential (including excerpts), redact it while
        // preserving the rest of its own diagnostic wording. Never log the body.
        if !keySecret.isEmpty {
            var sensitive = [keySecret, "Bearer \(keySecret)"]
            if keySecret.count >= 8 {
                for length in 8...min(20, keySecret.count) {
                    sensitive.append(String(keySecret.suffix(length)))
                    sensitive.append(String(keySecret.prefix(length)))
                }
            }
            for value in sensitive.sorted(by: { $0.count > $1.count }) {
                message = message.replacingOccurrences(of: value, with: "[redacted]")
            }
        }
        // A Bearer value not identical to the stored key is still not public.
        if let bearerRange = message.range(of: "Bearer +[^\\s,;\"]+", options: .regularExpression) {
            message.replaceSubrange(bearerRange, with: "Bearer [redacted]")
        }
        return String(message.prefix(1200))
    }

    /// Performs the test and maps every failure to a safe, diagnostic error.
    public func testModel(baseURL: String, model: String, keySecret: String) async throws {
        guard !keySecret.isEmpty else { throw ModelTestError.noKey }
        let request = try Self.makeRequest(baseURL: baseURL, model: model, keySecret: keySecret)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw ModelTestError.cancelled
        } catch URLError.timedOut {
            throw ModelTestError.timeout
        } catch {
            throw ModelTestError.transportFailure
        }
        // `session.data(for:)` already buffered the body, so reject an
        // oversized response before any parsing work touches it.
        guard data.count <= Self.maxResponseBytes else {
            throw ModelTestError.invalidResponse
        }
        guard let http = response as? HTTPURLResponse else {
            throw ModelTestError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            if let message = Self.providerErrorMessage(from: data, keySecret: keySecret) {
                throw ModelTestError.providerMessage(status: http.statusCode, message: message)
            }
            throw ModelTestError.httpStatus(http.statusCode)
        }
        guard let decoded = try? JSONDecoder().decode(ChatCompletionResponse.self, from: data),
              !decoded.choices.isEmpty else {
            throw ModelTestError.invalidResponse
        }
    }
}

#if DEBUG
/// Fixture-only transport for live UI verification, ensuring no real provider
/// request can be sent. Never enabled in release application code paths.
public final class KeyManFixtureURLProtocol: URLProtocol {
    override public class func canInit(with request: URLRequest) -> Bool { true }
    override public class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override public func startLoading() {
        let body = request.httpBody ?? request.httpBodyStream.map { stream in
            stream.open()
            defer { stream.close() }
            var data = Data()
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
            defer { buffer.deallocate() }
            while stream.hasBytesAvailable {
                let count = stream.read(buffer, maxLength: 4096)
                guard count > 0 else { break }
                data.append(buffer, count: count)
            }
            return data
        } ?? Data()
        let json = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
        let model = json["model"] as? String ?? ""
        let status = model == "o3" ? 401 : 200
        let responseBody = (model == "o3" ? #"{"error":{"type":"authentication_error","message":"The fixture provider rejects this model because authentication is required."}}"# : #"{"choices":[{"index":0}]}"#)
            .data(using: .utf8)!
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: responseBody)
        client?.urlProtocolDidFinishLoading(self)
    }
    override public func stopLoading() {}
}
#endif

