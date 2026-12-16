// ===================================
// Control Flow Actions
// v0.0.4 BUILD 2026-12-16 16:40
// If, Repeat, Repeat with Each and Choose from Menu for the action picker. In Cherri these are blocks (if @x == 5 { }, repeat i for 3 { }, for item in @items { } and menu "Pick one" { item "One": }), not actions you call, so the compiler's catalog does not list them. These hand-made entries sit in their own Control Flow section, open a form like any other action, and write the whole block with the cursor left inside the braces.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// ENTRIES
// ===================================

nonisolated enum ControlFlowActions {
    static let categoryID = "controlFlow"
    static let ifName = "ifBlock"
    static let repeatName = "repeatTimes"
    static let forEachName = "forEach"
    static let menuName = "menuBlock"

    static let category = CatalogCategory(id: categoryID, title: "Control Flow")

    // Marks where the cursor goes once a block is inserted. A private-use character, so it can never be mistaken for code.
    static let cursorMarker = "\u{E000}"

    // The If form is its own builder, so these only describe the pieces for the help sheet.
    private static let ifParameters = [
        CatalogParam(name: "variable", type: "variable", values: nil, optional: false, literal: nil, repeats: nil, qty: nil, defaultValue: nil),
        CatalogParam(name: "condition", type: "text", values: nil, optional: false, literal: nil, repeats: nil, qty: nil, defaultValue: nil),
        CatalogParam(name: "value", type: "text, number or variable", values: nil, optional: true, literal: nil, repeats: nil, qty: nil, defaultValue: nil)
    ]

    private static let repeatParameters = [
        CatalogParam(name: "times", type: "variable", values: nil, optional: false, literal: nil, repeats: nil, qty: nil, defaultValue: nil),
        CatalogParam(name: "counter", type: "text", values: nil, optional: true, literal: nil, repeats: nil, qty: nil, defaultValue: nil)
    ]

    private static let forEachParameters = [
        CatalogParam(name: "listVariable", type: "variable", values: nil, optional: false, literal: nil, repeats: nil, qty: nil, defaultValue: nil),
        CatalogParam(name: "itemName", type: "text", values: nil, optional: true, literal: nil, repeats: nil, qty: nil, defaultValue: nil)
    ]

    private static let menuParameters = [
        CatalogParam(name: "prompt", type: "text", values: nil, optional: true, literal: nil, repeats: nil, qty: nil, defaultValue: nil),
        CatalogParam(name: "items", type: "text", values: nil, optional: false, literal: nil, repeats: nil, qty: nil, defaultValue: nil)
    ]

    static let actions: [CatalogAction] = [
        CatalogAction(
            name: ifName,
            identifier: "is.workflow.actions.conditional",
            title: "If",
            description: "Runs the actions inside it only when a condition is true, can check another condition when it is not (Otherwise If, iOS 27), and can run others when none are. Written as if @x == 5 { } else if @x == 6 { } else { }.",
            warning: nil,
            category: categoryID,
            subcategory: nil,
            params: ifParameters,
            returns: nil,
            macOnly: nil,
            nonMacOnly: nil,
            minVersion: nil,
            maxVersion: nil
        ),
        CatalogAction(
            name: repeatName,
            identifier: "is.workflow.actions.repeat.count",
            title: "Repeat",
            description: "Runs the actions inside it again and again, a set number of times. The counter holds which time it is: 1, then 2, then 3. Written as repeat i for 3 { }.",
            warning: nil,
            category: categoryID,
            subcategory: nil,
            params: repeatParameters,
            returns: nil,
            macOnly: nil,
            nonMacOnly: nil,
            minVersion: nil,
            maxVersion: nil
        ),
        CatalogAction(
            name: forEachName,
            identifier: "is.workflow.actions.repeat.each",
            title: "Repeat with Each",
            description: "Runs the actions inside it once for every item in a list. The item name holds the current one. Written as for item in @items { }.",
            warning: nil,
            category: categoryID,
            subcategory: nil,
            params: forEachParameters,
            returns: nil,
            macOnly: nil,
            nonMacOnly: nil,
            minVersion: nil,
            maxVersion: nil
        ),
        CatalogAction(
            name: menuName,
            identifier: "is.workflow.actions.choosefrommenu",
            title: "Choose from Menu",
            description: "Shows a menu and runs only the actions under the item that was picked. Each item has its own block. Written as menu \"Pick one\" { item \"One\": }.",
            warning: nil,
            category: categoryID,
            subcategory: nil,
            params: menuParameters,
            returns: nil,
            macOnly: nil,
            nonMacOnly: nil,
            minVersion: nil,
            maxVersion: nil
        )
    ]

    static func contains(_ name: String) -> Bool {
        name == ifName || name == repeatName || name == forEachName || name == menuName
    }

    static func syntax(for name: String) -> String? {
        switch name {
        case ifName:
            return "if @x == 5 { } else if @x == 6 { } else { }"
        case repeatName:
            return "repeat i for 3 { }"
        case forEachName:
            return "for item in @items { }"
        case menuName:
            return "menu \"Pick one\" { item \"One\": }"
        default:
            return nil
        }
    }

    // Words people know these by from the Shortcuts app, so a search finds them.
    static func aliases(for name: String) -> [String] {
        switch name {
        case ifName:
            return ["if", "then", "else", "else if", "elseif", "otherwise", "otherwise if", "condition", "conditional", "when"]
        case repeatName:
            return ["repeat", "loop", "times", "count", "again", "for"]
        case forEachName:
            return ["repeat with each", "for each", "foreach", "each", "loop", "list", "items"]
        case menuName:
            return ["menu", "choose", "choose from menu", "options", "pick", "select", "choice", "buttons"]
        default:
            return []
        }
    }

    // The field hints the form shows, because the generic ones say "Variable" for a slot that also takes a plain number.
    static func prompt(for param: String) -> String? {
        switch param {
        case "times":
            return "Number or variable, like 5 or @count"
        case "listVariable":
            return "A list, like @items"
        case "counter":
            return "Optional, like i"
        case "itemName":
            return "Optional, like item"
        default:
            return nil
        }
    }
}

