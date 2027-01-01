// ===================================
// Cherri Formatter
// v0.0.1 BUILD 2027-01-01 03:49
// Tidies Cherri code without changing what it does: lines up the indent, puts a space after commas, removes spaces at the ends of lines and limits blank lines. Text in quotes, comments that run over several lines, and the shortcut's name are never touched.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// FORMATTER
// ===================================

nonisolated enum CherriFormatter {
    // A bracket that's still open: how deep the line that opened it sits, and whether a menu item inside it has started.
    private struct Block {
        let level: Int
        var inItem = false
    }

    private enum Place {
        case code
        case text
        case rawText
        case comment
    }

    static func format(_ code: String, options: EditorOptions) -> String {
        var result: [String] = []
        var blocks: [Block] = []
        var place = Place.code

        for line in code.components(separatedBy: "\n") {
            // A line that starts inside quotes or a comment belongs to them, so it's only read, never changed.
            let startedInside = place != .code
            let isName = !startedInside && line.hasPrefix("#define name ")
            if isName {
                result.append(line)
                continue
            }

            let content = startedInside ? line : String(line.drop { $0 == " " || $0 == "\t" })
            let level = startedInside ? 0 : Self.level(of: content, in: &blocks)
            let (rebuilt, endedIn) = read(content, from: place, level: level, blocks: &blocks, spacingCommas: options.formatsCommas && !startedInside)
            place = endedIn

            if startedInside {
                result.append(line)
                continue
            }

            var tidy = rebuilt
            // Spaces at the end of an open quote are part of the text.
            if options.trimsLineEnds, endedIn == .code || endedIn == .comment {
                while let last = tidy.last, last == " " || last == "\t" || last == "\r" { tidy.removeLast() }
            }

            if tidy.isEmpty {
                if options.limitsBlankLines, result.last?.allSatisfy(\.isWhitespace) == true { continue }
                result.append(options.trimsLineEnds ? "" : line)
            } else if options.formatsIndent {
                result.append(String(repeating: options.indentUnit, count: level) + tidy)
            } else {
                result.append(String(line.prefix { $0 == " " || $0 == "\t" }) + tidy)
            }
        }

        return result.joined(separator: "\n")
    }

    // ===================================
    // INDENT
    // ===================================

    private static func level(of content: String, in blocks: inout [Block]) -> Int {
        // A line that starts by closing something lines up with the line that opened it.
        let closing = content.prefix { ")]}".contains($0) }.count
        if closing > 0, !blocks.isEmpty {
            return blocks[max(0, blocks.count - closing)].level
        }

        guard let last = blocks.indices.last else { return 0 }
        if isMenuItem(content) {
            blocks[last].inItem = true
            return blocks[last].level + 1
        }
        return blocks[last].level + (blocks[last].inItem ? 2 : 1)
    }

    // item "One": opens a body without a brace, up to the next item or the end of the menu.
    private static func isMenuItem(_ content: String) -> Bool {
        content.range(of: #"^item\s+("(\\.|[^"\\])*"|'[^']*'|[^"']+?)\s*:\s*(//.*|/\*.*\*/\s*)?$"#, options: .regularExpression) != nil
    }

    // ===================================
    // READING A LINE
    // ===================================

    private static func read(_ content: String, from start: Place, level: Int, blocks: inout [Block], spacingCommas: Bool) -> (text: String, place: Place) {
        let characters = Array(content)
        var place = start
        var output = ""
        var index = 0

        while index < characters.count {
            let character = characters[index]
            let next: Character? = index + 1 < characters.count ? characters[index + 1] : nil
            output.append(character)

            switch place {
            case .comment:
                if character == "*", next == "/" {
                    output.append("/")
                    index += 1
                    place = .code
                }
            case .text:
                if character == "\\", let next {
                    output.append(next)
                    index += 1
                } else if character == "\"" {
                    place = .code
                }
            case .rawText:
                if character == "'" { place = .code }
            case .code:
                switch character {
                case "/" where next == "/":
                    output.append(contentsOf: characters[(index + 1)...])
                    return (output, .code)
                case "/" where next == "*":
                    output.append("*")
                    index += 1
                    place = .comment
                case "\"":
                    place = .text
                case "'":
                    place = .rawText
                case "(", "[", "{":
                    blocks.append(Block(level: level))
                case ")", "]", "}":
                    _ = blocks.popLast()
                case "," where spacingCommas:
                    if let next, !next.isWhitespace, !",)]}".contains(next) { output.append(" ") }
                default:
                    break
                }
            }
            index += 1
        }

        return (output, place)
    }
}
