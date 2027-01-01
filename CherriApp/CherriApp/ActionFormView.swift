// ===================================
// Action Form
// v0.0.29 BUILD 2027-01-01 00:34
// Fill-in form for one action: a field per parameter in plain words, a live preview of the Cherri call, and an Insert button that writes the call with nil in any skipped slot. A list slot, or any slot that can be repeated (List, Email Address, URL, ...), takes its items in rows like the Shortcuts app's List action. Any field that can hold a variable has a menu of the ones in the code. An action that returns something can be given a name, so later actions can use that result.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// FORM
// ===================================

struct ActionFormView: View {
    let action: CatalogAction
    // The other actions Use Model stands for, so the form can switch to whichever model is picked. Empty for every other action.
    let related: [CatalogAction]
    let source: String
    // Variables only count for lines after they are set, so the menus draw from the code above the insertion point. The whole source is still used to avoid name clashes and to know what exists at all.
    let codeAbove: String
    // Apple's apps, for the fields that take one.
    var apps: [CatalogApp] = []
    // What each action gives back, by name, so a number or dictionary field can leave out the variables that can't go there.
    var returns: [String: String] = [:]
    let onInsert: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String] = [:]
    @State private var useAlternate = false
    @State private var model = ModelActions.primary
    @State private var resultName = ""

    // For Use Model, the action behind the model picked: it has its own fields (only the cloud models have Allow Search) and its own function name. Anything else is just itself.
    private var chosenAction: CatalogAction {
        guard action.name == ModelActions.primary else { return action }
        return related.first { $0.name == model } ?? action
    }

    var body: some View {
        let shownAction = self.action
        let action = chosenAction
        let variant = ActionVariants.variant(for: action.name)
        let taken = EditorVariables.names(in: source)
        // A loop inside a loop shouldn't reuse the outer one's counter, so the loops the cursor is inside count as taken for the new block.
        let preview = action.call(with: values, named: useAlternate ? variant?.alternate : nil, takenNames: taken + EditorVariables.loopNames(in: codeAbove), resultName: resultName)
        let blockReason = action.blockReason(with: values, knownNames: taken + EditorVariables.loopNames(in: codeAbove))
        let warnings = action.warnings(with: values, codeAbove: codeAbove)

        // Cherri does not allow a second constant with the same name, so a clash is renamed and the person is told.
        let cleanedName = CatalogAction.cleanedResultName(resultName)
        let finalName = CatalogAction.resultVariable(from: resultName, avoiding: taken)
        let renameNote: String? = (finalName != nil && finalName != cleanedName) ? "\"\(cleanedName)\" is already used in your code, so this is saved as \(finalName ?? "")." : nil

        NavigationStack {
            Form {
                if let description = action.description, !description.isEmpty {
                    Section {
                        Text(description.withCodeWords)
                    }
                }

                if action.macOnly == true {
                    Section {
                        Label("Shortcuts only has this one on a Mac.", systemImage: "desktopcomputer")
                            .font(.subheadline)
                    }
                }

                if let note = action.note, !note.isEmpty {
                    Section {
                        PickYourselfNote(text: note)
                    }
                }

                if shownAction.name == ModelActions.primary {
                    Section {
                        Picker("Model", selection: $model) {
                            ForEach(ModelActions.choices) { choice in
                                Text(choice.title).tag(choice.name)
                            }
                        }
                    } footer: {
                        Text("Written as \(action.name)(). Only the cloud models can search the web.")
                            .foregroundStyle(Color.helperText)
                    }
                }

                if let variant {
                    Section {
                        Toggle(variant.switchTitle, isOn: $useAlternate)
                    } footer: {
                        Text(variant.switchNote)
                            .foregroundStyle(Color.helperText)
                    }
                }

                // If has its own builder, because its fields change with the condition picked. Choose from Menu has one for its rows of items.
                if action.isIfAction {
                    IfBuilderSection(values: $values, variables: EditorVariables.namesInScope(of: codeAbove), codeAbove: codeAbove, returns: returns)
                } else if action.isMenuAction {
                    MenuBuilderSection(values: $values, variables: EditorVariables.namesInScope(of: codeAbove))
                } else if let find = action.find {
                    FindBuilderSection(
                        find: find,
                        noun: action.findNoun,
                        sorts: action.params.first { $0.name == "sortBy" }?.values ?? [],
                        values: $values,
                        variables: EditorVariables.namesInScope(of: codeAbove),
                        codeAbove: codeAbove
                    )
                } else {
                Section {
                    ForEach(action.params, id: \.name) { param in
                        ParamField(
                            param: param,
                            value: binding(for: param),
                            variables: param.fittingVariables(in: codeAbove, returns: returns),
                            variableStyle: action.variableStyle(for: param),
                            listEntry: param.takesTypedList
                                ? ListEntryBindings(mode: binding(forKey: "\(param.name)#mode"), items: binding(forKey: "\(param.name)#items"))
                                : nil,
                            repeatItems: param.isRepeatingText ? binding(forKey: "\(param.name)#items") : nil,
                            valueKind: action.isVariableAction && param.name == "value" ? valueKindBinding : nil,
                            nameChoices: action.isVariableAction && param.name == "name" ? mutableVariableNames : nil,
                            hint: action.isControlFlowAction ? ControlFlowActions.prompt(for: param.name) : nil,
                            apps: param.app == true ? apps : nil
                        )
                    }
                } header: {
                    Text("Parameters")
                } footer: {
                    if action.params.contains(where: { $0.isOptional }) {
                        Text("Leave an optional field empty to use its default.")
                            .foregroundStyle(Color.helperText)
                    }
                }
                }

                if action.canNameResult {
                    Section {
                        TextField("Name", text: $resultName, prompt: Text("Optional, like items"))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.body, design: .monospaced))
                    } header: {
                        Text("Save the result")
                    } footer: {
                        if let renameNote {
                            Text(renameNote)
                                .foregroundStyle(.orange)
                        } else {
                            Text("Optional. Give the result a name to use it in later actions, like a list for Choose from List. Only useful for actions that give something back.")
                        }
                    }
                }

                Section {
                    Text(preview.text.withoutCursorMarker)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                } header: {
                    Text("Your code")
                } footer: {
                    if let blockReason {
                        Text(blockReason)
                            .foregroundStyle(.red)
                    } else if !warnings.isEmpty || preview.placeholders > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(warnings, id: \.self) { warning in
                                Text(warning)
                            }

                            if preview.placeholders > 0 {
                                Text("Empty required fields get a placeholder you can edit in the code afterwards.")
                            }
                        }
                        .foregroundStyle(.orange)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.always)
            .navigationTitle(shownAction.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Insert") {
                        onInsert(preview.text)
                    }
                    .disabled(blockReason != nil)
                }
            }
        }
        .dismissesKeyboard()
    }

    // Only mutable variables can be set again or added to, and they are written without the @ in the name field.
    private var mutableVariableNames: [String] {
        EditorVariables.names(in: codeAbove)
            .filter { $0.hasPrefix("@") }
            .map { String($0.dropFirst()) }
    }

    // Text, Number and Variable each keep their own value. Switching types parks the current entry under its type and brings back whatever that type held, so nothing carries over and nothing is lost.
    private var valueKindBinding: Binding<String> {
        Binding(
            get: { values["value#kind"] ?? "" },
            set: { newKind in
                let oldKind = values["value#kind"] ?? ""
                guard newKind != oldKind else { return }

                values["value#kept.\(oldKind)"] = values["value"] ?? ""
                values["value"] = values["value#kept.\(newKind)"] ?? ""
                values["value#kind"] = newKind
            }
        )
    }

    private func binding(for param: CatalogParam) -> Binding<String> {
        binding(forKey: param.name)
    }

    // Typed list items live in the same dictionary under their own keys, so the call builder sees them without extra state.
    private func binding(forKey key: String) -> Binding<String> {
        Binding(
            get: { values[key] ?? "" },
            set: { values[key] = $0 }
        )
    }
}

