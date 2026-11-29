// ===================================
// Selection Extractor
// v0.0.2 BUILD 2026-11-29 16:48
// Turns a selection of Cherri code into Shortcuts actions ready for the clipboard, pulling in the declarations above it that the selection depends on.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// RESULT TYPES
// ===================================

nonisolated struct SelectionActions {
    let actions: [[String: Any]]
    /// One short line per declaration pulled in from above, so the user can be told what was added.
    let included: [String]
}

/// What the compile closure throws. The text is the compiler's own error output.
nonisolated struct CompileFailure: Error {
    let text: String
}

nonisolated enum SelectionError: Error, Equatable {
    case emptySelection
    case noActions
    case unbalanced
    case functionCall(String)
    case missingDeclaration(String)
    case loopVariable(String)
    case compile(String)

    var message: String {
        switch self {
        case .emptySelection: return "Select some code first."
        case .noActions: return "There are no actions in that selection."
        case .unbalanced: return "Your selection cuts through a block. Select the whole block, including its closing brace."
        case .functionCall(let name): return "\(name)() is a function, and copying functions isn't supported yet."
        case .missingDeclaration(let name): return "Couldn't find where \(name) is defined above your selection."
        case .loopVariable(let name): return "\(name) comes from a loop around your selection. Select the whole loop."
        case .compile(let text): return text
        }
    }
}

// ===================================
// NESTING
// ===================================

/// Counts open braces and brackets while skipping strings and comments, because `{@name}` inside a string is not a block.
/// The compiler can't be trusted to catch this: a Repeat missing its closing brace compiles without any error.
private nonisolated struct Nesting {
    var depth = 0
    var inBlockComment = false
    var dipped = false

    mutating func feed(_ line: String) {
        let chars = Array(line)
        var index = 0
        var quote: Character?

        while index < chars.count {
            let char = chars[index]
            let next: Character? = index + 1 < chars.count ? chars[index + 1] : nil

            if inBlockComment {
                if char == "*", next == "/" {
                    inBlockComment = false
                    index += 1
                }
            } else if let open = quote {
                if char == "\\" {
                    index += 1
                } else if char == open {
                    quote = nil
                }
            } else if char == "\"" || char == "'" {
                quote = char
            } else if char == "/", next == "/" {
                return
            } else if char == "/", next == "*" {
                inBlockComment = true
                index += 1
            } else if char == "{" || char == "[" {
                depth += 1
            } else if char == "}" || char == "]" {
                depth -= 1
                if depth < 0 { dipped = true }
            }

            index += 1
        }
    }
}

// ===================================
// EXTRACTOR
// ===================================

