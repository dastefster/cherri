// ===================================
// Automations
// v0.0.5 BUILD 2026-12-31 23:44
// The action picker's Automations screen: every trigger under the same headings Shortcuts uses, each with its icon. Tapping one opens a form with its menus and a live preview of the #trigger line it adds to the top of the code.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// CARD
// ===================================

// Shaped like the "Name, color and icon" card at the top of the picker, but on the normal row color and outlined in its icon's color. Automations and Favorites both use it.
struct PickerCard: View {
    let title: String
    var subtitle: String? = nil
    let symbol: PickerSymbol

    var body: some View {
        HStack(spacing: 12) {
            PickerIcon(symbol: symbol, font: .title, width: 44)
                .frame(height: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.helperText)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(symbol.color)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(UIColor.secondarySystemGroupedBackground)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(symbol.color.opacity(0.7), lineWidth: 1.5))
        .contentShape(Rectangle())
    }
}

// ===================================
// SCREEN
// ===================================

struct AutomationsView: View {
    let triggers: [CatalogTrigger]
    let onChoose: (CatalogTrigger) -> Void

    @Environment(\.colorScheme) private var colorScheme

    // In the order the catalog lists them, which is the order Shortcuts uses.
    private var categories: [String] {
        var seen = Set<String>()
        return triggers.map(\.category).filter { seen.insert($0).inserted }
    }

    var body: some View {
        List {
            // Only the people it affects see this. The Guide says it for everyone.
            if #unavailable(iOS 27.0) {
                Section {
                    Label("Automations written in code need iOS 27 or later. You can add one here, but it won't run on this iPhone yet.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }

            ForEach(categories, id: \.self) { category in
                Section {
                    ForEach(triggers.filter { $0.category == category }) { trigger in
                        TriggerRow(trigger: trigger) { onChoose(trigger) }
                    }
                } header: {
                    Text(category)
                } footer: {
                    if category == "Focus" {
                        Text("A Focus has to be set up in Settings on your phone before its automation can run.")
                            .foregroundStyle(Color.helperText)
                    }
                }
            }
        }
        .scrollContentBackground(colorScheme == .light ? .hidden : .automatic)
        .background(colorScheme == .light ? Color(UIColor.systemGray5) : Color.clear)
        .navigationTitle("Automations")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TriggerRow: View {
    let trigger: CatalogTrigger
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let symbol = PickerIcons.triggers[trigger.id] {
                    PickerIcon(symbol: symbol)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(trigger.title)
                        .font(.body)
                    Text(trigger.example)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Color.helperText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// ===================================
// NOTE
// ===================================

// What code can't do for the person. The same look everywhere, so it's easy to spot.
struct PickYourselfNote: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
                .font(.subheadline)
        } icon: {
            Image(systemName: "hand.tap.fill")
                .foregroundStyle(.orange)
        }
    }
}

// ===================================
// FORM
// ===================================

struct TriggerFormView: View {
    let trigger: CatalogTrigger
    let schedule: CatalogSchedule
    let apps: [CatalogApp]
    let onInsert: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String] = [:]

    var body: some View {
        let line = trigger.line(with: values)
        let blockReason = trigger.blockReason(with: values)

        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        if let symbol = PickerIcons.triggers[trigger.id] {
                            PickerIcon(symbol: symbol, font: .title2)
                        }
                        Text(trigger.summary)
                    }
                }

                ForEach(trigger.fields) { field in
                    TriggerFieldSection(field: field, schedule: schedule, apps: apps, values: $values)
                }

                if let note = trigger.note {
                    Section {
                        PickYourselfNote(text: note)
                    }
                }

                if !trigger.isUnavailable {
                    Section {
                        Text(line)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                    } header: {
                        Text("Your code")
                    } footer: {
                        VStack(alignment: .leading, spacing: 6) {
                            if let blockReason {
                                Text(blockReason)
                                    .foregroundStyle(.red)
                            }
                            Text("This goes at the top of your code. Add at least one action too, because Shortcuts can't run a trigger by itself. It adds every automation switched off, so turn it on there after you export.")
                                .foregroundStyle(Color.helperText)
                        }
                    }
                }
            }
            .scrollBounceBehavior(.always)
            .navigationTitle(trigger.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(trigger.isUnavailable ? "Close" : "Cancel") { dismiss() }
                }
                if !trigger.isUnavailable {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Insert") { onInsert(line) }
                            .disabled(blockReason != nil)
                    }
                }
            }
        }
        .dismissesKeyboard()
    }
}

