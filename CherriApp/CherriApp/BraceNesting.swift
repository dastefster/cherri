// ===================================
// Brace Nesting
// v0.0.2 BUILD 2027-01-01 02:48
// Counts open braces and brackets line by line while skipping strings and comments, so code that only looks like a block (like {@name} inside a string) is not counted. Shared by Copy as Actions and by the loop scoping in the action forms.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// NESTING
// ===================================

/// The compiler can't be trusted to catch an unclosed block: a Repeat missing its closing brace compiles without any error.
nonisolated struct Nesting {
    var depth = 0
    var inBlockComment = false
    var dipped = false

    mutating func feed(_ line: String) {
        // A name is free text, so a brace or a /* in it means nothing.
        if !inBlockComment, line.hasPrefix("#define name ") { return }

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
