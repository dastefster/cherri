// ===================================
// Log Condition
// v0.0.1 BUILD 2026-12-18 22:30
// The eight comparisons Log If offers, and the one function that decides whether a value passes one of them.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents

// ===================================
// CONDITION
// ===================================

// The case names and raw values are saved inside every shortcut that picks a condition, so they never change once this ships. Adding a new condition later is safe; renaming or removing one is not.
nonisolated enum LogCondition: String, Codable, CaseIterable, Sendable, AppEnum {
    case isEqual = "is"
    case isNot = "isNot"
    case contains
    case doesNotContain
    case beginsWith
    case endsWith
    case hasAnyValue
    case doesNotHaveAnyValue

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Condition")

    static let caseDisplayRepresentations: [LogCondition: DisplayRepresentation] = [
        .isEqual: DisplayRepresentation(title: "is"),
        .isNot: DisplayRepresentation(title: "is not"),
        .contains: DisplayRepresentation(title: "contains"),
        .doesNotContain: DisplayRepresentation(title: "does not contain"),
        .beginsWith: DisplayRepresentation(title: "begins with"),
        .endsWith: DisplayRepresentation(title: "ends with"),
        .hasAnyValue: DisplayRepresentation(title: "has any value"),
        .doesNotHaveAnyValue: DisplayRepresentation(title: "does not have any value")
    ]

    // ===================================
    // MATCH
    // ===================================

    // Missing input reads as empty text, so "is not" and "does not contain" pass on it the way they would in Shortcuts' own If. Case sensitivity only matters to the four text comparisons, and an empty comparison value matches everything for contains, begins with and ends with, like an empty string does in code.
    func matches(input: String?, comparison: String?, caseSensitive: Bool) -> Bool {
        let text = input ?? ""
        let other = comparison ?? ""

        var options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]

        switch self {
        case .hasAnyValue:
            return !text.isEmpty
        case .doesNotHaveAnyValue:
            return text.isEmpty
        case .isEqual:
            return text.compare(other, options: options) == .orderedSame
        case .isNot:
            return text.compare(other, options: options) != .orderedSame
        case .contains:
            return other.isEmpty || text.range(of: other, options: options) != nil
        case .doesNotContain:
            return !other.isEmpty && text.range(of: other, options: options) == nil
        case .beginsWith:
            options.insert(.anchored)
            return other.isEmpty || text.range(of: other, options: options) != nil
        case .endsWith:
            options.formUnion([.anchored, .backwards])
            return other.isEmpty || text.range(of: other, options: options) != nil
        }
    }
}
