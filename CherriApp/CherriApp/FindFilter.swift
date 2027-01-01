// ===================================
// Find Filter
// v0.0.4 BUILD 2027-01-01 02:18
// Turns what the Find form collected into one Cherri line: the find or filter call with its sort and limit, then the 'where' clause with one comparison per row. Also says in plain words why a filter can't be added yet.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// KEYS
// ===================================

nonisolated enum FindKeys {
    static let input = "find.input"
    static let count = "find.count"
    // "||" when any row is enough, otherwise all of them have to match.
    static let join = "find.join"
    static let sort = "find.sort"
    static let order = "find.order"
    static let limited = "find.limited"
    static let limit = "find.limit"

    static func row(_ index: Int, _ part: String) -> String { "find.\(index).\(part)" }

    // field and op are menu choices, kind says how the value is written (typed text, or "variable"), and the second value is only for "is between". A variable is kept apart from the typed value, because a date picker can't show one: sharing a place, @birthday stayed in the code while the picker said today.
    static let parts = ["field", "op", "v", "v.variable", "kind", "v2", "v2.variable", "kind2", "unit"]
}

// ===================================
// ROW
// ===================================

// A menu entry. A yes or no field gets two, like "Is Completed" and "Is Not Completed", the way Shortcuts lists them.
nonisolated struct FindMenuEntry: Hashable, Identifiable {
    let title: String
    let field: FindField
    let isNegated: Bool

    var id: String { title }
}

nonisolated struct FindRow {
    let entry: FindMenuEntry
    let comparison: FindComparison
    let comparisons: [FindComparison]
    // The first row of a filter that can't do without it.
    let isLocked: Bool

    var field: FindField { entry.field }
}

