// ===================================
// Catalog Forms
// v0.0.1 BUILD 2026-12-25 09:12
// The parts of the compiler's catalog that describe forms: every automation trigger with its menus, and the filter of every Find action. The words all come from the compiler, so a menu can't offer something it won't accept.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// TRIGGERS
// ===================================

nonisolated struct CatalogOption: Codable, Hashable, Identifiable {
    // What the code says, and what the menu says.
    let value: String
    let title: String

    var id: String { value }
}

nonisolated struct CatalogTriggerField: Codable, Hashable, Identifiable {
    let key: String
    let title: String
    let kind: String
    let keyword: String?
    let options: [CatalogOption]?
    let defaultValue: String?
    let quoted: Bool?
    let phones: Bool?
    let prompt: String?
    let note: String?
    let narrows: Bool?

    enum CodingKeys: String, CodingKey {
        case key, title, kind, keyword, options, quoted, phones, prompt, note, narrows
        case defaultValue = "default"
    }

    var id: String { key }
}

nonisolated struct CatalogTrigger: Codable, Hashable, Identifiable {
    let id: String
    // The word after #trigger, and what always follows it.
    let trigger: String
    let fixed: String?
    let title: String
    let category: String
    let example: String
    let summary: String
    let fields: [CatalogTriggerField]
    // What the person has to pick or turn on themselves.
    let note: String?
    let unavailable: Bool?

    var isUnavailable: Bool { unavailable ?? false }

    func matches(_ query: String) -> Bool {
        [title, trigger, category, summary].contains { $0.lowercased().contains(query) }
            || ["automation", "trigger"].contains { $0.hasPrefix(query) }
    }
}

nonisolated struct CatalogSchedule: Codable, Hashable {
    var offsets: [CatalogOption] = []
    var units: [CatalogOption] = []
    var weekdays: [CatalogOption] = []
    var months: [CatalogOption] = []
    var positions: [CatalogOption] = []
    var dayKinds: [CatalogOption] = []
}

// Apple's own apps, which code can name in one word.
nonisolated struct CatalogApp: Codable, Hashable, Identifiable {
    let name: String
    let title: String
    let bundleID: String

    var id: String { name }
}

// ===================================
// FIND
// ===================================

nonisolated struct FindComparison: Codable, Hashable, Identifiable {
    let word: String
    let title: String
    let values: Int?
    let units: [String]?
    // The value is a number of units (3 weeks) instead of a value of the field's own kind.
    let period: Bool?

    var id: String { word }
    var isPeriod: Bool { period ?? false }
}

nonisolated struct FindField: Codable, Hashable, Identifiable {
    let name: String
    let negated: String?
    let kind: String
    let comparisons: [FindComparison]
    let choices: [String]?
    let suggestions: [String]?
    let prompt: String?
    let note: String?

    var id: String { name }
}

nonisolated struct CatalogFind: Codable, Hashable {
    // The call for searching everything, nil when there is only one for narrowing down a list.
    let find: String?
    let filter: String
    let findArguments: [String]?
    let filterArguments: [String]
    // The field every filter starts with, and the comparisons it can use there.
    let required: String?
    let firstWords: [String]?
    // The field a new row begins on.
    let start: String
    let fields: [FindField]
    let orders: [String: [String]]
    let sources: [String]
}
