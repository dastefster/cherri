// ===================================
// Editor Options
// v0.0.1 BUILD 2027-01-01 03:49
// The Premium editor settings in one value (indentation, invisible characters, lines, page guide, typing help, search, formatting, scrolling), how they're saved, and the rules for what a keystroke turns into: closing brackets, keeping the indent, and the Tab key. The defaults are how the editor behaves without Premium.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// OPTIONS
// ===================================

nonisolated struct EditorOptions: Codable, Equatable {
    enum TabKey: String, Codable, CaseIterable {
        case insertsTab
        case indentsLine
    }

    // Appearance
    var showsCursorPosition = false

    // Indentation
    var usesSpaces = true
    var tabWidth = 4
    var tabKey = TabKey.insertsTab
    var indentsNewLines = false

    // Invisible characters
    var showsTabs = false
    var showsSpaces = false
    var showsNonBreakingSpaces = false
    var showsLineBreaks = false

    // Lines
    var lineHeight = 100
    var letterSpacing = 0.0
    var wrapsLines = true
    var showsLineNumbers = false
    var highlightsLine = false
    var limitsWidth = false

    // Page guide
    var showsPageGuide = false
    var guideColumn = 40

    // Editing
    var autocorrects = false
    var autocapitalizes = false
    var closesPairs = false
    var deletesPairs = false

    // Search
    var loopsSearch = true
    var showsLoopOverlay = true
    var playsLoopHaptic = true

    // Formatting
    var formatsIndent = true
    var formatsCommas = true
    var trimsLineEnds = true
    var limitsBlankLines = true

    // Scrolling
    var verticalOverscroll = 0.0
    var horizontalOverscroll = 0.0
    var locksScrollDirection = true
    var bouncesHorizontally = true
    var bouncesVertically = true

    static let tabWidths = 1...8
    static let lineHeights = 100...200
    static let letterSpacings = -1.0...5.0
    static let guideColumns = 20...200
    static let overscrolls = 0.0...1.0

    var indentUnit: String {
        usesSpaces ? String(repeating: " ", count: tabWidth) : "\t"
    }

    var showsInvisibles: Bool {
        showsTabs || showsSpaces || showsNonBreakingSpaces || showsLineBreaks
    }
}

// ===================================
// SAVING
// ===================================

extension EditorOptions {
    // All of them live under one key as JSON, so a view can watch a single value.
    nonisolated static let key = "editorOptions"

    nonisolated var saved: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    // Laid over the defaults, so settings added in a later version don't wipe the ones saved before it.
    nonisolated init(saved: String) {
        self.init()
        guard let stored = Self.fields(Data(saved.utf8)),
              let defaults = try? JSONEncoder().encode(self),
              let base = Self.fields(defaults),
              let data = try? JSONSerialization.data(withJSONObject: base.merging(stored.filter { base[$0.key] != nil }) { $1 }),
              let options = try? JSONDecoder().decode(EditorOptions.self, from: data) else { return }

        self = options
        tabWidth = min(max(tabWidth, Self.tabWidths.lowerBound), Self.tabWidths.upperBound)
        lineHeight = min(max(lineHeight, Self.lineHeights.lowerBound), Self.lineHeights.upperBound)
        letterSpacing = min(max(letterSpacing, Self.letterSpacings.lowerBound), Self.letterSpacings.upperBound)
        guideColumn = min(max(guideColumn, Self.guideColumns.lowerBound), Self.guideColumns.upperBound)
        verticalOverscroll = min(max(verticalOverscroll, 0), 1)
        horizontalOverscroll = min(max(horizontalOverscroll, 0), 1)
    }