// ===================================
// FIELD
// ===================================

private struct TriggerFieldSection: View {
    let field: CatalogTriggerField
    let schedule: CatalogSchedule
    let apps: [CatalogApp]
    @Binding var values: [String: String]

    var body: some View {
        if field.kind == "schedule" {
            ScheduleSections(schedule: schedule, values: $values)
        } else {
            Section {
                control
            } header: {
                // Menus and switches carry their own label.
                if ["lines", "addresses", "address", "text", "apps"].contains(field.kind) {
                    Text(field.title)
                }
            } footer: {
                if let note = field.note {
                    Text(note)
                        .foregroundStyle(Color.helperText)
                }
            }
        }
    }

    @ViewBuilder
    private var control: some View {
        switch field.kind {
        case "choice":
            Picker(field.title, selection: $values.text(field.key, or: field.defaultValue ?? "")) {
                ForEach(field.options ?? []) { option in
                    Text(option.title).tag(option.value)
                }
            }
            .pickerStyle(.menu)
        case "choices":
            MultiChoiceMenu(title: field.title, options: field.options ?? [], text: $values.text(field.key))
        case "toggle":
            Toggle(field.title, isOn: $values.flag(field.key))
        case "percent":
            percentControl
        case "timeRange":
            Toggle(field.title, isOn: $values.flag(field.key))
            if values[field.key] == "true" {
                ClockRow(title: "From", text: $values.text(field.key + ".from", or: TriggerClock.rangeStart))
                ClockRow(title: "To", text: $values.text(field.key + ".to", or: TriggerClock.rangeEnd))
            }
        case "apps":
            ChosenAppsRows(apps: apps, text: $values.text(field.key))
        case "lines", "addresses":
            ItemRowsEditor(text: $values.text(field.key), placeholder: field.prompt ?? "Item", isAddress: field.kind == "addresses")
                .padding(.vertical, 2)
        default:
            TextField(field.title, text: $values.text(field.key), prompt: Text(field.prompt ?? "Optional"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(field.kind == "address" ? .emailAddress : .default)
        }
    }

    private var percentControl: some View {
        let level = Int(values[field.key] ?? field.defaultValue ?? "") ?? 50

        return VStack(alignment: .leading, spacing: 6) {
            LabeledContent(field.title, value: "\(level)%")
            Slider(value: Binding(
                get: { Double(level) },
                set: { values[field.key] = String(Int($0.rounded())) }
            ), in: 1...100, step: 1)
            .accessibilityLabel(field.title)
        }
    }
}

// ===================================
// TIME OF DAY
// ===================================

private struct ScheduleSections: View {
    let schedule: CatalogSchedule
    @Binding var values: [String: String]

    private var event: String { values[ScheduleKeys.event] ?? "" }
    private var unit: String { ScheduleText.unit(in: values) }
    private var every: Int { ScheduleText.interval(in: values) }

    var body: some View {
        Section("When") {
            Picker("Run at", selection: $values.text(ScheduleKeys.event)) {
                Text("Time of Day").tag("")
                Text("Sunrise").tag("sunrise")
                Text("Sunset").tag("sunset")
            }
            .pickerStyle(.menu)

            if event.isEmpty {
                ClockRow(title: "Time", text: $values.text(ScheduleKeys.clock, or: TriggerClock.start))
            } else {
                Picker("How close", selection: $values.text(ScheduleKeys.offset)) {
                    Text("At \(event)").tag("")
                    ForEach(["before", "after"], id: \.self) { side in
                        Section {
                            ForEach(schedule.offsets) { offset in
                                Text("\(offset.title) \(side)").tag("\(offset.value) \(side)")
                            }
                        }
                    }
                }
                .pickerStyle(.menu)
            }
        }

        Section("Repeat") {
            Picker("Repeat", selection: $values.text(ScheduleKeys.unit, or: "day")) {
                ForEach(schedule.units) { unit in
                    Text(unit.title).tag(unit.value)
                }
            }
            .pickerStyle(.menu)

            Stepper(value: Binding(get: { every }, set: { values[ScheduleKeys.every] = String($0) }), in: 1...99) {
                Text(every == 1 ? "Every \(unit)" : "Every \(every) \(unit)s")
            }

            switch unit {
            case "week":
                MultiChoiceMenu(title: "On", options: schedule.weekdays, text: $values.text(ScheduleKeys.weekdays))
            case "month":
                Picker("On", selection: $values.text(ScheduleKeys.positioned)) {
                    Text("Days of the month").tag("")
                    Text("A day like the first Monday").tag("true")
                }
                .pickerStyle(.menu)

                if ScheduleText.isPositioned(values) {
                    positionMenus
                } else {
                    MultiChoiceMenu(title: "Days", options: Self.monthDays, text: $values.text(ScheduleKeys.monthDays))
                }
            case "year":
                MultiChoiceMenu(title: "In", options: schedule.months, text: $values.text(ScheduleKeys.months))
                Toggle("On a day like the first Monday", isOn: $values.flag(ScheduleKeys.positioned))
                if ScheduleText.isPositioned(values) { positionMenus }
            default:
                EmptyView()
            }
        }
    }

    private static let monthDays = (1...31).map { CatalogOption(value: String($0), title: String($0)) }

    @ViewBuilder
    private var positionMenus: some View {
        Picker("Which", selection: $values.text(ScheduleKeys.position, or: "first")) {
            ForEach(schedule.positions) { Text($0.title).tag($0.value) }
        }
        .pickerStyle(.menu)

        Picker("Day", selection: $values.text(ScheduleKeys.dayKind, or: "day")) {
            ForEach(schedule.dayKinds) { Text($0.title).tag($0.value) }
        }
        .pickerStyle(.menu)
    }
}

// ===================================
// CONTROLS
// ===================================

struct ClockRow: View {
    let title: String
    @Binding var text: String

    var body: some View {
        DatePicker(title, selection: Binding(
            get: { TriggerClock.date(from: text) },
            set: { text = TriggerClock.text(from: $0) }
        ), displayedComponents: .hourAndMinute)
    }
}

// A menu that takes several choices. It stays open while they're tapped.
struct MultiChoiceMenu: View {
    let title: String
    let options: [CatalogOption]
    // One value per line, always in the menu's order.
    @Binding var text: String

    private var chosen: Set<String> { Set(CatalogParam.listItems(from: text)) }

    var body: some View {
        HStack {
            Text(title)
            Spacer()

            Menu {
                ForEach(options) { option in
                    Toggle(option.title, isOn: Binding(
                        get: { chosen.contains(option.value) },
                        set: { isOn in
                            var next = chosen
                            if isOn { next.insert(option.value) } else { next.remove(option.value) }
                            text = options.map(\.value).filter { next.contains($0) }.joined(separator: "\n")
                        }
                    ))
                }
            } label: {
                HStack(spacing: 4) {
                    Text(summary)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                }
            }
            .menuActionDismissBehavior(.disabled)
            .accessibilityLabel("\(title), \(summary)")
        }
    }

    private var summary: String {
        let titles = options.filter { chosen.contains($0.value) }.map(\.title)
        return titles.isEmpty ? "Choose" : titles.joined(separator: ", ")
    }
}

// The apps picked so far, and the button that opens the App Store search.
struct ChosenAppsRows: View {
    let apps: [CatalogApp]
    @Binding var text: String
    @State private var choosing = false

    private var chosen: [String] { CatalogParam.listItems(from: text) }

    var body: some View {
        ForEach(chosen, id: \.self) { id in
            HStack(spacing: 10) {
                Button {
                    text = chosen.filter { $0 != id }.joined(separator: "\n")
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.red)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove \(id)")

                Text(apps.first { $0.name == id }?.title ?? id)
                    .lineLimit(1)
            }
        }

        Button {
            choosing = true
        } label: {
            Label(chosen.isEmpty ? "Choose Apps" : "Add More", systemImage: "magnifyingglass")
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $choosing) {
            AppPickerView(apps: apps, allowsSeveral: true, chosen: Binding(
                get: { chosen },
                set: { text = $0.joined(separator: "\n") }
            ))
        }
    }
}

// ===================================
// BINDINGS
// ===================================

// Forms keep every answer in one dictionary, so the live preview sees them all.
extension Binding where Value == [String: String] {
    func text(_ key: String, or fallback: String = "") -> Binding<String> {
        Binding<String>(
            get: { wrappedValue[key] ?? fallback },
            set: { wrappedValue[key] = $0 }
        )
    }

    func flag(_ key: String) -> Binding<Bool> {
        Binding<Bool>(
            get: { wrappedValue[key] == "true" },
            set: { wrappedValue[key] = $0 ? "true" : "" }
        )
    }
}
