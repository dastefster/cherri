// ===================================
// If Builder
// v0.0.4 BUILD 2026-12-16 16:40
// The If form's own sections: one block per condition (variable, condition, value), an All or Any switch between the first two conditions once there are two or more, Otherwise If branches that each have their own conditions, and a switch for an Otherwise branch. Everything is kept in the action form's dictionary, so the live preview and the Insert button work like they do for every other action.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// BUILDER
// ===================================

struct IfBuilderSection: View {
    @Binding var values: [String: String]
    // What the variable menu offers at the cursor, loop variables included.
    let variables: [String]
    let codeAbove: String

    private var elseIfCount: Int {
        max(0, Int(values[IfConditions.elseIfsKey] ?? "") ?? 0)
    }

    var body: some View {
        // Branch 0 is the If itself, and the ones after it are its Otherwise Ifs.
        ForEach(0...elseIfCount, id: \.self) { branch in
            IfBranchSection(
                values: $values,
                variables: variables,
                codeAbove: codeAbove,
                branch: branch,
                onRemove: branch == 0 ? nil : { removeBranch(branch) }
            )
        }

        Section {
            Button {
                values[IfConditions.elseIfsKey] = String(elseIfCount + 1)
            } label: {
                Label("Add Otherwise If", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderless)

            Toggle("Add an Otherwise branch", isOn: Binding(
                get: { values["if.else"] == "true" },
                set: { values["if.else"] = $0 ? "true" : "" }
            ))
        } footer: {
            Text("Otherwise If checks another condition when the ones above were not true, and needs iOS 27. Otherwise runs when none of them were.")
                .foregroundStyle(Color.helperText)
        }
    }

    // Removing a branch closes the gap, so the branches below move up.
    private func removeBranch(_ branch: Int) {
        let total = elseIfCount
        var next = values

        func rows(_ index: Int) -> Int {
            max(1, Int(values[IfConditions.countKey(index)] ?? "") ?? 1)
        }

        for index in branch...total {
            for row in 0..<rows(index) {
                for part in IfConditions.parts {
                    next[IfConditions.key(row, part, branch: index)] = nil
                }
            }
            next[IfConditions.countKey(index)] = nil
            next[IfConditions.joinKey(index)] = nil
        }

        for index in branch..<total {
            let source = index + 1
            for row in 0..<rows(source) {
                for part in IfConditions.parts {
                    next[IfConditions.key(row, part, branch: index)] = values[IfConditions.key(row, part, branch: source)]
                }
            }
            next[IfConditions.countKey(index)] = values[IfConditions.countKey(source)]
            next[IfConditions.joinKey(index)] = values[IfConditions.joinKey(source)]
        }

        next[IfConditions.elseIfsKey] = total > 1 ? String(total - 1) : nil
        values = next
    }
}

// ===================================
// BRANCH
// ===================================

// One branch of the If: the If itself, or one of its Otherwise Ifs. Each has its own conditions and its own All or Any.
private struct IfBranchSection: View {
    @Binding var values: [String: String]
    let variables: [String]
    let codeAbove: String
    let branch: Int
    // Set on every branch except the If, which can't be removed.
    let onRemove: (() -> Void)?

    private var count: Int {
        max(1, Int(values[IfConditions.countKey(branch)] ?? "") ?? 1)
    }

    private var title: String {
        branch == 0 ? "Condition" : "Otherwise If"
    }