    private nonisolated static func fields(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

// ===================================
// READING CODE
// ===================================

// Where a spot in the code is: plain code, inside quotes, or inside a comment, and which brackets are still open there.
nonisolated struct CodePosition {
    enum Place: Equatable {
        case code
        case text
        case rawText
        case comment
    }

    var place = Place.code
    // Where each bracket that's still open sits.
    var open: [Int] = []

    private static let nameDefinition = Array("#define name ".utf16)

    init(in units: [UInt16], at end: Int) {
        var index = 0
        var lineStart = true

        while index < end {
            let unit = units[index]
            let next = index + 1 < units.count ? units[index + 1] : 0

            switch place {
            case .comment:
                if unit == 42, next == 47 {
                    // The cursor can sit between the two characters, and then the comment isn't over yet.
                    if index + 1 < end { place = .code }
                    index += 1
                }
            case .text, .rawText:
                if unit == 92, place == .text {
                    index += 1
                } else if unit == (place == .text ? 34 : 39) {
                    place = .code
                }
            case .code:
                if lineStart, units[index...].starts(with: Self.nameDefinition) || (unit == 47 && next == 47) {
                    guard let lineEnd = Self.lineEnd(units, from: index, before: end) else { place = .comment; return }
                    index = lineEnd
                } else if unit == 47, next == 47 {
                    guard let lineEnd = Self.lineEnd(units, from: index, before: end) else { place = .comment; return }
                    index = lineEnd
                } else if unit == 47, next == 42 {
                    place = .comment
                    index += 1
                } else if unit == 34 {
                    place = .text
                } else if unit == 39 {
                    place = .rawText
                } else if unit == 40 || unit == 91 || unit == 123 {
                    open.append(index)
                } else if unit == 41 || unit == 93 || unit == 125 {
                    _ = open.popLast()
                }
            }

            lineStart = index < units.count && units[index] == 10
            index += 1
        }
    }

    // Nil when the line goes on past the spot being asked about.
    private static func lineEnd(_ units: [UInt16], from start: Int, before end: Int) -> Int? {
        var index = start
        while index < end {
            if units[index] == 10 { return index }
            index += 1
        }
        return nil
    }
}

// ===================================
// TYPING RULES
// ===================================

nonisolated enum TypingRules {
    struct Edit: Equatable {
        var range: NSRange
        var text: String
        var selection: NSRange
    }

    private static let closers: [String: String] = ["(": ")", "[": "]", "{": "}", "\"": "\"", "'": "'"]

    // What a keystroke should do instead of just being typed. Nil leaves it alone.
    static func edit(in text: String, range: NSRange, typing typed: String, options: EditorOptions) -> Edit? {
        switch typed {
        case "\t":
            return tab(in: text, range: range, options: options)
        case "\n":
            return options.indentsNewLines ? newLine(in: text, range: range, options: options) : nil
        case "":
            return options.deletesPairs ? deletingPair(in: text, range: range) : nil
        default:
            guard typed.utf16.count == 1 else { return nil }
            if typed == "}", options.indentsNewLines, let edit = closingBrace(in: text, range: range) { return edit }
            return options.closesPairs ? pair(in: text, range: range, typing: typed) : nil
        }
    }

    // ===================================
    // BRACKETS AND QUOTES
    // ===================================

    private static func pair(in text: String, range: NSRange, typing typed: String) -> Edit? {
        let isCloser = [")", "]", "}"].contains(typed)
        guard isCloser || closers[typed] != nil else { return nil }

        let units = Array(text.utf16)
        let after = NSMaxRange(range)
        guard after <= units.count else { return nil }

        let next: UInt16? = after < units.count ? units[after] : nil
        let position = CodePosition(in: units, at: range.location)
        let isQuote = typed == "\"" || typed == "'"
        let insideOwnQuotes = (typed == "\"" && position.place == .text) || (typed == "'" && position.place == .rawText)

        // Selected code gets wrapped.
        if range.length > 0 {
            guard let closer = closers[typed], position.place != .comment else { return nil }
            let selected = (text as NSString).substring(with: range)
            return Edit(range: range, text: typed + selected + closer, selection: NSRange(location: range.location + 1, length: range.length))
        }

        // Typing the closer that's already there steps over it.
        if isCloser || insideOwnQuotes {
            guard next == typed.utf16.first else { return nil }
            if isCloser {
                // Only when nothing before the cursor still needs one more than what's already on the line.
                guard position.place == .code, let opener = position.open.last, closers[String(utf16CodeUnits: [units[opener]], count: 1)] == typed else { return nil }
                let lineEnd = units[after...].firstIndex(of: 10) ?? units.count
                let following = units[after..<lineEnd].prefix { $0 == typed.utf16.first }.count
                let waiting = position.open.reversed().prefix { units[$0] == units[opener] }.count
                guard waiting <= following else { return nil }
            }
            return Edit(range: NSRange(location: range.location, length: 0), text: "", selection: NSRange(location: range.location + 1, length: 0))
        }

        // Inside text, only {name} makes sense as a pair.
        switch position.place {
        case .comment, .rawText:
            return nil
        case .text:
            guard typed == "{" else { return nil }
        case .code:
            // An apostrophe after a letter is an apostrophe.
            if isQuote, range.location > 0, isWord(units[range.location - 1]) { return nil }
        }

        // In front of other code, a bracket is usually meant to go around it, and then a closer right here would be in the way.
        let hasRoom = next.map { [32, 9, 10, 13, 41, 93, 125, 44].contains($0) || ($0 == 34 && position.place == .text) } ?? true
        guard hasRoom, let closer = closers[typed] else { return nil }

        return Edit(range: range, text: typed + closer, selection: NSRange(location: range.location + 1, length: 0))
    }

    private static func deletingPair(in text: String, range: NSRange) -> Edit? {
        let units = Array(text.utf16)
        guard range.length == 1, range.location + 1 < units.count,
              let closer = closers[String(utf16CodeUnits: [units[range.location]], count: 1)]?.utf16.first,
              units[range.location + 1] == closer else { return nil }

        let place = CodePosition(in: units, at: range.location).place
        guard place == .code || (place == .text && units[range.location] == 123) else { return nil }

        return Edit(range: NSRange(location: range.location, length: 2), text: "", selection: NSRange(location: range.location, length: 0))
    }

    private static func isWord(_ unit: UInt16) -> Bool {
        Unicode.Scalar(unit).map { CharacterSet.alphanumerics.contains($0) || $0 == "_" } ?? true
    }

    // ===================================
    // INDENTING
    // ===================================

    private static func newLine(in text: String, range: NSRange, options: EditorOptions) -> Edit? {
        let source = text as NSString
        let units = Array(text.utf16)
        guard NSMaxRange(range) <= units.count else { return nil }

        let position = CodePosition(in: units, at: range.location)
        // Spaces added inside quotes would end up in the shortcut.
        guard position.place == .code || position.place == .comment else { return nil }

        let lineStart = source.lineRange(for: NSRange(location: range.location, length: 0)).location
        let head = source.substring(with: NSRange(location: lineStart, length: range.location - lineStart))
        let leading = String(head.prefix { $0 == " " || $0 == "\t" })
        let trimmed = head.trimmingCharacters(in: .whitespaces)
        let opener = trimmed.last.map(String.init) ?? ""
        let opensItem = trimmed.hasPrefix("item ") && opener == ":"
        let opensBlock = position.place == .code && (["{", "[", "("].contains(opener) || opensItem)

        guard opensBlock else {
            return leading.isEmpty ? nil : inserting("\n" + leading, over: range)
        }

        let body = "\n" + leading + (leading.contains("\t") ? "\t" : options.indentUnit)
        // Return between { and } puts the closing one on a line of its own.
        if NSMaxRange(range) < units.count, closers[opener]?.utf16.first == units[NSMaxRange(range)] {
            return Edit(range: range, text: body + "\n" + leading, selection: NSRange(location: range.location + body.utf16.count, length: 0))
        }
        return inserting(body, over: range)
    }

    // A closing brace on a line of its own lines up with the line that opened the block.
    private static func closingBrace(in text: String, range: NSRange) -> Edit? {
        let source = text as NSString
        let units = Array(text.utf16)
        guard range.length == 0, range.location <= units.count else { return nil }

        let lineStart = source.lineRange(for: NSRange(location: range.location, length: 0)).location
        let head = NSRange(location: lineStart, length: range.location - lineStart)
        let spaces = source.substring(with: head)
        let position = CodePosition(in: units, at: range.location)
        guard !spaces.isEmpty, spaces.allSatisfy({ $0 == " " || $0 == "\t" }), position.place == .code,
              let opener = position.open.last, units[opener] == 123 else { return nil }

        let openingLine = source.substring(with: source.lineRange(for: NSRange(location: opener, length: 0)))
        let leading = String(openingLine.prefix { $0 == " " || $0 == "\t" })
        // The brace that's already waiting after the cursor is stepped over by the pair rule.
        if range.location < units.count, units[range.location] == 125 { return nil }
        return leading == spaces ? nil : inserting(leading + "}", over: head)
    }

    private static func tab(in text: String, range: NSRange, options: EditorOptions) -> Edit? {
        let source = text as NSString
        guard NSMaxRange(range) <= source.length else { return nil }

        if options.tabKey == .indentsLine || source.substring(with: range).contains("\n") {
            return shifting(in: text, range: range, options: options, outward: false)
        }
        guard options.usesSpaces else { return nil }

        // Only as many spaces as it takes to reach the next stop.
        let lineStart = source.lineRange(for: NSRange(location: range.location, length: 0)).location
        var column = 0
        for character in source.substring(with: NSRange(location: lineStart, length: range.location - lineStart)) {
            column += character == "\t" ? options.tabWidth - column % options.tabWidth : 1
        }
        return inserting(String(repeating: " ", count: options.tabWidth - column % options.tabWidth), over: range)
    }

    // Moves every line the selection touches one level in or out.
    static func shifting(in text: String, range: NSRange, options: EditorOptions, outward: Bool) -> Edit? {
        let source = text as NSString
        guard NSMaxRange(range) <= source.length else { return nil }

        // A selection that ends right at the start of a line doesn't include that line.
        let endsAtLineStart = range.length > 0 && source.character(at: NSMaxRange(range) - 1) == 10
        let lines = source.lineRange(for: NSRange(location: range.location, length: endsAtLineStart ? range.length - 1 : range.length))
        let old = source.substring(with: lines)
        let unit = options.indentUnit
        var firstChange = 0

        let shifted = old.components(separatedBy: "\n").enumerated().map { index, line -> String in
            var result = line
            if outward {
                if line.hasPrefix("\t") {
                    result.removeFirst()
                } else {
                    result.removeFirst(min(line.prefix { $0 == " " }.count, options.tabWidth))
                }
            } else if !line.isEmpty || (range.length == 0 && index == 0) {
                result = unit + line
            }
            if index == 0 { firstChange = result.utf16.count - line.utf16.count }
            return result
        }.joined(separator: "\n")
        guard shifted != old else { return nil }

        let change = shifted.utf16.count - old.utf16.count
        let location = max(lines.location, range.location + firstChange)
        let end = max(location, NSMaxRange(range) + change)
        return Edit(range: lines, text: shifted, selection: NSRange(location: location, length: range.length == 0 ? 0 : end - location))
    }

    private static func inserting(_ text: String, over range: NSRange) -> Edit {
        Edit(range: range, text: text, selection: NSRange(location: range.location + text.utf16.count, length: 0))
    }
}
