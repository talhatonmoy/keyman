import Foundation

public enum SSHAgentError: LocalizedError {
    case agentNotFound
    case sendFailed
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .agentNotFound: return "ssh-agent socket not found (SSH_AUTH_SOCK)."
        case .sendFailed: return "Failed to send request to ssh-agent."
        case .invalidResponse: return "Invalid response from ssh-agent."
        }
    }
}

/// Simple SSH agent protocol client. Supports adding and removing identities
/// via the SSH_AUTH_SOCK Unix domain socket.
public enum SSHAgentService {
    private static let SSH_AGENTC_REQUEST_IDENTITIES: UInt8 = 11
    private static let SSH_AGENTC_ADD_IDENTITY: UInt8 = 17
    private static let SSH_AGENTC_REMOVE_ALL_IDENTITIES: UInt8 = 19
    private static let SSH_AGENT_SUCCESS: UInt8 = 6
    private static let SSH_AGENT_FAILURE: UInt8 = 5

    /// Add an SSH private key to the agent.
    public static func addIdentity(privateKey: String, comment: String = "") throws {
        guard let socketPath = ProcessInfo.processInfo.environment["SSH_AUTH_SOCK"],
              !socketPath.isEmpty else {
            throw SSHAgentError.agentNotFound
        }

        let keyData = privateKey.data(using: .utf8) ?? Data(privateKey.utf8)
        let commentData = comment.data(using: .utf8) ?? Data()

        // Build SSH agent protocol message
        var message = Data()
        message.append(SSH_AGENTC_ADD_IDENTITY)

        // Key type (string)
        let keyType = "ssh-ed25519"
        let keyTypeData = keyType.data(using: .utf8)!
        message.append(writeString(keyTypeData))

        // Public key (dummy — agent derives from private for ed25519)
        message.append(writeString(Data()))

        // Private key with embedded key type
        var privateBlob = Data()
        // Check if the key is in PEM format and extract raw key
        let rawKey: Data
        if privateKey.contains("BEGIN") {
            // PEM format — extract base64 body
            let lines = privateKey.split(separator: "\n")
            let body = lines.filter { !$0.contains("BEGIN") && !$0.contains("END") && !$0.contains("----") }
                .joined()
            rawKey = Data(base64Encoded: body) ?? keyData
        } else {
            rawKey = keyData
        }
        privateBlob.append(writeString(keyTypeData)) // key type
        privateBlob.append(rawKey) // raw key material
        privateBlob.append(writeString(commentData))
        message.append(writeString(privateBlob))

        let response = try sendToAgent(socketPath: socketPath, message: message)
        guard response.first == SSH_AGENT_SUCCESS else {
            throw SSHAgentError.sendFailed
        }
    }

    /// Remove all identities from the agent.
    public static func removeAllIdentities() throws {
        guard let socketPath = ProcessInfo.processInfo.environment["SSH_AUTH_SOCK"],
              !socketPath.isEmpty else {
            throw SSHAgentError.agentNotFound
        }

        var message = Data()
        message.append(SSH_AGENTC_REMOVE_ALL_IDENTITIES)
        let response = try sendToAgent(socketPath: socketPath, message: message)
        guard response.first == SSH_AGENT_SUCCESS else {
            throw SSHAgentError.sendFailed
        }
    }

    // MARK: - Private

    private static func sendToAgent(socketPath: String, message: Data) throws -> Data {
        // Prepend 4-byte length
        var packet = Data()
        var length = UInt32(message.count).bigEndian
        packet.append(Data(bytes: &length, count: 4))
        packet.append(message)

        #if canImport(Darwin)
        let sock = socket(AF_UNIX, SOCK_STREAM, 0)
        #else
        let sock = socket(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        guard sock >= 0 else { throw SSHAgentError.agentNotFound }
        defer { close(sock) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        socketPath.withCString { ptr in
            withUnsafeMutablePointer(to: &addr.sun_path) { dst in
                dst.withMemoryRebound(to: CChar.self, capacity: 104) { dstChars in
                    _ = strcpy(dstChars, ptr)
                }
            }
        }
#if canImport(Darwin)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
#endif

        let addrSize = socklen_t(MemoryLayout<sockaddr_un>.size)
        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                connect(sock, sockaddrPtr, addrSize)
            }
        }
        guard connected == 0 else { throw SSHAgentError.agentNotFound }

        // Send
        var bytesSent = 0
        packet.withUnsafeBytes { ptr in
            bytesSent = send(sock, ptr.baseAddress, packet.count, 0)
        }
        guard bytesSent == packet.count else { throw SSHAgentError.sendFailed }

        // Read response: first 4 bytes = length
        var lengthBuf = [UInt8](repeating: 0, count: 4)
        let lenRead = recv(sock, &lengthBuf, 4, 0)
        guard lenRead == 4 else { throw SSHAgentError.invalidResponse }

        let respLen = Int(UInt32(bigEndian: lengthBuf.withUnsafeBytes { $0.load(as: UInt32.self) }))
        var respBuf = [UInt8](repeating: 0, count: respLen)
        let respRead = recv(sock, &respBuf, respLen, 0)
        guard respRead == respLen else { throw SSHAgentError.invalidResponse }

        return Data(respBuf)
    }

    private static func writeString(_ data: Data) -> Data {
        var result = Data()
        var len = UInt32(data.count).bigEndian
        result.append(Data(bytes: &len, count: 4))
        result.append(data)
        return result
    }
}