nonisolated extension CatalogFind {
    var entries: [FindMenuEntry] {
        fields.flatMap { field -> [FindMenuEntry] in
            let entry = FindMenuEntry(title: field.name, field: field, isNegated: false)
            guard let negated = field.negated else { return [entry] }
            return [entry, FindMenuEntry(title: negated, field: field, isNegated: true)]
        }
    }

    func rowCount(in entered: [String: String]) -> Int {
        max(required == nil ? 0 : 1, Int(entered[FindKeys.count] ?? "") ?? 0)
    }

    // Reads one row, falling back to what Shortcuts starts with wherever nothing was picked yet.
    func row(_ index: Int, in entered: [String: String]) -> FindRow? {
        let isLocked = required != nil && index == 0
        let wanted = isLocked ? required : entered[FindKeys.row(index, "field")]
        let entries = entries
        guard let entry = entries.first(where: { $0.title == wanted }) ?? entries.first(where: { $0.title == start }) ?? entries.first else { return nil }

        var comparisons = entry.field.comparisons
        if isLocked, let firstWords {
            comparisons = comparisons.filter { firstWords.contains($0.word) }
        }

        let usual = isLocked ? "inTheNext" : entry.field.kind == "date" ? "inTheLast" : ""
        let picked = entered[FindKeys.row(index, "op")]
        guard let comparison = comparisons.first(where: { $0.word == picked }) ?? comparisons.first(where: { $0.word == usual }) ?? comparisons.first else { return nil }

        return FindRow(entry: entry, comparison: comparison, comparisons: comparisons, isLocked: isLocked)
    }

    func usesInput(_ entered: [String: String]) -> Bool {
        find == nil || !input(in: entered).isEmpty
    }

    private func input(in entered: [String: String]) -> String {
        (entered[FindKeys.input] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let limits = 1...9999

    func limit(in entered: [String: String]) -> Int {
        let typed = Int(entered[FindKeys.limit] ?? "") ?? 5
        return min(max(typed, Self.limits.lowerBound), Self.limits.upperBound)
    }

    // What the limit field may show. It has to be what gets written, so a 0 or a letter never stays on screen and a number past the end becomes the last one.
    static func tidyLimit(_ typed: String) -> String {
        let digits = String(typed.filter { ("0"..."9").contains($0) }.drop { $0 == "0" })
        guard !digits.isEmpty else { return "" }
        return String(min(Int(digits) ?? limits.upperBound, limits.upperBound))
    }

    func order(in entered: [String: String]) -> String? {
        guard let sort = entered[FindKeys.sort], let orders = orders[sort] else { return nil }
        return orders.first { $0 == entered[FindKeys.order] } ?? orders.first
    }
}

nonisolated extension FindRow {
    // The menu choice a row is on. A menu that was never touched shows its first one. The menu and the code both ask here, so they can't say different things. Nil means the name is typed instead.
    func choice(_ picked: String, kind: String) -> String? {
        guard kind != "other", let options = field.choices ?? field.suggestions else { return nil }
        return options.contains(picked) ? picked : options.first
    }

    func unit(_ picked: String?) -> String? {
        guard let units = comparison.units, !units.isEmpty else { return nil }
        if let picked, units.contains(picked) { return picked }

        // What Shortcuts starts on, or the largest unit when the menu stops short of it.
        let usual = field.kind == "size" ? "MB" : field.kind == "duration" ? "minutes" : "days"
        return units.contains(usual) ? usual : units.last
    }
}

// ===================================
// WRITING
// ===================================

nonisolated extension CatalogFind {
    func statement(with entered: [String: String], takenNames: [String] = []) -> (text: String, placeholders: Int) {
        var placeholders = 0
        let narrows = usesInput(entered)
        let sort = entered[FindKeys.sort] ?? ""

        var written: [String: String] = [:]
        if narrows {
            let typed = input(in: entered)
            // Filter Files has to have a list, and what's shared into the shortcut is the usual one.
            if typed.isEmpty { placeholders += 1 }
            written["input"] = typed.isEmpty ? "ShortcutInput" : Self.reference(typed, takenNames)
        }
        if !sort.isEmpty {
            written["sort"] = Self.quote(sort)
            if let order = order(in: entered) { written["order"] = Self.quote(order) }
        }
        if entered[FindKeys.limited] == "true" {
            written["limit"] = String(limit(in: entered))
        }

        // Arguments are positional, so skipped ones are nil and the trailing ones are left out.
        var arguments = (narrows ? filterArguments : findArguments ?? []).map { written[$0] ?? "nil" }
        while arguments.last == "nil" { arguments.removeLast() }

        var text = "\(narrows ? filter : find ?? filter)(" + arguments.joined(separator: ", ") + ")"

        var comparisons = (0..<rowCount(in: entered)).compactMap { index in
            row(index, in: entered).map { comparison($0, index, entered, takenNames, &placeholders) }
        }
        let any = entered[FindKeys.join] == "||"

        if required != nil, any, comparisons.count > 2 {
            // The first row applies to everything, so only the rows after it can be a choice.
            let first = comparisons.removeFirst()
            text += " where \(first) && (" + comparisons.joined(separator: " || ") + ")"
        } else if !comparisons.isEmpty {
            text += " where " + comparisons.joined(separator: any && required == nil ? " || " : " && ")
        }

        return (text, placeholders)
    }

    private func comparison(_ row: FindRow, _ index: Int, _ entered: [String: String], _ takenNames: [String], _ placeholders: inout Int) -> String {
        let start = "\(Self.quote(row.field.name)) \(row.comparison.word)"

        if row.field.kind == "bool" {
            return "\(start) \(row.entry.isNegated ? "false" : "true")"
        }

        var parts = [start]
        for (part, kindPart) in [("v", "kind"), ("v2", "kind2")].prefix(row.comparison.values ?? 0) {
            let kind = entered[FindKeys.row(index, kindPart)] ?? ""
            parts.append(value(row, entered[FindKeys.row(index, row.place(of: part, kind: kind))] ?? "", kind: kind, takenNames, &placeholders))
        }
        if let unit = row.unit(entered[FindKeys.row(index, "unit")]) { parts.append(unit) }

        return parts.joined(separator: " ")
    }

    private func value(_ row: FindRow, _ typed: String, kind: String, _ takenNames: [String], _ placeholders: inout Int) -> String {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)

        if row.comparison.isPeriod { return Self.digits(trimmed) ?? "7" }
        if kind == "variable", row.takesVariable { return Self.reference(trimmed, takenNames) }

        switch row.field.kind {
        case "size", "duration", "number":
            if let number = Self.digits(trimmed) { return number }
            placeholders += 1
            return "1"
        case "rate":
            if let rate = Double(trimmed), rate >= 0 { return trimmed }
            placeholders += 1
            return "30"
        case "date":
            // Through the same reading as the picker, so the code has the date that's on screen.
            return Self.quote(FindDates.text(from: FindDates.date(from: trimmed)))
        case "clock":
            return Self.quote(trimmed.isEmpty ? FindDates.noon : trimmed)
        case "choice", "link", "sender":
            return Self.quote(row.choice(trimmed, kind: kind) ?? trimmed)
        default:
            if trimmed.isEmpty { placeholders += 1 }
            return Self.quote(typed)
        }
    }

    // ===================================
    // BLOCKING
    // ===================================

    func blockReason(with entered: [String: String]) -> String? {
        (0..<rowCount(in: entered)).lazy.compactMap { blockReason(at: $0, in: entered) }.first
    }

    func blockReason(at index: Int, in entered: [String: String]) -> String? {
        row(index, in: entered).flatMap { blockReason($0, index, entered) }
    }

    private func blockReason(_ row: FindRow, _ index: Int, _ entered: [String: String]) -> String? {
        guard row.field.kind != "bool", !row.comparison.isPeriod else { return nil }

        for (part, kindPart) in [("v", "kind"), ("v2", "kind2")].prefix(row.comparison.values ?? 0) {
            let kind = entered[FindKeys.row(index, kindPart)] ?? ""
            let typed = (entered[FindKeys.row(index, row.place(of: part, kind: kind))] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            if kind == "variable", row.takesVariable {
                if typed.isEmpty { return "Pick a variable for \(row.field.name), or switch it back." }
                continue
            }

            switch row.field.kind {
            case "choice", "link":
                let isOnMenu = row.choice(typed, kind: kind) != nil
                if typed.isEmpty, !isOnMenu { return "Type a name for \(row.field.name)." }
                // The compiler reads braces as a variable, which these fields can't take.
                if typed.contains("{") { return "\(row.field.name) can't have { in it." }
                if row.field.name == "Tags", typed.contains(where: \.isWhitespace) { return "A tag can't have spaces in it." }
            case "sender":
                if !Self.isHandle(typed) { return "Sender needs a phone number or an email address." }
            default:
                break
            }
        }

        return nil
    }

    // The same test the compiler makes.
    static func isHandle(_ text: String) -> Bool {
        text.range(of: #"^([^\s@]+@[^\s@]+|[+*#\s\d().\-]*\d[+*#\s\d().\-]*)$"#, options: .regularExpression) != nil
    }

    // ===================================
    // PIECES
    // ===================================

    private static func quote(_ text: String) -> String {
        "\"" + CatalogParam.escaped(text) + "\""
    }

    private static func digits(_ text: String) -> String? {
        guard !text.isEmpty, text.allSatisfy({ ("0"..."9").contains($0) }), let number = Int(text) else { return nil }
        return String(number)
    }

    // Mutable variables need the @, so a typed name that matches one gets it.
    private static func reference(_ raw: String, _ takenNames: [String]) -> String {
        guard let first = raw.first, first.isLetter || first == "_" else { return raw }
        return takenNames.contains("@" + raw) ? "@" + raw : raw
    }
}

nonisolated extension FindRow {
    // Shortcuts takes a variable for text and dates. Its menus, numbers and names have to be typed.
    var takesVariable: Bool {
        !comparison.isPeriod && ["text", "date", "clock"].contains(field.kind)
    }

    // Where a value is kept: the variable's own place when that's what the row is switched to.
    func place(of part: String, kind: String) -> String {
        kind == "variable" && takesVariable ? part + ".variable" : part
    }
}

// ===================================
// DATES
// ===================================

nonisolated enum FindDates {
    static let noon = "12:00 PM"

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        return formatter
    }

    static var today: String { text(from: Calendar.current.startOfDay(for: Date())) }

    static func date(from text: String) -> Date {
        formatter("yyyy-MM-dd HH:mm").date(from: text) ?? formatter("yyyy-MM-dd").date(from: text) ?? Calendar.current.startOfDay(for: Date())
    }

    // Midnight is what a date without a time means, so it's left out.
    static func text(from date: Date) -> String {
        let full = formatter("yyyy-MM-dd HH:mm").string(from: date)
        return full.hasSuffix(" 00:00") ? String(full.dropLast(6)) : full
    }
}
