// ===================================
// Editor Variables
// v0.0.6 BUILD 2026-12-25 10:14
// Finds the variables the code in the editor declares, written the way Cherri needs them referenced, so the action form can offer them in a menu instead of making people type them.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// VARIABLE NAMES
// ===================================

enum EditorVariables {
    // Cherri's built-in globals are case-sensitive and referenced bare.
    static let builtIns = ["ShortcutInput", "Clipboard", "CurrentDate", "Device"]

    // Mutable variables need the @ prefix when referenced, constants are referenced by their bare name.
    // Newest first, because the variable just made is usually the one wanted and big scripts declare hundreds.
    static func names(in source: String) -> [String] {
        let patterns: [(pattern: String, prefix: String)] = [
            (#"^\s*@(\w+)\s*(?:[:=]|[+\-*/]=)"#, "@"),
            (#"^\s*const\s+(\w+)\s*="#, "")
        ]

        var found: [(position: Int, name: String)] = []
        let whole = NSRange(source.startIndex..., in: source)

        for (pattern, prefix) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { continue }

            for match in regex.matches(in: source, range: whole) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                found.append((match.range.location, prefix + String(source[range])))
            }
        }

        var names: [String] = []
        for entry in found.sorted(by: { $0.position > $1.position }) where !names.contains(entry.name) {
            names.append(entry.name)
        }

        return names
    }

    // The variables that hold the result of one of these actions, newest first, so a form can offer the ones that fit it.
    static func names(in source: String, madeBy calls: [String]) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"^\s*(?:@(\w+)|const\s+(\w+))\s*=\s*(\w+)\("#, options: [.anchorsMatchLines]) else { return [] }

        // The last line that sets a name decides what it holds.
        var made: [String: Bool] = [:]
        for match in regex.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            guard let call = Range(match.range(at: 3), in: source) else { continue }
            let fits = calls.contains(String(source[call]))

            if let range = Range(match.range(at: 1), in: source) {
                made["@" + source[range]] = fits
            } else if let range = Range(match.range(at: 2), in: source) {
                made[String(source[range])] = fits
            }
        }

        return names(in: source).filter { made[$0] == true }
    }

    // The loop variables the end of this code is inside of, innermost first. A loop's variable exists only between its braces, so code above the cursor that has already closed the loop does not count. Cherri wants them written with the @ in an argument (alert(@i)), the same as any other variable.
    static func loopNames(in source: String) -> [String] {
        guard let header = try? NSRegularExpression(pattern: #"^\s*(?:repeat\s+(\w+)\s+for\s|for\s+(\w+)\s+in\s)"#) else { return [] }

        var nesting = Nesting()
        var open: [(name: String, depth: Int)] = []

        for line in source.components(separatedBy: "\n") {
            let before = nesting.depth
            nesting.feed(line)

            while let last = open.last, last.depth > nesting.depth {
                open.removeLast()
            }

            guard nesting.depth > before, !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") else { continue }

            let range = NSRange(line.startIndex..., in: line)
            guard let match = header.firstMatch(in: line, range: range) else { continue }

            for group in 1...2 {
                guard let nameRange = Range(match.range(at: group), in: line) else { continue }

                // An underscore is how the decompiler names a loop whose variable nothing uses.
                let name = String(line[nameRange])
                if name != "_" { open.append((name, nesting.depth)) }
            }
        }

        return open.reversed().map { "@" + $0.name }
    }

    // What a variable menu offers at the cursor: the loops it is inside of first, then everything declared above.
    static func namesInScope(of codeAbove: String) -> [String] {
        loopNames(in: codeAbove) + names(in: codeAbove)
    }

    // The type of what a variable or constant was last given, in the catalog's words. For an action's result that's what the action says it gives back. Nil when nothing says, so callers let it through.
    static func heldType(of name: String, in source: String, returns: [String: String]) -> String? {
        let bare = name.hasPrefix("@") ? String(name.dropFirst()) : name
        let start = (name.hasPrefix("@") ? "@" : #"const\s+"#) + NSRegularExpression.escapedPattern(for: bare)
        guard let regex = try? NSRegularExpression(pattern: #"^[ \t]*"# + start + #"[ \t]*(?::[ \t]*(\w+)|=(?!=)[ \t]*(.*?))[ \t]*$"#, options: [.anchorsMatchLines]),
              let match = regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).last else { return nil }

        if let range = Range(match.range(at: 1), in: source) {
            return String(source[range])
        }

        guard let range = Range(match.range(at: 2), in: source) else { return nil }
        let value = source[range]

        switch value.first {
        case "\"", "'":
            return "text"
        case "[":
            return "array"
        case "{":
            return "dictionary"
        case let first? where first.isNumber || first == "-":
            return "number"
        default:
            break
        }

        if value == "true" || value == "false" { return "bool" }

        let call = value.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        guard value.dropFirst(call.count).first == "(", let type = returns[String(call)], !type.isEmpty, type != "variable" else { return nil }
        return type
    }

    // What a variable was last given, read from the line that set it: quotes mean text, a bracket a list, a digit a number. Nil when the line is something this cannot judge (an action call, say), so callers stay quiet instead of guessing.
    static func kind(of name: String, in source: String) -> VariableKind? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        let pattern = #"^[ \t]*@"# + escaped + #"[ \t]*(?::[ \t]*(\w+)|=(?!=)[ \t]*(.*?))[ \t]*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return nil }

        let whole = NSRange(source.startIndex..., in: source)
        guard let match = regex.matches(in: source, range: whole).last else { return nil }

        // "@x: type" declares the kind without a value.
        if let range = Range(match.range(at: 1), in: source) {
            switch String(source[range]) {
            case "text":
                return .text
            case "number", "float":
                return .number
            case "array":
                return .list
            default:
                return nil
            }
        }

        guard let range = Range(match.range(at: 2), in: source) else { return nil }
        let value = String(source[range])

        if value.hasPrefix("\"") || value.hasPrefix("'") { return .text }
        if value.hasPrefix("[") { return .list }
        if let first = value.first, first.isNumber || first == "-" || first == "(" { return .number }

        return nil
    }
}

enum VariableKind {
    case text
    case number
    case list
}