// ===================================
// PARAMETER FIELD
// ===================================

// Whether a list slot is filled from a variable or typed in, and the typed items.
struct ListEntryBindings {
    let mode: Binding<String>
    let items: Binding<String>
}

// One row in the typed list. The id keeps rows stable while others are added or deleted.
private struct ListRow: Identifiable, Equatable {
    let id = UUID()
    var text = ""
}

// Rows like the Shortcuts app's List action: a red minus on each row, a green plus at the bottom. The items are handed back as one line per row.
struct ItemRowsEditor: View {
    @Binding var text: String
    @State private var rows: [ListRow]
    @FocusState private var focusedRow: UUID?
    // Menu titles read as words, so they start with a capital. List items keep exactly what was typed.
    private let sentenceCase: Bool
    private let placeholder: String
    private let isAddress: Bool
    // Nil for rows that can't hold a variable, which leaves the menu out.
    private let variables: [String]?
    // Set where a variable has to be the whole row instead of going into its text.
    private let wholeValue: Bool

    // Rebuilt from the saved text, so switching away and back does not lose what was typed. Two empty rows to start, like a new List action.
    init(text: Binding<String>, sentenceCase: Bool = false, placeholder: String = "Item", isAddress: Bool = false, variables: [String]? = nil, wholeValue: Bool = false) {
        _text = text
        self.sentenceCase = sentenceCase
        self.placeholder = placeholder
        self.isAddress = isAddress
        self.variables = variables
        self.wholeValue = wholeValue
        let saved = text.wrappedValue.components(separatedBy: "\n")
        _rows = State(initialValue: text.wrappedValue.isEmpty ? [ListRow(), ListRow()] : saved.map { ListRow(text: $0) })
    }

