// ===================================
// Empty Shortcut Check
// v0.0.4 BUILD 2026-12-25 12:38
// Spots a compile that produced a shortcut with no actions, and explains why using the model's own MISSING comments, so an empty file is never handed back as a success. Also counts automation triggers so the app can warn that Shortcuts switches them off on import.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// CHECK
// ===================================

// Cherri drops comments when it compiles, so code made only of "// MISSING: ..." lines (what the AI writes when a request can't be done) compiles without error into a shortcut with nothing in it. Shortcuts also can't run a shortcut that has a trigger and no actions.
nonisolated enum EmptyShortcutCheck {

    // ===================================
    // ACTION COUNT
    // ===================================

    // The compiler hands back an XML plist, where every action carries one identifier key.
    static func actionCount(inPlist plist: Data) -> Int {
        let text = String(decoding: plist, as: UTF8.self)
        return text.components(separatedBy: "<key>WFWorkflowActionIdentifier</key>").count - 1
    }

    // ===================================
    // TRIGGER COUNT
    // ===================================

    // Automation triggers sit beside the actions, each with one identifier key.
    static func triggerCount(inPlist plist: Data) -> Int {
        let text = String(decoding: plist, as: UTF8.self)
        return text.components(separatedBy: "<key>WFTriggerIdentifier</key>").count - 1
    }

    // Shortcuts adds every imported automation switched off, and the switch can't be set from a shortcut file.
    static let triggerNotice = "This shortcut has automation triggers. Shortcuts adds them switched off, so open the shortcut and turn each one on."

    // ===================================
    // MISSING NOTES
    // ===================================

    // The text after "MISSING:" on each comment line, in the order they were written.
    static func missingNotes(in code: String) -> [String] {
        var notes: [String] = []
        for line in code.split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("//"), let range = trimmed.range(of: "MISSING:") else { continue }
            let note = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !note.isEmpty { notes.append(note) }
        }
        return notes
    }

    // ===================================
    // MESSAGE
    // ===================================

    // What the person sees when there is nothing to build.
    static func message(for code: String) -> String {
        let notes = missingNotes(in: code)
        if notes.isEmpty, code.split(separator: "\n").contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#trigger") }) {
            return "Your automation needs at least one action under its #trigger line. Shortcuts can't run a trigger by itself. Add any action, even a comment, and try again."
        }
        if notes.isEmpty {
            return "This code compiles to a shortcut with no actions, so there is nothing to build."
        }
        let list = notes.map { "- \($0)" }.joined(separator: "\n")
        return "Nothing was built, because Cherri is missing something this needs:\n\(list)"
    }
}
