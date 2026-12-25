// ===================================
// AI Answer
// v0.0.1 BUILD 2026-12-25 18:18
// Gets code that an AI wrote ready to build: takes it out of the markdown fences some models add, and turns the "// MISSING:" and "// TODO:" notes it leaves into one Comment action at the top of the shortcut. The compiler drops // comments, so without this nobody would know a step was left out.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

nonisolated enum AIAnswer {

    // ===================================
    // FENCES
    // ===================================

    // Only an answer that starts with a fence is unwrapped, so text in someone's code that happens to hold one is left alone.
    static func unfenced(_ answer: String) -> String {
        var lines = answer.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines)
        guard let first = lines.first, isFence(first) else { return answer }

        lines.removeFirst()
        // Whatever the model says after the closing fence goes too.
        if let end = lines.firstIndex(where: isFence) {
            lines.removeSubrange(end...)
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isFence(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("```")
    }

    // ===================================
    // NOTES
    // ===================================

    struct Notes: Equatable {
        var missing: [String] = []
        var toDo: [String] = []

        var isEmpty: Bool { missing.isEmpty && toDo.isEmpty }
    }

    // A note can have its own line or follow some code, like "#trigger leave // TODO: pick the place in Shortcuts".
    static func notes(in code: String) -> Notes {
        var notes = Notes()
        for line in code.components(separatedBy: .newlines) {
            guard let match = line.firstMatch(of: /\/\/\s*(MISSING|TODO)\s*:\s*(.+)$/) else { continue }

            // An odd number of quotes before it means it is inside a text, not a comment.
            let before = line[..<match.range.lowerBound].replacing("\\\"", with: "")
            guard before.count(where: { $0 == "\"" }).isMultiple(of: 2) else { continue }

            let note = match.2.trimmingCharacters(in: .whitespaces)
            if match.1 == "MISSING" {
                if !notes.missing.contains(note) { notes.missing.append(note) }
            } else if !notes.toDo.contains(note) {
                notes.toDo.append(note)
            }
        }
        return notes
    }

    // What the Comment action says.
    static func comment(for notes: Notes) -> String {
        var parts: [String] = []
        if !notes.missing.isEmpty {
            parts.append("Not in this shortcut, because Cherri can't do it yet:\n" + list(notes.missing))
        }
        if !notes.toDo.isEmpty {
            parts.append("Left for you to do:\n" + list(notes.toDo))
        }
        return parts.joined(separator: "\n\n")
    }

    private static func list(_ notes: [String]) -> String {
        notes.map { "- \($0)" }.joined(separator: "\n")
    }

    // ===================================
    // COMMENT ACTION
    // ===================================

    // The same code with the notes as its first action, or nil when there are none. It goes after the lines that have to come first: names, includes and triggers.
    static func addingNotes(to code: String) -> String? {
        let notes = notes(in: code)
        guard !notes.isEmpty else { return nil }

        var lines = code.components(separatedBy: .newlines)
        let start = lines.firstIndex { line in
            let text = line.trimmingCharacters(in: .whitespaces)
            return !text.isEmpty && !text.hasPrefix("#") && !text.hasPrefix("//")
        } ?? lines.endIndex

        // Single quotes keep braces as plain text, so only the quotes themselves and backslashes need care.
        let text = comment(for: notes)
            .replacing("\\", with: "/")
            .replacing("'", with: "\\'")
        lines.insert("comment('\(text)')", at: start)
        return lines.joined(separator: "\n")
    }
}