    var body: some View {
        ForEach(0..<count, id: \.self) { row in
            Section {
                conditionRow(row)
            } header: {
                Text(count > 1 ? "\(title), Condition \(row + 1)" : title)
            }

            // One setting for the whole If, so it sits once, in the gap where the conditions first meet.
            if row == 0 && count > 1 {
                Section {
                    Picker("Match", selection: binding(IfConditions.joinKey(branch), fallback: "&&")) {
                        Text("All of them").tag("&&")
                        Text("Any of them").tag("||")
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("All needs every condition to be true. Any needs just one. This applies to all the conditions.")
                        .foregroundStyle(Color.helperText)
                }
            }
        }

        Section {
            Button {
                values[IfConditions.countKey(branch)] = String(count + 1)
            } label: {
                Label("Add Condition", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderless)

            if let onRemove {
                Button(role: .destructive) {
                    onRemove()
                } label: {
                    Label("Remove Otherwise If", systemImage: "minus.circle.fill")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    // ===================================
    // ROW
    // ===================================

    @ViewBuilder
    private func conditionRow(_ row: Int) -> some View {
        let left = values[IfConditions.key(row, "left", branch: branch)] ?? ""
        let options = IfConditions.available(for: kind(of: left))
        let chosen = currentOperator(row, options)

        VStack(alignment: .leading, spacing: 6) {
            Text("Variable")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 8) {
                TextField("Variable", text: binding(IfConditions.key(row, "left", branch: branch)), prompt: Text("Variable, like @count"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))

                variableMenu(row)
            }
        }
        .padding(.vertical, 2)

        VStack(alignment: .leading, spacing: 6) {
            Text("Condition")
                .font(.subheadline.weight(.semibold))

            Picker("Condition", selection: Binding(
                get: { chosen.id },
                set: { values[IfConditions.key(row, "op", branch: branch)] = $0 }
            )) {
                ForEach(options) { option in
                    Text(option.title).tag(option.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)

        if chosen.values == 2 {
            betweenFields(row)
        } else if chosen.values == 1 {
            valueField(row, numbersOnly: chosen.kinds == ["number"])
        }

        if row > 0 {
            Button(role: .destructive) {
                remove(row)
            } label: {
                Label("Remove Condition", systemImage: "minus.circle.fill")
            }
            .buttonStyle(.borderless)
        }
    }

    // Text, Number or Variable, like the value of Set Variable. Conditions that only compare numbers skip the Text choice.
    @ViewBuilder
    private func valueField(_ row: Int, numbersOnly: Bool) -> some View {
        let kindKey = IfConditions.key(row, "kind", branch: branch)
        let kind = values[kindKey] ?? (numbersOnly ? "number" : "")

        VStack(alignment: .leading, spacing: 6) {
            Text("Value")
                .font(.subheadline.weight(.semibold))

            Picker("Value type", selection: Binding(
                get: { kind },
                set: { values[kindKey] = $0 }
            )) {
                if !numbersOnly { Text("Text").tag("") }
                Text("Number").tag("number")
                Text("Variable").tag("variable")
            }
            .pickerStyle(.segmented)

            // A number gets the digit pad, like the value of Set Variable. Text and variable names keep the normal keyboard.
            if kind == "number" {
                NumberField(title: "Value", prompt: prompt(for: kind), text: binding(IfConditions.key(row, "v", branch: branch)))
            } else {
                TextField("Value", text: binding(IfConditions.key(row, "v", branch: branch)), prompt: Text(prompt(for: kind)))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: kind.isEmpty ? .default : .monospaced))
            }
        }
        .padding(.vertical, 2)
    }

    private func betweenFields(_ row: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Between")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 8) {
                NumberField(title: "From", prompt: "From, like 1", text: binding(IfConditions.key(row, "v", branch: branch)))
                Text("and")
                    .foregroundStyle(Color.helperText)
                NumberField(title: "To", prompt: "To, like 10", text: binding(IfConditions.key(row, "v2", branch: branch)))
            }
        }
        .padding(.vertical, 2)
    }

    // Picking a name avoids typos and the easy-to-forget @ that mutable variables need.
    private func variableMenu(_ row: Int) -> some View {
        let key = IfConditions.key(row, "left", branch: branch)

        return Menu {
            if !variables.isEmpty {
                Section("In your code") {
                    ForEach(variables, id: \.self) { name in
                        Button(name) { values[key] = name }
                    }
                }
            }

            Section("Built in") {
                ForEach(EditorVariables.builtIns, id: \.self) { name in
                    Button(name) { values[key] = name }
                }
            }
        } label: {
            Image(systemName: "chevron.down.circle")
                .font(.title3)
        }
    }

    // ===================================
    // HELPERS
    // ===================================

    // What the variable was last given, so the condition menu can leave out the ones that would not compile.
    private func kind(of typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !name.isEmpty else { return nil }

        switch EditorVariables.kind(of: name, in: codeAbove) {
        case .text:
            return "text"
        case .number:
            return "number"
        case .list:
            return "list"
        case nil:
            return nil
        }
    }

    // A condition picked for another variable may not apply to this one, so it falls back to the first that does.
    private func currentOperator(_ row: Int, _ options: [IfOperator]) -> IfOperator {
        let saved = values[IfConditions.key(row, "op", branch: branch)]
        return options.first { $0.id == saved } ?? options.first ?? IfConditions.operators[0]
    }

    private func prompt(for kind: String) -> String {
        switch kind {
        case "number":
            return "Number, like 5"
        case "variable":
            return "Variable, like @count"
        default:
            return "Text, like Hello"
        }
    }

    // Removing a row closes the gap, so the rows below move up.
    private func remove(_ row: Int) {
        let last = count - 1

        for index in row..<last {
            for part in IfConditions.parts {
                values[IfConditions.key(index, part, branch: branch)] = values[IfConditions.key(index + 1, part, branch: branch)]
            }
        }

        for part in IfConditions.parts {
            values[IfConditions.key(last, part, branch: branch)] = nil
        }

        values[IfConditions.countKey(branch)] = String(max(1, last))
    }

    private func binding(_ key: String, fallback: String = "") -> Binding<String> {
        Binding(
            get: { values[key] ?? fallback },
            set: { values[key] = $0 }
        )
    }
}

// ===================================
// NUMBER FIELD
// ===================================

// The digit pad has no minus key, so a sign button shows beside the field while it is being typed in, the same one Set Variable uses. It only exists while its own field has focus, because the keyboard-keeper remembers one button at a time and a condition can have several number fields.
private struct NumberField: View {
    let title: String
    let prompt: String
    @Binding var text: String

    @FocusState private var focused: Bool
    @State private var buttonFrame: CGRect = .zero

    var body: some View {
        HStack(spacing: 8) {
            TextField(title, text: $text, prompt: Text(prompt))
                .focused($focused)
                .keyboardType(.decimalPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))
                // Some regions' decimal pads type a comma, and Cherri only reads a period.
                .onChange(of: text) { _, typed in
                    if typed.contains(",") {
                        text = typed.replacingOccurrences(of: ",", with: ".")
                    }
                }

            if focused {
                Button {
                    text = text.hasPrefix("-") ? String(text.dropFirst()) : "-" + text
                } label: {
                    SettingsIcon(symbol: "plus.forwardslash.minus", color: .accentColor, weight: .heavy)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Make negative or positive")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    buttonFrame = frame
                    KeyboardKeepers.frame = frame
                }
                // Another field's button may already have taken over by the time this one goes, so only clear what is still ours.
                .onDisappear {
                    if KeyboardKeepers.frame == buttonFrame {
                        KeyboardKeepers.frame = .zero
                    }
                }
            }
        }
    }
}
