// ===================================
// Find Builder
// v0.0.5 BUILD 2027-01-01 02:34
// The Find form's own sections: what to search in, one block per filter row (field, comparison, value), All or Any once there's a choice to make, then sort, order and limit. Everything is kept in the action form's dictionary, so the live preview and the Insert button work like they do for every other action.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// BUILDER
// ===================================

struct FindBuilderSection: View {
    let find: CatalogFind
    // What the action finds, like "contacts".
    let noun: String
    let sorts: [String]
    @Binding var values: [String: String]
    let variables: [String]
    let codeAbove: String

    private var count: Int { find.rowCount(in: values) }
    // The rows All or Any applies to. A required first row always applies, so it isn't one of them.
    private var firstOptional: Int { find.required == nil ? 0 : 1 }

    var body: some View {
        inputSection

        ForEach(0..<count, id: \.self) { index in
            if let row = find.row(index, in: values) {
                Section {
                    FindRowFields(find: find, row: row, index: index, values: $values, variables: variables)

                    if !row.isLocked {
                        Button(role: .destructive) {
                            remove(index)
                        } label: {
                            Label("Remove Filter", systemImage: "minus.circle.fill")
                                // The role colors only the title. In a list, the icon takes the accent color.
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                    }
                } header: {
                    Text(row.isLocked ? "Always applies" : count - firstOptional > 1 ? "Filter \(index - firstOptional + 1)" : "Filter")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        // Said here too, because the preview at the bottom is off the screen while a filter is filled in.
                        if let reason = find.blockReason(at: index, in: values) {
                            Text(reason)
                                .foregroundStyle(.orange)
                        }
                        if let note = row.field.note, !note.isEmpty {
                            Text(note)
                                .foregroundStyle(Color.helperText)
                        }
                    }
                }
            }

            // One setting for the whole filter, so it sits once, in the gap where the rows first meet.
            if index == firstOptional, count > firstOptional + 1 {
                Section {
                    Picker("Match", selection: $values.text(FindKeys.join, or: "&&")) {
                        Text("All of them").tag("&&")
                        Text("Any of them").tag("||")
                    }
                    .pickerStyle(.segmented)
                }
            }
        }

        Section {
            Button {
                values[FindKeys.count] = String(count + 1)
            } label: {
                Label("Add Filter", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderless)
        } footer: {
            if count == 0 {
                Text("Without a filter, you get all \(noun).")
                    .foregroundStyle(Color.helperText)
            }
        }

        sortSection
    }

    // ===================================
    // INPUT
    // ===================================

    private var inputSection: some View {
        let fitting = EditorVariables.names(in: codeAbove, madeBy: find.sources)

        return Section {
            VariableField(prompt: "Variable, like @\(noun.split(separator: " ").last ?? "items")", text: $values.text(FindKeys.input), fitting: fitting, variables: variables)
        } header: {
            Text("Search in")
        } footer: {
            Text(find.find == nil ? "The \(noun) to narrow down. Left empty, it uses what's shared into the shortcut." : "Optional. Pick a variable to narrow down a list you already have, or leave it empty to search all your \(noun).")
                .foregroundStyle(Color.helperText)
        }
    }

    // ===================================
    // SORT AND LIMIT
    // ===================================

    private var sortSection: some View {
        let sort = values[FindKeys.sort] ?? ""
        let orders = find.orders[sort] ?? []
        let limit = find.limit(in: values)

        return Section("Sort and limit") {
            Picker("Sort by", selection: $values.text(FindKeys.sort)) {
                Text("None").tag("")
                ForEach(sorts, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)

            if !orders.isEmpty {
                Picker("Order", selection: Binding(
                    get: { find.order(in: values) ?? "" },
                    set: { values[FindKeys.order] = $0 }
                )) {
                    ForEach(orders, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
            }

            Toggle("Limit", isOn: $values.flag(FindKeys.limited))

            if values[FindKeys.limited] == "true" {
                Stepper(value: Binding(get: { limit }, set: { values[FindKeys.limit] = String($0) }), in: CatalogFind.limits) {
                    HStack(spacing: 6) {
                        Text("Get")
                        TextField("5", text: $values.text(FindKeys.limit, or: "5"))
                            .keyboardType(.numberPad)
                            .tidies($values.text(FindKeys.limit), CatalogFind.tidyLimit)
                            .multilineTextAlignment(.center)
                            // The rounded border style paints itself solid black in dark mode, so this draws its own soft fill.
                            .textFieldStyle(.plain)
                            .padding(.vertical, 5)
                            .frame(width: 64)
                            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 8))
                        Text(noun)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    // Removing a row closes the gap, so the rows below move up.
    private func remove(_ index: Int) {
        let last = count - 1
        var next = values

        for part in FindKeys.parts {
            for position in index..<last {
                next[FindKeys.row(position, part)] = values[FindKeys.row(position + 1, part)]
            }
            next[FindKeys.row(last, part)] = nil
        }

        next[FindKeys.count] = String(last)
        values = next
    }
}

// ===================================
// ROW
// ===================================

private struct FindRowFields: View {
    let find: CatalogFind
    let row: FindRow
    let index: Int
    @Binding var values: [String: String]
    let variables: [String]

    var body: some View {
        if row.isLocked {
            LabeledContent("Field", value: row.entry.title)
        } else {
            Picker("Field", selection: Binding(
                get: { row.entry.title },
                set: { setField($0) }
            )) {
                ForEach(find.entries) { Text($0.title).tag($0.title) }
            }
            .pickerStyle(.menu)
            // A menu whose choice gets longer keeps the height it had while the text was wrapping, so it's rebuilt instead.
            .id("field \(row.entry.title)")
        }

        // A yes or no field says it all with its name.
        if row.field.kind != "bool" {
            if row.comparisons.count > 1 {
                Picker("Condition", selection: Binding(
                    get: { row.comparison.word },
                    set: { setComparison($0) }
                )) {
                    ForEach(row.comparisons) { Text($0.title).tag($0.word) }
                }
                .pickerStyle(.menu)
                .id("condition \(row.entry.title) \(row.comparison.word)")
            } else {
                LabeledContent("Condition", value: row.comparison.title)
            }

            valueFields
        }
    }

    // A value typed for one field means nothing to the next.
    private func setField(_ title: String) {
        for part in FindKeys.parts { values[FindKeys.row(index, part)] = nil }
        values[FindKeys.row(index, "field")] = title
    }

    // Going from a date to "in the last 7 days" or back changes what the value is, so it starts over then. Otherwise the values stay, even the second one of "is between" while it's hidden, so trying another condition and coming back doesn't cost what was typed. Only the values a condition shows are ever written.
    private func setComparison(_ word: String) {
        let next = row.comparisons.first { $0.word == word }
        if next?.isPeriod != row.comparison.isPeriod {
            for part in FindKeys.parts where part != "field" { values[FindKeys.row(index, part)] = nil }
        }
        values[FindKeys.row(index, "op")] = word
    }

    // ===================================
    // VALUE
    // ===================================

    @ViewBuilder
    private var valueFields: some View {
        if row.comparison.isPeriod {
            numberField("7")
            unitMenu
        } else {
            let count = row.comparison.values ?? 0
            if count >= 1 { valueField("v", kind: "kind", title: count == 2 ? "From" : "Value") }
            if count == 2 { valueField("v2", kind: "kind2", title: "To") }
            unitMenu
        }
    }

    @ViewBuilder
    private func valueField(_ part: String, kind: String, title: String) -> some View {
        let kindText = $values.text(FindKeys.row(index, kind))
        let text = $values.text(FindKeys.row(index, row.place(of: part, kind: kindText.wrappedValue)))

        if row.takesVariable {
            Picker("Value type", selection: kindText) {
                Text(row.field.kind == "text" ? "Text" : row.field.kind == "clock" ? "Time" : "Date").tag("")
                Text("Variable").tag("variable")
            }
            .pickerStyle(.segmented)
        }

        if row.takesVariable, kindText.wrappedValue == "variable" {
            VariableField(prompt: "Variable, like @name", text: text, fitting: [], variables: variables)
        } else {
            switch row.field.kind {
            case "size", "duration", "number":
                numberField("1", part: part)
            case "rate":
                plainField("30", text: text, keyboard: .decimalPad)
            case "date":
                DatePicker(title, selection: Binding(
                    get: { FindDates.date(from: text.wrappedValue) },
                    set: { text.wrappedValue = FindDates.text(from: $0) }
                ), displayedComponents: row.field.name == "Birthday" ? .date : [.date, .hourAndMinute])
            case "clock":
                ClockRow(title: title, text: $values.text(FindKeys.row(index, part), or: FindDates.noon))
            case "choice", "link":
                choiceField(text: text, kind: kindText)
            case "sender":
                plainField(row.field.prompt ?? "", text: text, keyboard: .emailAddress)
            default:
                plainField("Text, like Hello", text: text, keyboard: .default)
            }
        }
    }

    // A fixed menu, a menu of the built-in choices with room for the person's own, or just a name to type.
    @ViewBuilder
    private func choiceField(text: Binding<String>, kind: Binding<String>) -> some View {
        if let options = row.field.choices {
            Picker(row.field.name, selection: Binding(
                get: { row.choice(text.wrappedValue, kind: "") ?? "" },
                set: { text.wrappedValue = $0 }
            )) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
        } else if let options = row.field.suggestions {
            Picker(row.field.name, selection: Binding(
                get: { row.choice(text.wrappedValue, kind: kind.wrappedValue) ?? "" },
                set: { picked in
                    kind.wrappedValue = picked.isEmpty ? "other" : ""
                    text.wrappedValue = picked
                }
            )) {
                ForEach(options, id: \.self) { Text($0.prefix(1).uppercased() + $0.dropFirst()).tag($0) }
                Text("Another one…").tag("")
            }
            .pickerStyle(.menu)

            if kind.wrappedValue == "other" {
                plainField(row.field.prompt ?? "Name", text: text, keyboard: .default)
            }
        } else {
            plainField(row.field.prompt ?? "Name", text: text, keyboard: .default)
        }
    }

    private func plainField(_ prompt: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(prompt, text: text, prompt: Text(prompt))
            .keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            // Some regions' decimal pads type a comma, and Cherri only reads a period.
            .onChange(of: text.wrappedValue) { _, typed in
                if keyboard == .decimalPad, typed.contains(",") {
                    text.wrappedValue = typed.replacingOccurrences(of: ",", with: ".")
                }
            }
    }

    // Whole numbers only, which is all these fields take.
    private func numberField(_ prompt: String, part: String = "v") -> some View {
        let text = $values.text(FindKeys.row(index, part))

        return LabeledContent("Number") {
            TextField(prompt, text: text, prompt: Text(prompt))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                // Long enough for any size or count, and short enough to still be a number.
                .tidies(text) { String($0.filter { ("0"..."9").contains($0) }.prefix(15)) }
        }
    }

    @ViewBuilder
    private var unitMenu: some View {
        if let units = row.comparison.units, !units.isEmpty {
            Picker("Unit", selection: Binding(
                get: { row.unit(values[FindKeys.row(index, "unit")]) ?? "" },
                set: { values[FindKeys.row(index, "unit")] = $0 }
            )) {
                ForEach(units, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
        }
    }
}

// ===================================
// TIDY TYPING
// ===================================

private extension View {
    // Keeps what a field shows to what it can take, as it's typed or pasted.
    func tidies(_ text: Binding<String>, _ tidy: @escaping (String) -> String) -> some View {
        onChange(of: text.wrappedValue) { before, typed in
            let clean = tidy(typed)
            guard clean != typed else { return }

            if clean == before {
                // Putting back the text that was there before the keystroke looks like no change to SwiftUI, and the extra character would stay on screen, so that one has to wait a moment.
                Task {
                    if text.wrappedValue == typed { text.wrappedValue = clean }
                }
            } else {
                text.wrappedValue = clean
            }
        }
    }
}

// ===================================
// VARIABLE FIELD
// ===================================

// The same field and menu Set Variable uses, with the variables that fit listed first.
struct VariableField: View {
    let prompt: String
    @Binding var text: String
    let fitting: [String]
    let variables: [String]

    var body: some View {
        HStack(spacing: 8) {
            TextField("Variable", text: $text, prompt: Text(prompt))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))

            Menu {
                if !text.isEmpty {
                    Button("Clear", systemImage: "xmark") { text = "" }
                }
                choices("Fits this action", fitting)
                choices("In your code", variables.filter { !fitting.contains($0) })
                choices("Built in", EditorVariables.builtIns)
            } label: {
                Image(systemName: "chevron.down.circle")
                    .font(.title3)
            }
            .accessibilityLabel("Choose a variable")
        }
    }

    @ViewBuilder
    private func choices(_ title: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            Section(title) {
                ForEach(names, id: \.self) { name in
                    Button(name) { text = name }
                }
            }
        }
    }
}
