 // ===================================
// Action Catalog
// v0.0.12 BUILD 2026-12-16 18:15
// Loads the list of every Cherri action from the embedded compiler, gives each a readable name, and turns an action into starter code to insert.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Cherri

// ===================================
// MODELS
// ===================================

nonisolated struct CatalogParam: Codable, Hashable {
    let name: String
    let type: String
    let values: [String]?
    let optional: Bool?
    let literal: Bool?
    let repeats: Bool?
    let qty: Bool?
    let defaultValue: String?

    enum CodingKeys: String, CodingKey {
        case name, type, values, optional, literal, repeats, qty
        case defaultValue = "default"
    }

    var isOptional: Bool { optional ?? false }
}

nonisolated struct CatalogAction: Codable, Identifiable, Hashable {
    let name: String
    // The identifier a shortcut file stores for this action (is.workflow.actions.gettext). Nil for the app's hand-made entries.
    let identifier: String?
    let title: String?
    let description: String?
    let warning: String?
    let category: String
    let subcategory: String?
    let params: [CatalogParam]
    let returns: String?
    let macOnly: Bool?
    let nonMacOnly: Bool?
    let minVersion: Double?
    let maxVersion: Double?

    var id: String { name }

    // Ask LLM and its cloud twin stopped compiling when iOS 27 renamed the cloud models, and the compiler now writes for iOS 27 unless told otherwise. Offering them just hands people an error, so the picker leaves them out. The Use Model actions replace them.
    // Use Model stands for four actions, so its own text names the choice instead of describing only the cloud one.
    var shownDescription: String? {
        name == ModelActions.primary ? ModelActions.summary : description
    }

    var isRetired: Bool {
        guard let maxVersion, maxVersion > 0 else { return false }
        return maxVersion < ActionCatalog.targetVersion
    }

    // An action its app is retiring but that still works, like Scriptable's two older Run actions. The compiler starts its warning with "Deprecated", and the list shows it in red so nobody picks it by mistake.
    var isDeprecated: Bool {
        warning?.hasPrefix("Deprecated") == true
    }
}

nonisolated struct CatalogCategory: Codable, Hashable, Identifiable {
    let id: String
    let title: String
}

nonisolated struct ActionCatalog: Codable {
    // The iOS version the compiler writes for when a shortcut doesn't say (iosVersion in the compiler's shortcut.go). Keep the two in step.
    static let targetVersion = 27.0

    let compilerVersion: String
    let categories: [CatalogCategory]
    let actions: [CatalogAction]
}

// ===================================
// LOADING
// ===================================

extension ActionCatalog {
    // The first call makes the compiler load all of its actions, so call this off the main thread.
    nonisolated static func load() throws -> ActionCatalog {
        var error: NSError?
        let json = CherriActionCatalog(&error)
        if let error {
            throw error
        }

        return try JSONDecoder().decode(ActionCatalog.self, from: Data(json.utf8))
    }
}

// ===================================
// SEARCH AND INSERTION
// ===================================

extension CatalogAction {
    func matches(_ query: String) -> Bool {
        name.lowercased().contains(query)
            || displayName.lowercased().contains(query)
            || (ActionVariants.variant(for: name)?.alternate.lowercased().contains(query) ?? false)
            || (name == ModelActions.primary && ModelActions.searchTerms.contains { $0.contains(query) })
            || VariableActions.aliases(for: name).contains { $0.contains(query) }
            || ControlFlowActions.aliases(for: name).contains { $0.contains(query) }
            || (title ?? "").lowercased().contains(query)
            || (description ?? "").lowercased().contains(query)
    }

    // Cherri's own doc comments mislabel two actions (copy-paste slips upstream: Take Video is titled "Take Photo", Play Later is titled "Play Next"), and one is out of date (Apple renamed Show Result to Show Content), so they're corrected here. If Cherri fixes them, these just say the same thing. Search still finds the old name, because it also reads the documented title.
    private nonisolated static let titleFixes: [String: String] = [
        "takeVideo": "Take Video",
        "playLater": "Play Later",
        "show": "Show Content",
        ModelActions.primary: ModelActions.title,
    ]

    // The documented title when Cherri has one, otherwise the call name split into words. Not Apple's official name, just readable.
    nonisolated var displayName: String {
        if let fix = Self.titleFixes[name] {
            return fix
        }

        if let title, !title.isEmpty {
            return title
        }

        return name.spacedFromCamelCase
    }

    // Starter code with every required argument filled by a placeholder of the right kind. Optional ones are left out.
    var insertionText: String {
        // Set Variable and Add to Variable are syntax, so their starter code is a statement, not a call.
        if let statement = variableStatement(with: [:], takenNames: []) {
            return statement.text
        }

        // Repeat and Repeat with Each are blocks, so their starter code is a whole block.
        if let statement = controlFlowStatement(with: [:], takenNames: []) {
            return statement.text
        }

        let required = params.filter { !$0.isOptional }
        if required.isEmpty {
            return "\(name)()"
        }

        return "\(name)(" + required.map(\.placeholder).joined(separator: ", ") + ")"
    }
}

extension CatalogParam {
    var placeholder: String {
        if let first = values?.first {
            return "\"\(first)\""
        }

        switch type {
        case "number", "float":
            return "0"
        case "bool":
            return "true"
        case "dictionary":
            return "{}"
        case "array":
            return "[]"
        case "rawtext":
            return "''"
        default:
            return "\"\""
        }
    }
}

// ===================================
// CAMEL CASE SPLITTING
// ===================================

extension String {
    // "getBatteryLevel" becomes "Get Battery Level" and "getURL" becomes "Get URL".
    nonisolated var spacedFromCamelCase: String {
        let chars = Array(self)
        var result = ""

        for (index, char) in chars.enumerated() {
            if index > 0 && char.isUppercase {
                let previous = chars[index - 1]
                let nextIsLower = index + 1 < chars.count && chars[index + 1].isLowercase

                if previous.isLowercase || previous.isNumber || (previous.isUppercase && nextIsLower) {
                    result.append(" ")
                }
            }
            result.append(char)
        }

        return result.prefix(1).uppercased() + result.dropFirst()
    }
}
