// External privacy probe for the delivered KeyMan release bundle.
// Walks the app's accessibility tree and reports any occurrence of the
// synthetic fixture tokens. Run: swift Tools/release-privacy-probe.swift <pid>
import AppKit

let arguments = CommandLine.arguments
guard arguments.count >= 2, let pid = Int32(arguments[1]) else {
    print("usage: release-privacy-probe <pid>")
    exit(2)
}

let tokens = [
    "sk-FIXTURE-DO-NOT-USE-PRODUCTION",
    "sk-FIXTURE-DO-NOT-USE-BACKUP",
    "sk-FIXTURE-LEGACY-NEVER-DISPLAY"
]

func attr(_ element: AXUIElement, _ name: String) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
          let raw = value, CFGetTypeID(raw) == CFStringGetTypeID() else { return nil }
    return raw as? String
}

func children(_ element: AXUIElement) -> [AXUIElement] {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
          let list = value as? [AXUIElement] else { return [] }
    return list
}

var lines: [String] = []
var hits: [String] = []
func walk(_ element: AXUIElement, depth: Int) {
    let role = attr(element, kAXRoleAttribute) ?? "?"
    let label = attr(element, kAXDescriptionAttribute) ?? attr(element, kAXTitleAttribute) ?? ""
    let value = attr(element, kAXValueAttribute) ?? ""
    let text = "role=\(role) label=\(label) value=\(value)"
    lines.append(String(repeating: "  ", count: depth) + text)
    for token in tokens {
        if value.contains(token) || label.contains(token) || value.contains(String(token.dropLast(6))) {
            hits.append(text)
        }
    }
    for child in children(element) { walk(child, depth: depth + 1) }
}

let app = AXUIElementCreateApplication(pid)
// Give the app a moment; then walk windows and sheets.
var found = false
for attempt in 0..<30 {
    var windowsValue: CFTypeRef?
    if AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windowsValue) == .success,
       let windows = windowsValue as? [AXUIElement], !windows.isEmpty {
        for window in windows { walk(window, depth: 0) }
        found = true
        break
    }
    Thread.sleep(forTimeInterval: 0.5)
}

let out = """
probe target pid: \(pid)
window found: \(found)
total elements: \(lines.count)
token hits: \(hits.isEmpty ? "NONE" : String(hits.joined(separator: "\n")))
---
\(lines.joined(separator: "\n"))
"""
let path = CommandLine.arguments.count > 2 ? arguments[2] : "probe-output.txt"
try? out.write(toFile: path, atomically: true, encoding: .utf8)
print(hits.isEmpty ? "PROBE PASS: no synthetic token appears in the accessibility tree" : "PROBE FAIL: token exposed")
print("elements: \(lines.count), window found: \(found)")
exit(hits.isEmpty && found ? 0 : 1)
