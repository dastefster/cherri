// ===================================
// Menu Builder
// v0.0.2 BUILD 2026-12-25 10:42
// The Choose from Menu form and the Cherri it writes: a prompt, then one row per menu item. In Cherri a menu is a block (menu "Pick one" { item "One": ... }), so the whole block is written with the cursor inside the first item. The other items start empty, ready to be filled the same way.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// STATEMENT
// ===================================

extension CatalogAction {
    var isMenuAction: Bool {
        name == ControlFlowActions.menuName
    }

    // Blank rows are dropped, so a menu with nothing typed gets two example items to edit in the code, like every other empty required slot. A missing prompt is not a gap: Cherri needs one, so it falls back to a plain "Choose".
    func menuStatement(with entered: [String: String]) -> (text: String, placeholders: Int) {
        var placeholders = 0

        var prompt = (entered["menu.prompt"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if prompt.isEmpty {
            prompt = "Choose"
        }

        var titles = CatalogParam.listItems(from: entered["menu.items"] ?? "")
        if titles.isEmpty {
            titles = ["One", "Two"]
            placeholders += 1
        }

        var lines = ["menu \"" + Self.menuEscaped(prompt) + "\" {"]

        for (index, title) in titles.enumerated() {
            lines.append("    item \"" + Self.menuEscaped(title) + "\":")

            // The cursor goes in the first item. The rest stay empty, which Cherri accepts.
            if index == 0 {
                lines.append("        " + ControlFlowActions.cursorMarker)
            }
        }

        lines.append("}")

        return (lines.joined(separator: "\n"), placeholders)
    }

    // Only quotes need escaping. Braces stay as typed, so an item can be named with a variable, like {@name}.
    private static func menuEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\"", with: "\\\"")
    }
}

// ===================================
// BUILDER
// ===================================

struct MenuBuilderSection: View {
    @Binding var values: [String: String]
    let variables: [String]

    var body: some View {
        Section {
            BracedTextField(title: "Prompt", prompt: "Choose", text: binding("menu.prompt"), variables: variables)
                .autocorrectionDisabled()
        } header: {
            Text("Prompt")
        } footer: {
            Text("The question shown above the choices. Left empty it says Choose.")
                .foregroundStyle(Color.helperText)
        }

        Section {
            ItemRowsEditor(text: binding("menu.items"), sentenceCase: true, variables: variables)
                .padding(.vertical, 2)
        } header: {
            Text("Menu items")
        } footer: {
            Text("Each item gets its own empty block for the actions to run when it is picked. The prompt and the titles can hold variables, picked with the arrow beside them.")
                .foregroundStyle(Color.helperText)
        }
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(
            get: { values[key] ?? "" },
            set: { values[key] = $0 }
        )
    }
}
