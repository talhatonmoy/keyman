#if canImport(AppKit)
import AppKit
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
import KeyManCore

// MARK: - CLI Companion

let store = VaultStore()

func printUsage() {
    print("""
    keyman — KeyMan CLI

    Commands:
      keyman list [--kind <kind>] [--search <query>]
      keyman get <name>
      keyman copy <name> [--field secret|baseURL|model|totp]
      keyman totp <name>
      keyman lock

    """)
}

func promptPassword() -> String? {
    print("Master password: ", terminator: "")
    fflush(stdout)
    var buf = [CChar](repeating: 0, count: 1024)
    guard let ptr = fgets(&buf, Int32(buf.count), stdin) else { return nil }
    let str = String(cString: ptr).trimmingCharacters(in: .whitespacesAndNewlines)
    return str.isEmpty ? nil : str
}

func unlock() -> VaultPayload? {
    guard store.hasVault else {
        print("No vault found. Create one in the KeyMan app first.")
        return nil
    }
    guard let password = promptPassword() else { return nil }
    do {
        let payload = try store.unlock(masterPassword: password)
        return payload
    } catch {
        print("Error: \(error.localizedDescription)")
        return nil
    }
}

func findItem(named query: String, in vault: VaultPayload) -> CredentialItem? {
    let q = query.lowercased()
    return vault.items.first { $0.title.lowercased().contains(q) }
        ?? vault.items.first { $0.searchableText.contains(q) }
}

func copyToClipboard(_ value: String) {
    #if canImport(AppKit)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
    #else
    // Linux: try clipboard utilities; fall back to stdout so the value is never lost.
    for tool in [["wl-copy"], ["xclip", "-selection", "clipboard"], ["xsel", "--clipboard", "--input"]] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/\(tool[0])")
        if tool.count > 1 { process.arguments = Array(tool.dropFirst()) }
        let input = Pipe()
        process.standardInput = input
        do {
            try process.run()
            input.fileHandleForWriting.write(Data(value.utf8))
            input.fileHandleForWriting.closeFile()
            process.waitUntilExit()
            if process.terminationStatus == 0 { return }
        } catch { continue }
    }
    print(value)
    #endif
}

// MARK: - Main

guard CommandLine.arguments.count > 1 else {
    printUsage()
    exit(1)
}

let command = CommandLine.arguments[1]

switch command {
case "list":
    guard let vault = unlock() else { exit(1) }
    let kindFilter = CommandLine.arguments.dropFirst(2).first { $0 == "--kind" }
        .flatMap { _ in CommandLine.arguments.dropFirst(3).first }
    let searchFilter = CommandLine.arguments.dropFirst(2).first { $0 == "--search" }
        .flatMap { _ in CommandLine.arguments.dropFirst(3).first }

    var items = vault.items
    if let k = kindFilter { items = items.filter { $0.kind == k } }
    if let q = searchFilter { let ql = q.lowercased(); items = items.filter { $0.searchableText.contains(ql) } }

    for item in items.sorted(by: { $0.title < $1.title }) {
        print("\(item.title) | \(item.kind) | \(item.account)")
    }

case "get":
    guard CommandLine.arguments.count > 2 else { print("Usage: keyman get <name>"); exit(1) }
    let name = CommandLine.arguments[2]
    guard let vault = unlock(), let item = findItem(named: name, in: vault) else {
        print("Item not found: \(name)")
        exit(1)
    }
    print("Title:  \(item.title)")
    print("Kind:   \(item.kind)")
    print("Account: \(item.account)")
    if let url = item.baseURL { print("URL:    \(url)") }
    if let model = item.model { print("Model:  \(model)") }
    if !item.notes.isEmpty { print("Notes:  \(item.notes)") }
    if !item.tags.isEmpty { print("Tags:   \(item.tags.joined(separator: ", "))") }

case "copy":
    guard CommandLine.arguments.count > 2 else { print("Usage: keyman copy <name> [--field secret|baseURL|model|totp]"); exit(1) }
    let name = CommandLine.arguments[2]
    let field = CommandLine.arguments.dropFirst(3).first { $0 == "--field" }
        .flatMap { _ in CommandLine.arguments.dropFirst(4).first } ?? "secret"

    guard let vault = unlock(), let item = findItem(named: name, in: vault) else {
        print("Item not found: \(name)")
        exit(1)
    }

    switch field {
    case "secret":
        guard let secret = item.secret, !secret.isEmpty else { print("No secret stored."); exit(1) }
        copyToClipboard(secret)
        print("Secret copied to clipboard.")
    case "baseURL":
        guard let url = item.baseURL else { print("No base URL stored."); exit(1) }
        copyToClipboard(url)
        print("Base URL copied.")
    case "model":
        guard let model = item.model else { print("No model stored."); exit(1) }
        copyToClipboard(model)
        print("Model copied.")
    case "totp":
        guard let totpSecret = item.totpSecret else { print("No TOTP secret stored."); exit(1) }
        guard let code = TOTPGenerator.generate(secret: totpSecret, algorithm: item.totpAlgorithm) else {
            print("Invalid TOTP secret.")
            exit(1)
        }
        copyToClipboard(code)
        print("TOTP code copied: \(code)")
    default:
        print("Unknown field: \(field)")
        exit(1)
    }

case "totp":
    guard CommandLine.arguments.count > 2 else { print("Usage: keyman totp <name>"); exit(1) }
    let name = CommandLine.arguments[2]
    guard let vault = unlock(), let item = findItem(named: name, in: vault) else {
        print("Item not found: \(name)")
        exit(1)
    }
    guard let totpSecret = item.totpSecret else { print("No TOTP secret stored."); exit(1) }
    guard let code = TOTPGenerator.generate(secret: totpSecret, algorithm: item.totpAlgorithm) else {
        print("Invalid TOTP secret.")
        exit(1)
    }
    let remaining = TOTPGenerator.remainingSeconds()
    print("\(code) (expires in \(remaining)s)")

case "lock":
    store.lock()
    print("Vault locked.")

default:
    print("Unknown command: \(command)")
    printUsage()
    exit(1)
}