// ===================================
// CATALOG
// ===================================

extension ActionCatalog {
    // Goes in before the Variables section is added, so Variables stays first and Control Flow follows it.
    nonisolated func addingControlFlowActions() -> ActionCatalog {
        ActionCatalog(
            compilerVersion: compilerVersion,
            categories: [ControlFlowActions.category] + categories,
            actions: ControlFlowActions.actions + actions
        )
    }
}

// ===================================
// STATEMENT
// ===================================

extension CatalogAction {
    var isControlFlowAction: Bool {
        ControlFlowActions.contains(name)
    }

    // Writes the whole block from what the form collected, with the cursor marker on the empty line inside the braces (or in the first menu item). Empty required slots get a placeholder the person can edit in the code, like every other action.
    func controlFlowStatement(with entered: [String: String], takenNames: [String]) -> (text: String, placeholders: Int)? {
        guard isControlFlowAction else { return nil }

        var placeholders = 0
        let body = "\n    " + ControlFlowActions.cursorMarker + "\n}"

        switch name {
        case ControlFlowActions.ifName:
            return ifStatement(with: entered, takenNames: takenNames)

        case ControlFlowActions.menuName:
            return menuStatement(with: entered)

        case ControlFlowActions.repeatName:
            let counter = Self.loopVariable(typed: entered["counter"], defaults: ["i", "j", "k"], takenNames: takenNames)

            var times = (entered["times"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if times.isEmpty {
                times = "3"
                placeholders += 1
            } else {
                times = Self.reference(times, takenNames: takenNames)
            }

            return ("repeat \(counter) for \(times) {" + body, placeholders)

        default:
            let item = Self.loopVariable(typed: entered["itemName"], defaults: ["item", "item2", "item3"], takenNames: takenNames)

            var list = (entered["listVariable"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if list.isEmpty {
                list = "@items"
                placeholders += 1
            } else {
                list = Self.reference(list, takenNames: takenNames)
            }

            return ("for \(item) in \(list) {" + body, placeholders)
        }
    }

    // A name the person typed is used as typed (cleaned). Left empty, it takes the first default that no variable or enclosing loop already has, so a loop inside a loop doesn't reuse i by accident.
    private static func loopVariable(typed: String?, defaults: [String], takenNames: [String]) -> String {
        let cleaned = cleanedResultName(typed ?? "")
        if !cleaned.isEmpty { return cleaned }

        let used = Set(takenNames.map { $0.hasPrefix("@") ? String($0.dropFirst()) : $0 })
        return defaults.first { !used.contains($0) } ?? defaults[0]
    }

    // Numbers pass through. A typed name that matches a mutable variable gets its @, since Cherri needs it there.
    private static func reference(_ raw: String, takenNames: [String]) -> String {
        guard let first = raw.first, first.isLetter || first == "_" else { return raw }
        return takenNames.contains("@" + raw) ? "@" + raw : raw
    }
}

// ===================================
// CURSOR MARKER
// ===================================

extension String {
    // The marker is only for the editor. Anything shown to a person has it taken out.
    var withoutCursorMarker: String {
        replacingOccurrences(of: ControlFlowActions.cursorMarker, with: "")
    }
}