    var body: some View {
        VStack(spacing: 12) {
            ForEach(rows) { row in
                HStack(spacing: 10) {
                    // Borderless, or a tap anywhere in the form row would press every button in it.
                    Button {
                        rows.removeAll { $0.id == row.id }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)

                    TextField(placeholder, text: textBinding(for: row.id))
                        .keyboardType(isAddress ? .emailAddress : .default)
                        .focused($focusedRow, equals: row.id)
                        .textInputAutocapitalization(sentenceCase ? .sentences : .never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .onSubmit { addRow() }

                    if let variables {
                        VariableMenu(variables: variables) { name in
                            textBinding(for: row.id).wrappedValue = wholeValue ? name : textBinding(for: row.id).wrappedValue + "{\(name)}"
                        }
                    }
                }
            }

            Button {
                addRow()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color("CherriGreen"))
                    Text("Add New Item")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .buttonStyle(.borderless)
        }
        .onChange(of: rows) { _, _ in
            // The call builder reads one item per line and drops the blank ones.
            text = rows.map(\.text).joined(separator: "\n")
        }
    }

    private func addRow() {
        let row = ListRow()
        rows.append(row)
        focusedRow = row.id
    }

    // Looked up by id each time, because an index can be gone by the time a deleted row redraws.
    private func textBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { rows.first { $0.id == id }?.text ?? "" },
            set: { newValue in
                if let index = rows.firstIndex(where: { $0.id == id }) {
                    rows[index].text = newValue
                }
            }
        )
    }
}

