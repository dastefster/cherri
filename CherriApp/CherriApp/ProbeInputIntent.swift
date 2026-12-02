// ===================================
// Probe Input Intent
// v0.0.3 BUILD 2026-12-02 10:47
// Debug-only experiment: logs exactly what Shortcuts hands a third-party action (a file, text or a link), and for a shortcut file whether it can be opened and read on the device.
// dev by @dastefster 🍒🔨
// ===================================

#if DEBUG
import AppIntents
import Foundation
import UniformTypeIdentifiers

// ===================================
// PROBE INPUT
// ===================================

// THROWAWAY: lives only in debug builds and is never meant to ship.
struct ProbeInputIntent: AppIntent {
    static let title: LocalizedStringResource = "Probe Input"
    static let description = IntentDescription(
        "Debug only. Logs what Shortcuts passed in: a file, text or a link.",
        categoryName: "Debugging"
    )

    static let openAppWhenRun = false

    // Test: only shortcut files, to prove Shortcuts still hands over a picked shortcut under the stricter type.
    // It was .item before (the root of every file-like type, so no filtering) and that worked on a phone.
    @Parameter(title: "File", supportedContentTypes: [UTType(importedAs: "com.apple.shortcut")])
    var file: IntentFile?

    @Parameter(title: "Text")
    var text: String?

    @Parameter(title: "Link")
    var link: URL?

    static var parameterSummary: some ParameterSummary {
        Summary("Probe \(\.$file) \(\.$text) \(\.$link)")
    }

    func perform() async throws -> some IntentResult {
        var reported = false

        if let file {
            reported = true
            IntentLogStore.append(kind: "probe", message: Self.describe(file))
        }
        if let text {
            reported = true
            IntentLogStore.append(kind: "probe", message: "text: \(text.count) chars: \(text.prefix(80))")
        }
        if let link {
            reported = true
            IntentLogStore.append(kind: "probe", message: "link: \(link.absoluteString)")
        }
        if !reported {
            IntentLogStore.append(kind: "probe", message: "nothing received")
        }

        return .result()
    }

    // ===================================
    // DESCRIBE A FILE
    // ===================================

    // The first bytes tell us what the file really is: "bplist00" is a plain Shortcut, "AEA1" is a signed one.
    private static func describe(_ file: IntentFile) -> String {
        let data = file.data
        let head = data.prefix(8).map { String(format: "%02x", $0) }.joined()
        let name = file.filename
        let type = file.type?.identifier ?? "unknown"
        return "file: name=\(name) type=\(type) bytes=\(data.count) head=\(head)\n\(openAsShortcut(data))"
    }

    // Can we read the actions out of it on the device? Logs the count and the first few identifiers, or why not.
    private static func openAsShortcut(_ data: Data) -> String {
        do {
            let plist = try ShortcutFileReader.readPlist(from: data)
            let actions = (plist["WFWorkflowActions"] as? [[String: Any]]) ?? []
            let names = actions.prefix(4).compactMap { $0["WFWorkflowActionIdentifier"] as? String }
            return "opened: \(actions.count) actions, first: \(names.joined(separator: ", "))"
        } catch {
            return "could not open: \(error)"
        }
    }
}
#endif
