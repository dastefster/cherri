// ===================================
// Trigger Line
// v0.0.2 BUILD 2027-01-01 01:50
// Writes the #trigger line from what a trigger's form collected, says why one can't be added yet, and works out where in the code it goes.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// KEYS
// ===================================

// Where the Time of Day form keeps its answers. Every other trigger uses its fields' own keys.
nonisolated enum ScheduleKeys {
    static let event = "time.event"
    static let clock = "time.clock"
    static let offset = "time.offset"
    static let unit = "time.unit"
    static let every = "time.every"
    static let weekdays = "time.weekdays"
    static let monthDays = "time.days"
    static let months = "time.months"
    // Set when the "On the..." menus are used, like the third Thursday.
    static let positioned = "time.positioned"
    static let position = "time.position"
    static let dayKind = "time.dayKind"
}

// ===================================
// LINE
// ===================================

nonisolated extension CatalogTrigger {
    func line(with entered: [String: String]) -> String {
        let parts = [fixed ?? ""] + fields.map { $0.text(with: entered) }

        return (["#trigger", trigger] + parts.filter { !$0.isEmpty }).joined(separator: " ")
    }

    // Anything the compiler would turn away is caught here, with the reason in plain words.
    func blockReason(with entered: [String: String]) -> String? {
        if isUnavailable { return note }

        for field in fields {
            if let reason = field.blockReason(with: entered) { return reason }
        }

        let filled = fields.filter { !$0.text(with: entered).isEmpty }
        if let narrow = filled.first(where: { $0.narrows == true }), !filled.contains(where: { $0.narrows != true }) {
            let others = fields.filter { $0.narrows != true }.map { $0.title.lowercased().replacingOccurrences(of: " contains", with: "") }
            return "\(narrow.title) only narrows down the others, so fill in the \(others.joined(separator: " or ")) too."
        }

        return nil
    }
}