private struct ParamField: View {
    @Environment(\.accent) private var accent
    let param: CatalogParam
    @Binding var value: String
    let variables: [String]
    // How a variable is written into this field. Nil when it can't take one, or when the action writes its own statement.
    var variableStyle: CatalogParam.VariableStyle?
    var listEntry: ListEntryBindings?
    var repeatItems: Binding<String>?
    // Set Variable and Add to Variable: whether the value is typed as text, a number or a variable, and the variables the name can be picked from.
    var valueKind: Binding<String>?
    var nameChoices: [String]?
    // Control Flow fields say what they take in their own words, because the generic hint for a variable slot would not mention plain numbers.
    var hint: String?
    // Set for a field that takes an app, which adds the App Store search.
    var apps: [CatalogApp]?
    @State private var choosingApp = false
    // Where the cursor is, so a variable lands there instead of at the end.
    @State private var selection: TextSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(param.name.spacedFromCamelCase)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(param.isOptional ? "optional" : "required")
                    .font(.caption)
                    .foregroundStyle(Color.helperText)
            }

            control
        }
        .padding(.vertical, 2)
    }

    // A list of options or a yes/no becomes a menu, everything else a text field.
    @ViewBuilder
    private var control: some View {
        if let valueKind {
            valueControl(valueKind)
        } else if param.qty == true {
            QuantityField(units: param.values ?? [], unsetLabel: unsetLabel, value: $value, variables: variables)
        } else if let repeatItems, let apps {
            ChosenAppsRows(apps: apps, text: repeatItems)
        } else if let repeatItems {
            ItemRowsEditor(text: repeatItems, variables: variableStyle == nil ? nil : variables, wholeValue: variableStyle == .bare)
        } else if let listEntry {
            listControl(listEntry)
        } else if let options = param.values, !options.isEmpty {
            Picker(param.name, selection: $value) {
                Text(unsetLabel).tag("")
                ForEach(options, id: \.self) { option in
                    Text(option).tag(option)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if param.type == "bool" {
            Picker(param.name, selection: $value) {
                Text(unsetLabel).tag("")
                Text("On (true)").tag("true")
                Text("Off (false)").tag("false")
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            textControl
        }
    }

    private var textControl: some View {
        HStack(spacing: 8) {
            TextField(param.name, text: $value, selection: $selection, prompt: Text(prompt), axis: isMultiline ? .vertical : .horizontal)
                .lineLimit(isMultiline ? 1...12 : 1...1)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: usesCode ? .monospaced : .default))
                // A focused field keeps the keyboard it opened with, so switching Text/Number/Variable would leave the wrong one up. A new identity rebuilds the field with the right keyboard.
                .id(valueKind?.wrappedValue ?? "")
                // Some regions' decimal pads type a comma, and Cherri only reads a period.
                .onChange(of: value) { _, typed in
                    if isNumberValue, typed.contains(",") {
                        value = typed.replacingOccurrences(of: ",", with: ".")
                    }
                }

            if isNumberValue {
                signButton
            }

            if let apps {
                Button {
                    choosingApp = true
                } label: {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.title3)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Search for an app")
                .sheet(isPresented: $choosingApp) {
                    AppPickerView(apps: apps, allowsSeveral: false, chosen: Binding(
                        get: { value.isEmpty ? [] : [value] },
                        set: { value = $0.first ?? "" }
                    ))
                }
            }

            if showsVariableMenu {
                VariableMenu(variables: variables, builtIns: param.takesBuiltIns ? EditorVariables.builtIns : [], onPick: add)
            }

            if let nameChoices, !nameChoices.isEmpty {
                nameMenu(nameChoices)
            }
        }
    }

    // The value of a variable can be text, a number or another variable, and each is written differently in Cherri.
    @ViewBuilder
    private func valueControl(_ kind: Binding<String>) -> some View {
        Picker("Value type", selection: kind) {
            Text("Text").tag("")
            Text("Number").tag("number")
            Text("Variable").tag("variable")
        }
        .pickerStyle(.segmented)

        textControl
    }

    private var isNumberValue: Bool {
        valueKind?.wrappedValue == "number"
    }

    // A Set Variable number gets the plain digit pad with a decimal point, like the Ask for Input action in Shortcuts. Other numeric parameters keep the numbers-and-punctuation keyboard.
    private var keyboard: UIKeyboardType {
        if isNumberValue {
            return .decimalPad
        }

        return isNumeric ? .numbersAndPunctuation : .default
    }

    // The decimal pad has no minus key, so the sign flips from here, next to the field instead of floating above the keyboard. It wears the same tile as the settings rows and keeps the keyboard up, so it can be tapped repeatedly.
    private var signButton: some View {
        Button {
            value = value.hasPrefix("-") ? String(value.dropFirst()) : "-" + value
        } label: {
            SettingsIcon(symbol: "plus.forwardslash.minus", color: accent.fill, weight: .heavy, symbolColor: accent.label)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Make negative or positive")
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { KeyboardKeepers.frame = $0 }
        .onDisappear { KeyboardKeepers.frame = .zero }
    }

    private var showsVariableMenu: Bool {
        if param.type == "variable" || valueKind?.wrappedValue == "variable" { return true }
        // Nothing to pick means no menu.
        return style != nil && (param.takesBuiltIns || !variables.isEmpty)
    }

    // Set Variable says what its value is with the switch, so that decides how a variable goes in. A number takes none.
    private var style: CatalogParam.VariableStyle? {
        switch valueKind?.wrappedValue {
        case nil:
            return variableStyle
        case "":
            return .inText
        case "variable":
            return .bare
        default:
            return nil
        }
    }

    // Text can hold a variable anywhere, written in braces, so it goes in at the cursor or over what's selected. Every other field is the variable and nothing else.
    private func add(_ name: String) {
        guard style == .inText else {
            value = name
            return
        }

        let added = CatalogParam.adding(name, to: value, at: selection)
        value = added.text
        selection = added.selection
    }

    // Reusing a name sets the variable again, so the ones already in the code are one tap away.
    private func nameMenu(_ choices: [String]) -> some View {
        Menu {
            Section("In your code") {
                ForEach(choices, id: \.self) { name in
                    Button(name) { value = name }
                }
            }
        } label: {
            Image(systemName: "chevron.down.circle")
                .font(.title3)
        }
    }

    // People who don't know Cherri can't be expected to make a variable first, so a list can be typed straight in, row by row.
    @ViewBuilder
    private func listControl(_ entry: ListEntryBindings) -> some View {
        Picker("List source", selection: entry.mode) {
            Text("Variable").tag("")
            Text("Type items").tag("items")
        }
        .pickerStyle(.segmented)

        if entry.mode.wrappedValue == "items" {
            ItemRowsEditor(text: entry.items, variables: variables)
        } else {
            textControl
        }
    }

    private var unsetLabel: String {
        if let defaultValue = param.defaultValue, !defaultValue.isEmpty {
            return "Default (\(defaultValue))"
        }

        return param.isOptional ? "Not set" : "Choose…"
    }

    private var prompt: String {
        if let defaultValue = param.defaultValue, !defaultValue.isEmpty {
            return "Default: \(defaultValue)"
        }

        if let hint {
            return hint
        }

        if apps != nil {
            return "Bundle ID, or search for it"
        }

        if let valueKind {
            switch valueKind.wrappedValue {
            case "number":
                return "Number, like 5"
            case "variable":
                return "Variable, like @count"
            default:
                return "Text, like Hello {@name}"
            }
        }

        if nameChoices != nil {
            return "Name, like count"
        }

        switch param.type {
        case "variable":
            return "Variable, like @name"
        case "dictionary":
            return "{}"
        case "array":
            return "[]"
        case "color":
            return "color(1.0, 0.0, 0.0, 1.0)"
        case "number", "float":
            return "Number"
        default:
            return param.isOptional ? "Optional" : "Required"
        }
    }

    private var isNumeric: Bool {
        param.type == "number" || param.type == "float" || valueKind?.wrappedValue == "number" || (hint != nil && param.name == "times")
    }

    private var usesCode: Bool {
        ["variable", "dictionary", "array", "rawtext", "color"].contains(param.type) || ["number", "variable"].contains(valueKind?.wrappedValue ?? "")
    }

    // A single-line field flattens pasted newlines into spaces, which turns a whole script into one // comment.
    private var isMultiline: Bool {
        param.type == "rawtext"
    }
}

// ===================================
// QUANTITY FIELD
// ===================================

// An amount and its unit, like 5 min. It used to be a menu of units alone, which wrote "min" where the compiler wants qty(5, "min").
struct QuantityField: View {
    let units: [String]
    let unsetLabel: String
    @Binding var value: String
    let variables: [String]

    @State private var amount: String
    @State private var unit: String

    init(units: [String], unsetLabel: String, value: Binding<String>, variables: [String]) {
        self.units = units
        self.unsetLabel = unsetLabel
        _value = value
        self.variables = variables
        let saved = Self.read(value.wrappedValue)
        _amount = State(initialValue: saved?.amount ?? "")
        _unit = State(initialValue: saved?.unit ?? units.first ?? "")
    }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Amount", text: $amount, prompt: Text(unsetLabel))
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Picker("Unit", selection: $unit) {
                ForEach(units, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()

            if !variables.isEmpty {
                VariableMenu(variables: variables, builtIns: []) { amount = $0 }
            }
        }
        .onChange(of: [amount, unit]) { _, _ in
            value = Self.written(amount: amount, unit: unit)
        }
    }

    // No amount means the field is empty, whatever the unit says.
    static func written(amount: String, unit: String) -> String {
        let amount = amount.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        return amount.isEmpty ? "" : "qty(\(amount), \"\(unit)\")"
    }

    static func read(_ code: String) -> (amount: String, unit: String)? {
        guard let match = code.wholeMatch(of: /qty\((.*), "(.*)"\)/) else { return nil }
        return (String(match.1), String(match.2))
    }
}

// ===================================
// VARIABLE MENU
// ===================================

// Picking a name avoids typos and the easy-to-forget @ that mutable variables need.
struct VariableMenu: View {
    let variables: [String]
    var builtIns = EditorVariables.builtIns
    // Set where the field can't be edited back by hand, like a number pad holding a variable's name.
    var onClear: (() -> Void)?
    let onPick: (String) -> Void

    var body: some View {
        Menu {
            if let onClear {
                Button("Clear", systemImage: "xmark", action: onClear)
            }

            if !variables.isEmpty {
                Section("In your code") {
                    ForEach(variables, id: \.self) { name in
                        Button(name) { onPick(name) }
                    }
                }
            }

            if !builtIns.isEmpty {
                Section("Built in") {
                    ForEach(builtIns, id: \.self) { name in
                        Button(name) { onPick(name) }
                    }
                }
            }
        } label: {
            Image(systemName: "chevron.down.circle")
                .font(.title3)
        }
        // Borderless, or a row holding two of these can open the wrong one.
        .buttonStyle(.borderless)
        .accessibilityLabel("Choose a variable")
    }
}

// ===================================
// BRACED TEXT FIELD
// ===================================

// A text field outside the parameter rows that can hold variables. Picking one writes it in braces where the cursor is.
struct BracedTextField: View {
    let title: String
    let prompt: String
    @Binding var text: String
    let variables: [String]

    @State private var selection: TextSelection?

    var body: some View {
        HStack(spacing: 8) {
            TextField(title, text: $text, selection: $selection, prompt: Text(prompt))

            VariableMenu(variables: variables) { name in
                let added = CatalogParam.adding(name, to: text, at: selection)
                text = added.text
                selection = added.selection
            }
        }
    }
}

// ===================================
// BUILDING THE CALL
// ===================================

extension CatalogAction {
    // Text the compiler reads itself, so it has to be spelled out: a file to embed, a unit, an app, or a script picked by name.
    private static let spelledOutFields: Set<String> = [
        "embedFile.filePath", "measurement.unit", "convertMeasurement.unit", "runScriptableScript.script", "runPythonistaScript.script",
        "hideAllApps.except", "killAllApps.except", "quitAllApps.except", "getFileFromFolder.folder",
    ]

    // The compiler writes these exactly as typed, so braces stay braces. A variable works only as the whole value, with no quotes.
    static let wholeVariableFields: Set<String> = ["emailAddress.email", "phoneNumber.number", "newContact.phoneNumber", "newContact.emailAddress"]

    // How a variable goes into one of this action's fields, or nil if it can't. Set Variable, If and the loops write their own statements and have their own menus.
    func variableStyle(for param: CatalogParam) -> CatalogParam.VariableStyle? {
        guard !isVariableAction, !isControlFlowAction, !Self.spelledOutFields.contains("\(name).\(param.name)") else { return nil }
        return Self.wholeVariableFields.contains("\(name).\(param.name)") ? .bare : param.variableStyle
    }

    // Why a field that takes a variable whole can't be written yet.
    func wholeVariableReason(with entered: [String: String], knownNames: [String]) -> String? {
        for param in params where Self.wholeVariableFields.contains("\(name).\(param.name)") {
            let key = param.isRepeatingText ? "\(param.name)#items" : param.name
            let values = CatalogParam.listItems(from: entered[key] ?? "")
            let title = param.name.spacedFromCamelCase

            if values.contains(where: { $0.contains("{") }) {
                return "\(title) can't have a variable inside other text. Pick the variable on its own."
            }
            // With rows, the compiler takes one variable, and only when it's the only thing there.
            if values.count > 1, values.contains(where: { knownNames.contains($0) || EditorVariables.builtIns.contains($0) }) {
                return "\(title) takes one variable on its own. Remove the other rows, or type them all."
            }
        }

        return nil
    }

    // Skipped optional slots become nil and trailing empty ones are dropped, because Cherri arguments are positional.
    func call(with entered: [String: String], named override: String? = nil, takenNames: [String] = [], resultName: String = "") -> (text: String, placeholders: Int) {
        // Set Variable and Add to Variable are Cherri syntax, not calls, so they write their own statement.
        if let statement = variableStatement(with: entered, takenNames: takenNames) {
            return statement
        }

        // Repeat and Repeat with Each are blocks, so they write a whole block with the cursor marked inside it.
        if let statement = controlFlowStatement(with: entered, takenNames: takenNames) {
            return statement
        }

        // A Find action's call ends in a 'where' clause, which its own form writes.
        if let find {
            var statement = find.statement(with: entered, takenNames: takenNames)
            if let variable = Self.resultVariable(from: resultName, avoiding: takenNames) {
                statement.text = "const \(variable) = " + statement.text
            }
            return statement
        }

        // Typed list items become a variable on the line above the call, named so it never clashes with one already in the code.
        var preamble: [String] = []

        let entries = params.map { param -> (param: CatalogParam, raw: String?, items: [String]) in
            var raw = entered[param.name] ?? ""
            var items: [String] = []

            if param.isRepeatingText {
                items = CatalogParam.listItems(from: entered["\(param.name)#items"] ?? "")
            } else if param.takesTypedList, entered["\(param.name)#mode"] == "items" {
                let typed = CatalogParam.listItems(from: entered["\(param.name)#items"] ?? "")
                if !typed.isEmpty {
                    let variable = CatalogParam.freeListName(avoiding: takenNames)
                    preamble.append("\(variable) = \(CatalogParam.listLiteral(of: typed))")
                    raw = variable
                }
            }

            return (param, raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : raw, items)
        }

        // How one value of a slot is written.
        func written(_ param: CatalogParam, _ raw: String) -> String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if Self.wholeVariableFields.contains("\(name).\(param.name)"), takenNames.contains(trimmed) || EditorVariables.builtIns.contains(trimmed) {
                return trimmed
            }

            return param.encoded(raw)
        }

        var last = -1
        for (index, entry) in entries.enumerated() where entry.raw != nil || !entry.items.isEmpty || !entry.param.isOptional {
            last = index
        }

        var placeholders = 0
        let args = entries.prefix(last + 1).flatMap { entry -> [String] in
            // A repeating slot writes one argument per row.
            if !entry.items.isEmpty {
                return entry.items.map { written(entry.param, $0) }
            }
            if let raw = entry.raw {
                return [written(entry.param, raw)]
            }
            if entry.param.isOptional {
                return ["nil"]
            }

            placeholders += 1
            return [entry.param.placeholder]
        }

        var call = "\(override ?? name)(" + args.joined(separator: ", ") + ")"
        if let variable = Self.resultVariable(from: resultName, avoiding: takenNames) {
            call = "const \(variable) = " + call
        }

        return ((preamble + [call]).joined(separator: "\n"), placeholders)
    }

    // What a Find action finds, in lowercase, like "calendar events".
    var findNoun: String {
        displayName.replacingOccurrences(of: "Find ", with: "").replacingOccurrences(of: "Filter ", with: "").lowercased()
    }

    // The compiler leaves most of its own actions without a declared return type (List is one), so the catalog cannot say which actions give something back. Offering the field everywhere is harmless because it is optional.
    var canNameResult: Bool { !isVariableAction && !isControlFlowAction }

    // Only letters, digits and underscores make a name Cherri accepts, and a leading digit would not parse.
    static func cleanedResultName(_ typed: String) -> String {
        var name = String(typed.filter { $0.isLetter || $0.isNumber || $0 == "_" })
        if let first = name.first, first.isNumber {
            name = "n" + name
        }

        return name
    }

    static func resultVariable(from typed: String, avoiding taken: [String]) -> String? {
        let wanted = cleanedResultName(typed)
        guard !wanted.isEmpty else { return nil }

        // Variables come back as @name and constants as name, but either one blocks the name.
        let used = Set(taken.map { $0.hasPrefix("@") ? String($0.dropFirst()) : $0 })
        var name = wanted
        var number = 2

        while used.contains(name) {
            name = wanted + String(number)
            number += 1
        }

        return name
    }
}

extension CatalogParam {
    enum VariableStyle {
        // The variable is the whole value, like @count.
        case bare
        // The variable sits in quoted text, like "Hello {@name}".
        case inText
    }

    // How a variable is written into this field, or nil if it can't take one. The compiler refuses variables in literal fields, and options and apps are picked from their own menus.
    var variableStyle: VariableStyle? {
        guard literal != true, app != true, values?.isEmpty ?? true else { return nil }

        switch type {
        case "variable", "number", "float", "dictionary":
            return .bare
        case "text":
            return .inText
        default:
            return nil
        }
    }

    // Puts a variable into text at the cursor, or over what's selected, and says where the cursor is afterwards. A selection can be left over from text that has changed since, so it only counts if it still points inside this text.
    static func adding(_ name: String, to value: String, at selection: TextSelection?) -> (text: String, selection: TextSelection) {
        var spot = value.endIndex..<value.endIndex

        if case .selection(let range)? = selection?.indices, range.upperBound <= value.endIndex,
           let start = String.Index(range.lowerBound, within: value), let end = String.Index(range.upperBound, within: value) {
            spot = start..<end
        }

        let (text, cursor) = inserting(name, into: value, at: spot)
        return (text, TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: cursor)))
    }

    // Puts a variable into text in braces and says where the cursor goes after it. A variable already there counts as one piece: a cursor inside it moves past it, and a selection that touches it takes all of it.
    static func inserting(_ name: String, into text: String, at spot: Range<String.Index>) -> (text: String, cursor: Int) {
        var spot = spot
        for piece in text.ranges(of: /\{[^{}]*\}/) {
            let startsInside = piece.lowerBound < spot.lowerBound && spot.lowerBound < piece.upperBound
            let endsInside = piece.lowerBound < spot.upperBound && spot.upperBound < piece.upperBound

            if spot.isEmpty {
                if startsInside { spot = piece.upperBound..<piece.upperBound }
            } else if startsInside || endsInside {
                spot = min(spot.lowerBound, piece.lowerBound)..<max(spot.upperBound, piece.upperBound)
            }
        }

        let before = String(text[..<spot.lowerBound]) + "{\(name)}"
        return (before + String(text[spot.upperBound...]), before.count)
    }

    // The compiler counts the built-ins as text and dates, so a number or dictionary field refuses them.
    var takesBuiltIns: Bool {
        !["number", "float", "dictionary"].contains(type)
    }

    // The variables above the cursor that this field can hold. Anything turns into text, but a number field won't compile with a list in it.
    func fittingVariables(in codeAbove: String, returns: [String: String]) -> [String] {
        let names = EditorVariables.namesInScope(of: codeAbove)
        // An amount is a number, whatever its unit is called.
        let type = qty == true ? "number" : type
        guard ["number", "float", "dictionary"].contains(type) else { return names }

        return names.filter { name in
            guard let held = EditorVariables.heldType(of: name, in: codeAbove, returns: returns) else { return true }
            return held == type || (held == "number" && type == "float") || (held == "float" && type == "number")
        }
    }

    // How a typed value is written in Cherri: text and options in quotes, numbers, booleans and variables as typed.
    func encoded(_ raw: String) -> String {
        if qty == true {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let values, !values.isEmpty {
            return Self.quote(raw)
        }

        switch type {
        case "text", "string":
            return Self.quote(raw)
        case "rawtext":
            return "'" + raw.replacingOccurrences(of: "'", with: "\\'") + "'"
        default:
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    // The list slot of the list actions (Choose from List, Get First Item, ...) takes a variable, so typed items need one made for them.
    var takesTypedList: Bool {
        name == "list" && type == "variable" && !isOptional
    }

    // A text slot Cherri lets you repeat (List, Email Address, URL, ...) takes its values in rows.
    var isRepeatingText: Bool {
        repeats == true && (type == "text" || type == "string")
    }

    // Blank rows are dropped, because an empty entry is never what someone meant.
    nonisolated static func listItems(from text: String) -> [String] {
        text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func listLiteral(of items: [String]) -> String {
        "[" + items.map(quote).joined(separator: ", ") + "]"
    }

    static func freeListName(avoiding taken: [String]) -> String {
        var name = "@items"
        var number = 2

        while taken.contains(name) {
            name = "@items\(number)"
            number += 1
        }

        return name
    }

    private static func quote(_ value: String) -> String {
        "\"" + escaped(value) + "\""
    }

    // Text as it goes between double quotes. A backslash is doubled, or one at the end would swallow the closing quote. The ones in \n, \t and \r stay, because typing those is how someone puts a line break or a tab in a one-line field.
    nonisolated static func escaped(_ value: String) -> String {
        var written = ""
        var rest = Substring(value)

        while let character = rest.popFirst() {
            if character == "\"" {
                written += "\\\""
            } else if character == "\\" {
                written += ["n", "t", "r"].contains(rest.first) ? "\\" : "\\\\"
            } else {
                written.append(character)
            }
        }

        return written
    }
}