// Pure logic with no UI, so it is nonisolated: it runs on a background task, while this project defaults everything to the main actor.
nonisolated enum SelectionExtractor {
    private enum Found {
        case declaration(ClosedRange<Int>)
        case loop
        case none
    }

    // Both compile errors name the missing thing in single quotes, which is the only part worth parsing.
    private static let missingReference = try! NSRegularExpression(pattern: "Undefined [a-z ]*reference '(\\w+)'")
    private static let missingAction = try! NSRegularExpression(pattern: "Undefined action '(\\w+)\\(\\)'")

    /// `compile` takes Cherri source and returns the unsigned plist, or throws CompileFailure.
    static func extract(source: String, selection: NSRange, compile: (String) throws -> Data) throws -> SelectionActions {
        guard selection.length > 0 else { throw SelectionError.emptySelection }

        let lines = source.components(separatedBy: "\n")
        var starts: [Int] = []
        var offset = 0
        for line in lines {
            starts.append(offset)
            offset += line.utf16.count + 1
        }

        func lineIndex(at position: Int) -> Int {
            var found = 0
            for (index, start) in starts.enumerated() where start <= position { found = index }
            return found
        }

        // Whole lines only, so a selection that starts mid-line still copies the statement it belongs to.
        let first = lineIndex(at: selection.location)
        let last = max(first, lineIndex(at: selection.location + selection.length - 1))
        let selected = Array(lines[first...last])

        var nesting = Nesting()
        for line in selected { nesting.feed(line) }
        if nesting.dipped || nesting.depth != 0 { throw SelectionError.unbalanced }

        var included: [ClosedRange<Int>] = []
        var resolved = Set<String>()

        for _ in 0..<16 {
            let ordered = included.sorted { $0.lowerBound < $1.lowerBound }
            let chunk = (ordered.flatMap { Array(lines[$0]) } + selected).joined(separator: "\n")

            do {
                let data = try compile(chunk)
                let actions = try workflowActions(in: data)
                if actions.isEmpty { throw SelectionError.noActions }

                return SelectionActions(actions: actions, included: ordered.map { describe($0, in: lines) })
            } catch let failure as CompileFailure {
                if let name = capture(missingReference, in: failure.text) {
                    // A name that was already pulled in and is still missing would loop forever.
                    guard resolved.insert(name).inserted else { throw SelectionError.missingDeclaration(name) }

                    switch findDeclaration(of: name, above: first, in: lines) {
                    case .declaration(let range): included.append(range)
                    case .loop: throw SelectionError.loopVariable(name)
                    case .none: throw SelectionError.missingDeclaration(name)
                    }
                } else if let name = capture(missingAction, in: failure.text), definesFunction(name, in: source) {
                    throw SelectionError.functionCall(name)
                } else {
                    throw SelectionError.compile(firstLine(of: failure.text))
                }
            }
        }

        throw SelectionError.compile("That selection depends on too many other lines.")
    }

    // ===================================
    // HELPERS
    // ===================================

    private static func workflowActions(in data: Data) throws -> [[String: Any]] {
        let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let root = plist as? [String: Any], let actions = root["WFWorkflowActions"] as? [[String: Any]] else {
            throw SelectionError.compile("The compiler's output wasn't a Shortcut.")
        }

        return actions
    }

    private static func capture(_ regex: NSRegularExpression, in text: String) -> String? {
        let range = NSRange(location: 0, length: text.utf16.count)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let captured = Range(match.range(at: 1), in: text) else { return nil }

        return String(text[captured])
    }

    private static func firstLine(of text: String) -> String {
        text.components(separatedBy: "\n").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? text
    }

    private static func definesFunction(_ name: String, in source: String) -> Bool {
        let pattern = "^\\s*function\\s+\(NSRegularExpression.escapedPattern(for: name))\\s*\\("
        return source.range(of: pattern, options: [.regularExpression]) != nil
            || source.components(separatedBy: "\n").contains { $0.range(of: pattern, options: .regularExpression) != nil }
    }

    private static func describe(_ range: ClosedRange<Int>, in lines: [String]) -> String {
        let head = lines[range.lowerBound].trimmingCharacters(in: .whitespaces)
        return range.count > 1 ? head + " …" : head
    }

    /// Walks up from the selection to the nearest line that declares `name`, or the loop that provides it.
    private static func findDeclaration(of name: String, above line: Int, in lines: [String]) -> Found {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        let declaration = try! NSRegularExpression(pattern: "^\\s*(?:@\(escaped)\\s*(?:=(?!=)|:)|const\\s+\(escaped)\\s*=(?!=))")
        let loop = try! NSRegularExpression(pattern: "^\\s*(?:repeat\\s+\(escaped)\\s+for\\b|for\\s+\(escaped)\\s+in\\b)")

        var index = line - 1
        while index >= 0 {
            let text = lines[index]
            let whole = NSRange(location: 0, length: text.utf16.count)

            if declaration.firstMatch(in: text, range: whole) != nil {
                // A declaration like `const x = if … { … }` runs over several lines, so follow it until its braces close.
                var end = index
                var nesting = Nesting()
                nesting.feed(text)
                while nesting.depth > 0, end + 1 < line {
                    end += 1
                    nesting.feed(lines[end])
                }

                return nesting.depth == 0 ? .declaration(index...end) : .none
            }

            if loop.firstMatch(in: text, range: whole) != nil { return .loop }

            index -= 1
        }

        return .none
    }
}