nonisolated extension CatalogTriggerField {
    // Lists are kept one item per line. Menu items are always written in the menu's order, however they were tapped.
    func items(in entered: [String: String]) -> [String] {
        let typed = CatalogParam.listItems(from: entered[key] ?? "")
        guard kind == "choices", let options else { return typed }

        return options.map(\.value).filter { typed.contains($0) }
    }

    func text(with entered: [String: String]) -> String {
        let value = (entered[key] ?? defaultValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        switch kind {
        case "toggle":
            return entered[key] == "true" ? keyword ?? "" : ""
        case "choice", "percent":
            return value
        case "choices":
            let words = items(in: entered).map { quoted == true ? Self.quote($0) : $0 }
            return written(words)
        case "lines":
            // Names only have their quotes escaped, because the compiler reads a backslash in one as itself.
            return written(items(in: entered).map { "\"" + $0.replacingOccurrences(of: "\"", with: "\\\"") + "\"" })
        case "apps", "addresses":
            return written(items(in: entered).map(Self.quote))
        case "text", "address":
            return value.isEmpty ? "" : written([Self.quote(value)])
        case "timeRange":
            guard entered[key] == "true" else { return "" }
            return "\(entered[key + ".from"] ?? TriggerClock.rangeStart) to \(entered[key + ".to"] ?? TriggerClock.rangeEnd)"
        case "schedule":
            return ScheduleText.line(with: entered)
        default:
            return ""
        }
    }

    func blockReason(with entered: [String: String]) -> String? {
        switch kind {
        case "address", "addresses":
            let wrong = items(in: entered).first { !Self.isAddress($0, phones: phones == true) }
            return wrong.map { "\"\($0)\" isn't \(phones == true ? "a phone number or email address" : "an email address")." }
        case "schedule":
            return ScheduleText.blockReason(with: entered)
        default:
            return nil
        }
    }

    private func written(_ words: [String]) -> String {
        guard !words.isEmpty else { return "" }
        return ([keyword ?? ""].filter { !$0.isEmpty } + [words.joined(separator: ", ")]).joined(separator: " ")
    }

    private static func quote(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // Could this be an address at all? The same light test the compiler makes, and no more: nothing here knows whether the address exists or belongs to a contact. Shortcuts settles that when the automation runs.
    static func isAddress(_ text: String, phones: Bool) -> Bool {
        if text.contains("@") { return !text.contains(where: \.isWhitespace) }
        return phones && text.filter { ("0"..."9").contains($0) }.count >= 3
    }
}

// ===================================
// TIME OF DAY
// ===================================

nonisolated enum TriggerClock {
    static let start = "8:00 AM"
    static let rangeStart = "9:00 AM"
    static let rangeEnd = "5:00 PM"

    // A fixed locale, because code is always written "6:30 PM" however the phone shows its clock.
    private static func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        return formatter
    }

    static func date(from text: String) -> Date {
        formatter().date(from: text) ?? Date()
    }

    static func text(from date: Date) -> String {
        formatter().string(from: date)
    }
}

nonisolated enum ScheduleText {
    static func interval(in entered: [String: String]) -> Int {
        max(1, Int(entered[ScheduleKeys.every] ?? "") ?? 1)
    }

    static func unit(in entered: [String: String]) -> String {
        entered[ScheduleKeys.unit] ?? "day"
    }

    static func line(with entered: [String: String]) -> String {
        let event = entered[ScheduleKeys.event] ?? ""
        var words: [String] = []

        if event.isEmpty {
            words.append(entered[ScheduleKeys.clock] ?? TriggerClock.start)
        } else {
            words.append(event)
            if let offset = entered[ScheduleKeys.offset], !offset.isEmpty { words.append(offset) }
        }

        let unit = unit(in: entered)
        let every = interval(in: entered)
        words.append(every == 1 ? "every \(unit)" : "every \(every) \(unit)s")

        switch unit {
        case "week":
            words.append("on " + list(ScheduleKeys.weekdays, entered))
        case "month":
            words.append("on " + (isPositioned(entered) ? position(entered) : list(ScheduleKeys.monthDays, entered)))
        case "year":
            words.append("in " + list(ScheduleKeys.months, entered))
            if isPositioned(entered) { words.append("on " + position(entered)) }
        default:
            break
        }

        return words.joined(separator: " ")
    }

    static func blockReason(with entered: [String: String]) -> String? {
        switch unit(in: entered) {
        case "week" where list(ScheduleKeys.weekdays, entered).isEmpty:
            return "Pick at least one day of the week."
        case "month" where !isPositioned(entered) && list(ScheduleKeys.monthDays, entered).isEmpty:
            return "Pick at least one day of the month."
        case "year" where list(ScheduleKeys.months, entered).isEmpty:
            return "Pick at least one month."
        default:
            return nil
        }
    }

    static func isPositioned(_ entered: [String: String]) -> Bool {
        entered[ScheduleKeys.positioned] == "true"
    }

    private static func position(_ entered: [String: String]) -> String {
        "\(entered[ScheduleKeys.position] ?? "first") \(entered[ScheduleKeys.dayKind] ?? "day")"
    }

    private static func list(_ key: String, _ entered: [String: String]) -> String {
        CatalogParam.listItems(from: entered[key] ?? "").joined(separator: ", ")
    }
}

// ===================================
// PLACEMENT
// ===================================

// Triggers go together at the top of the code, under the lines that set the shortcut up, wherever the cursor is.
nonisolated enum TriggerPlacement {
    private static let setupLines = ["#define", "#include", "#import", "#question", "#trigger"]

    // What's left of a line once its comments are taken out, and whether the next line starts inside one.
    private static func code(on line: String, startsInComment: Bool) -> (text: String, endsInComment: Bool) {
        // A name is free text, so // and /* can be part of it. The compiler reads it the same way.
        if !startsInComment, line.hasPrefix("#define name ") {
            return (line.trimmingCharacters(in: .whitespacesAndNewlines), false)
        }

        let characters = Array(line)
        var text = ""
        var insideComment = startsInComment
        var insideQuotes = false
        var index = 0

        while index < characters.count {
            let pair = String(characters[index..<min(index + 2, characters.count)])

            if insideComment {
                if pair == "*/" { insideComment = false }
                index += pair == "*/" ? 2 : 1
            } else if insideQuotes {
                // A \" doesn't end the text.
                insideQuotes = characters[index] != "\""
                text += characters[index] == "\\" ? pair : String(characters[index])
                index += characters[index] == "\\" ? 2 : 1
            } else if pair == "//" {
                break
            } else if pair == "/*" {
                insideComment = true
                index += 2
            } else {
                insideQuotes = characters[index] == "\""
                text.append(characters[index])
                index += 1
            }
        }

        return (text.trimmingCharacters(in: .whitespacesAndNewlines), insideComment)
    }

    // Where the line goes, in the units the text view counts, and the text to put there.
    static func place(_ line: String, in source: String) -> (location: Int, text: String) {
        let lines = source.components(separatedBy: "\n")
        var offset = 0
        var insideComment = false
        var commented = false
        var headerEnd: Int?
        var setup: (end: Int, index: Int)?
        // A setup line whose comment runs on ends where the comment does. A trigger put any earlier would be commented out.
        var setupRunsOn = false

        scan: for (index, raw) in lines.enumerated() {
            let startsInComment = insideComment
            let (text, endsInComment) = code(on: raw, startsInComment: startsInComment)
            let end = offset + raw.utf16.count + (index < lines.count - 1 ? 1 : 0)
            insideComment = endsInComment

            if setupLines.contains(where: { text.hasPrefix($0) }) {
                setup = (end, index)
                setupRunsOn = endsInComment
            } else if !text.isEmpty {
                break scan
            } else if setupRunsOn {
                setup = (end, index)
                setupRunsOn = endsInComment
            } else if startsInComment || !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                commented = true
            } else if commented, headerEnd == nil {
                headerEnd = offset
            }

            offset = end
        }

        if let setup {
            let isLastLine = setup.index == lines.count - 1
            let next = isLastLine ? "" : lines[setup.index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
            // A blank line keeps the triggers apart from the code under them.
            return (setup.end, (isLastLine ? "\n" : "") + line + "\n" + (next.isEmpty ? "" : "\n"))
        }

        // A comment at the very top belongs to the whole file, so it stays first.
        if let headerEnd {
            return (headerEnd, "\n" + line + "\n")
        }

        let first = lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (0, line + "\n" + (first.isEmpty ? "" : "\n"))
    }
}
