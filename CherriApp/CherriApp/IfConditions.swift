// ===================================
// If Conditions
// v0.0.2 BUILD 2026-12-16 16:40
// The conditions the If form offers and the Cherri it writes for them. Which conditions apply depends on what the variable holds, the same rules the compiler enforces, so the form can leave out the ones that would not compile.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// OPERATORS
// ===================================

nonisolated struct IfOperator: Identifiable, Hashable {
    // What Cherri writes between the two sides. Has Any Value and Does Not Have Any Value have no operator at all, so they use made-up ids.
    let id: String
    let title: String
    // How many values the condition compares against.
    let values: Int
    // The kinds of variable it works on: text, number or list. Empty means any, and a kind nothing has (date) means it only shows when the kind could not be told.
    let kinds: Set<String>
}

nonisolated enum IfConditions {
    static let hasValueID = "has"
    static let noValueID = "none"

    // In the order Shortcuts lists them.
    static let operators: [IfOperator] = [
        IfOperator(id: "==", title: "Is", values: 1, kinds: []),
        IfOperator(id: "!=", title: "Is Not", values: 1, kinds: []),
        IfOperator(id: "contains", title: "Contains", values: 1, kinds: ["text", "list"]),
        IfOperator(id: "!contains", title: "Does Not Contain", values: 1, kinds: ["text", "list"]),
        IfOperator(id: "beginsWith", title: "Begins With", values: 1, kinds: ["text"]),
        IfOperator(id: "endsWith", title: "Ends With", values: 1, kinds: ["text"]),
        IfOperator(id: ">", title: "Is Greater Than", values: 1, kinds: ["number"]),
        IfOperator(id: ">=", title: "Is Greater Than or Equal To", values: 1, kinds: ["number"]),
        IfOperator(id: "<", title: "Is Less Than", values: 1, kinds: ["number"]),
        IfOperator(id: "<=", title: "Is Less Than or Equal To", values: 1, kinds: ["number"]),
        IfOperator(id: "<>", title: "Is Between", values: 2, kinds: ["number"]),
        IfOperator(id: "isToday", title: "Is Today", values: 0, kinds: ["date"]),
        IfOperator(id: hasValueID, title: "Has Any Value", values: 0, kinds: []),
        IfOperator(id: noValueID, title: "Does Not Have Any Value", values: 0, kinds: [])
    ]

    // A variable of a known kind only gets the conditions that work on it. When the kind can't be told (an action's output, a date), everything is offered, and the compiler has the last word.
    static func available(for kind: String?) -> [IfOperator] {
        guard let kind else { return operators }
        return operators.filter { $0.kinds.isEmpty || $0.kinds.contains(kind) }
    }

    static func op(_ id: String?) -> IfOperator {
        operators.first { $0.id == id } ?? operators[0]
    }

    // The key for a piece of one condition row in the form's dictionary. Branch 0 is the If itself, and the branches after it are its Otherwise Ifs.
    static func key(_ row: Int, _ part: String, branch: Int = 0) -> String {
        branch == 0 ? "if.\(row).\(part)" : "if.b\(branch).\(row).\(part)"
    }

    // How many conditions a branch has, and whether they need all or any to be true.
    static func countKey(_ branch: Int) -> String {
        branch == 0 ? "if.count" : "if.b\(branch).count"
    }

    static func joinKey(_ branch: Int) -> String {
        branch == 0 ? "if.join" : "if.b\(branch).join"
    }

    // How many Otherwise If branches follow the If.
    static let elseIfsKey = "if.elseifs"

    static let parts = ["left", "op", "kind", "v", "v2"]
}

// ===================================
// STATEMENT
// ===================================

extension CatalogAction {
    var isIfAction: Bool {
        name == ControlFlowActions.ifName
    }

    // Writes the whole block. The cursor goes inside the first branch. Otherwise If and Otherwise branches are left empty, since there is nothing to put in them yet.
    func ifStatement(with entered: [String: String], takenNames: [String]) -> (text: String, placeholders: Int) {
        var placeholders = 0

        // The comparisons of one branch, joined by its own All or Any.
        func comparisons(_ branch: Int) -> String {
            let count = max(1, Int(entered[IfConditions.countKey(branch)] ?? "") ?? 1)
            let join = entered[IfConditions.joinKey(branch)] == "||" ? " || " : " && "

            let conditions = (0..<count).map { row in
                condition(branch: branch, row: row, entered: entered, takenNames: takenNames, placeholders: &placeholders)
            }

            return conditions.joined(separator: join)
        }

        let elseIfs = max(0, Int(entered[IfConditions.elseIfsKey] ?? "") ?? 0)

        var text = "if " + comparisons(0) + " {" + "\n    " + ControlFlowActions.cursorMarker + "\n}"
        for branch in 0..<elseIfs {
            text += " else if " + comparisons(branch + 1) + " {\n}"
        }
        if entered["if.else"] == "true" {
            text += " else {\n}"
        }

        return (text, placeholders)
    }

    private func condition(branch: Int, row: Int, entered: [String: String], takenNames: [String], placeholders: inout Int) -> String {
        func value(_ part: String) -> String { (entered[IfConditions.key(row, part, branch: branch)] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

        var left = value("left")
        if left.isEmpty {
            left = "@variable"
            placeholders += 1
        } else if let first = left.first, first.isLetter || first == "_", takenNames.contains("@" + left) {
            // Mutable variables need the @, so a typed name that matches one gets it.
            left = "@" + left
        }

        let op = IfConditions.op(value("op").isEmpty ? nil : value("op"))
        let kind = value("kind")

        switch op.id {
        case IfConditions.hasValueID:
            return left
        case IfConditions.noValueID:
            return "!" + left
        case "isToday":
            return "\(left) isToday"
        case "<>":
            let low = Self.operand(value("v"), kind: "number", takenNames: takenNames, placeholders: &placeholders)
            let high = Self.operand(value("v2"), kind: "number", takenNames: takenNames, placeholders: &placeholders)
            return "\(left) <> \(low) \(high)"
        default:
            // The conditions that only make sense on numbers never write their value as text.
            let usedKind = op.kinds == ["number"] && kind.isEmpty ? "number" : kind
            let operand = Self.operand(value("v"), kind: usedKind, takenNames: takenNames, placeholders: &placeholders)
            return "\(left) \(op.id) \(operand)"
        }
    }

    // How a typed value is written: text in quotes, a number as typed, a variable with the @ it needs.
    private static func operand(_ raw: String, kind: String, takenNames: [String], placeholders: inout Int) -> String {
        if raw.isEmpty {
            placeholders += 1

            switch kind {
            case "number":
                return "0"
            case "variable":
                return "@variable"
            default:
                return "\"\""
            }
        }

        switch kind {
        case "number":
            return raw
        case "variable":
            guard let first = raw.first, first.isLetter || first == "_" else { return raw }
            return takenNames.contains("@" + raw) ? "@" + raw : raw
        default:
            return "\"" + raw.replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
    }
}
