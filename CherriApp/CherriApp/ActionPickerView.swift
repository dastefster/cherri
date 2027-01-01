// ===================================
// Action Picker
// v0.0.28 BUILD 2027-01-01 00:34
// Searchable list of every Cherri action. Tapping one opens its fill-in form (or inserts it straight away if it has no parameters), swiping left quick-adds starter code, swiping right stars it as a favorite, and the info button opens its help. Three cards at the top open the shortcut's name, color and icon editor, the automation triggers, and the favorites, which can be reordered on their own screen.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// PICKER
// ===================================

struct ActionPickerView: View {
    @Environment(\.accent) private var accent
    let source: String
    // Only the code above where an inserted statement will land, for the variable menus. Nil means use all of the source.
    var codeAbove: String? = nil
    let onInsert: (String) -> Void
    let onInsertValue: (String) -> Void
    let onInsertTrigger: (String) -> Void
    let onStyle: (ShortcutStyle) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var catalog: ActionCatalog?
    @State private var loadError: String?
    @State private var query = ""
    @State private var sheet: PickerSheet?
    @StateObject private var favorites = FavoritesStore()
    @State private var editMode: EditMode = .inactive
    // The picker's copy of the source is a snapshot, so the card shows a change made from here straight away.
    @State private var styleOverride: ShortcutStyle?
    @State private var showsAutomations = false
    @State private var showsFavorites = false

    var body: some View {
        NavigationStack {
            Group {
                if let catalog {
                    list(for: catalog)
                } else if let loadError {
                    Text(loadError)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.red)
                        .padding()
                } else {
                    ProgressView("Loading actions…")
                }
            }
            .navigationTitle("Actions")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .searchable(text: $query, prompt: "Search actions")
            .navigationDestination(isPresented: $showsAutomations) {
                AutomationsView(triggers: catalog?.triggers ?? []) { present(.trigger($0)) }
            }
            .navigationDestination(isPresented: $showsFavorites) {
                favoritesScreen
            }
            // Leaving the screen, or removing the last favorite, ends reordering.
            .onChange(of: showsFavorites) { _, _ in editMode = .inactive }
            .onChange(of: starredActions.isEmpty) { _, empty in
                if empty { editMode = .inactive }
            }
        }
        .dismissesKeyboard()
        .task { await load() }
        .sheet(item: $sheet) { destination in
            switch destination {
            case .help(let action):
                ActionHelpView(action: action) { value in
                    onInsertValue(value)
                    dismiss()
                }
            case .form(let action):
                ActionFormView(action: action, related: modelActions, source: source, codeAbove: codeAbove ?? source, apps: catalog?.apps ?? [], returns: catalog?.returns ?? [:]) { text in
                    onInsert(text)
                    dismiss()
                }
            case .trigger(let trigger):
                TriggerFormView(trigger: trigger, schedule: catalog?.schedule ?? CatalogSchedule(), apps: catalog?.apps ?? []) { line in
                    onInsertTrigger(line)
                    dismiss()
                }
            case .style:
                ShortcutStyleSheet(style: currentStyle) { newStyle in
                    styleOverride = newStyle
                    onStyle(newStyle)
                }
            }
        }
    }

    // ===================================
    // LIST
    // ===================================

    // What Use Model's form switches between.
    private var modelActions: [CatalogAction] {
        catalog?.actions.filter { ModelActions.includes($0.name) } ?? []
    }

    private func list(for catalog: ActionCatalog) -> some View {
        let search = query.trimmingCharacters(in: .whitespaces).lowercased()
        let sections = catalog.categories.compactMap { category -> (CatalogCategory, [CatalogAction])? in
            let matches = catalog.actions.filter { $0.category == category.id && !$0.isRetired && $0.foldedInto == nil && !ActionVariants.isAlternate($0.name) && (search.isEmpty || $0.matches(search)) }
            return matches.isEmpty ? nil : (category, matches)
        }

        let foundTriggers = search.isEmpty ? [] : catalog.triggers.filter { $0.matches(search) }

        return List {
            if showsStyleCard(for: search) {
                Section {
                    styleCard
                    // A search finds the triggers and starred actions themselves, so it doesn't need the ways in.
                    if search.isEmpty {
                        automationsCard
                        favoritesCard
                    }
                }
                .listRowSeparator(.hidden)
            }

            if !foundTriggers.isEmpty {
                Section("Automations") {
                    ForEach(foundTriggers) { trigger in
                        TriggerRow(trigger: trigger) { present(.trigger(trigger)) }
                    }
                }
            }

            ForEach(sections, id: \.0.id) { section in
                Section(section.0.title) {
                    ForEach(section.1) { action in
                        actionRow(for: action)
                    }
                }
            }
        }
        // White rows on the pale default page barely show their edges in light mode, so the page behind them is a step darker there.
        .scrollContentBackground(colorScheme == .light ? .hidden : .automatic)
        .background(colorScheme == .light ? Color(UIColor.systemGray5) : Color.clear)
        // Only while this list is in front, so a star on the Favorites screen isn't felt twice.
        .sensoryFeedback(.selection, trigger: favorites.names) { _, _ in !showsFavorites }
    }

    // ===================================
    // FAVORITES
    // ===================================

    // How far a favorite's card sits inside its row, on every side. Also the gap between neighbors is twice this.
    private static let favoriteCardInset: CGFloat = 6

    private var starredActions: [CatalogAction] {
        catalog?.starred(favorites.names) ?? []
    }

    // Always there, because with nothing starred it leads to how to star something.
    private var favoritesCard: some View {
        Button {
            showsFavorites = true
        } label: {
            PickerCard(title: "Favorites", subtitle: starredActions.isEmpty ? "No favorites yet" : nil, symbol: PickerIcons.favorites)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Color.clear)
    }

    private var favoritesScreen: some View {
        Group {
            if starredActions.isEmpty {
                FavoritesHowTo(example: catalog?.actions.first { $0.displayName == FavoritesHowTo.exampleTitle })
            } else {
                favoritesList
            }
        }
        .scrollContentBackground(colorScheme == .light ? .hidden : .automatic)
        .background(colorScheme == .light ? Color(UIColor.systemGray5) : Color.clear)
        .navigationTitle("Favorites")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if !starredActions.isEmpty {
                    Button {
                        withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                    } label: {
                        // Without this the two titles cross-fade on top of each other while the button resizes.
                        Text(editMode.isEditing ? "Done" : "Edit Favorites")
                            .contentTransition(.identity)
                            .transaction { $0.animation = nil }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: favorites.names)
    }

    private var favoritesList: some View {
        let actions = starredActions

        return List {
            ForEach(actions) { action in
                actionRow(for: action)
                    // Matches the inset on the card behind it, so the text keeps the same distance from the card's edge.
                    .padding(.horizontal, Self.favoriteCardInset)
                    .padding(.vertical, Self.favoriteCardInset)
                    // Swipe-to-delete would fight Quick Add, so removing is only offered while editing.
                    .deleteDisabled(!editMode.isEditing)
            }
            .onMove { offsets, destination in
                favorites.move(visible: actions.map(\.name), from: offsets, to: destination)
            }
            .onDelete { offsets in
                favorites.remove(visible: actions.map(\.name), at: offsets)
            }
            // Each favorite is its own rounded card. The list clips a row's outer corners by its position, with a bigger radius than ours, and a lifted row keeps that clip. The card sits a few points inside the row so the clip never reaches it, which leaves all four corners the same.
            .listRowBackground(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(FavoritesStore.rowBackground)
                    .padding(Self.favoriteCardInset)
            )
            .listRowSeparator(.hidden)
        }
        .environment(\.editMode, $editMode)
    }

    // ===================================
    // ACTION ROW
    // ===================================

    // Tapping only ever inserts. Starring lives on a swipe and the long-press menu, away from anything small to miss.
    private func actionRow(for action: CatalogAction) -> some View {
        let isFavorite = favorites.contains(action.name)
        let editing = editMode.isEditing

        return HStack(spacing: 12) {
            Button {
                if !editing { choose(action) }
            } label: {
                row(for: action)
            }
            .buttonStyle(.plain)

            if !editing {
                Button {
                    present(.help(action))
                } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .foregroundStyle(.tint)
                }
                .buttonStyle(.plain)
            }
        }
        .swipeActions(edge: .trailing) {
            // A glyph in the label is what makes iOS draw it as a round button with the title underneath, like Favorite.
            Button {
                onInsert(action.insertionText)
                dismiss()
            } label: {
                Label("Quick Add", systemImage: "bolt.fill")
            }
            .tint(accent.fill)
        }
        // No full swipe, so a long drag can't star something by accident.
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                favorites.toggle(action.name)
            } label: {
                Label(isFavorite ? "Unfavorite" : "Favorite", systemImage: isFavorite ? "star.slash" : "star.fill")
            }
            .tint(FavoritesStore.tint)
        }
        .contextMenu {
            Button {
                favorites.toggle(action.name)
            } label: {
                Label(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "star.slash" : "star")
            }

            Button {
                present(.help(action))
            } label: {
                Label("Help", systemImage: "info.circle")
            }
        }
    }

    // ===================================
    // STYLE CARD
    // ===================================

    private var currentStyle: ShortcutStyle {
        styleOverride ?? ShortcutStyleEditor.parse(source)
    }

    // Shown on the plain list, and when the search is heading toward name, color or icon.
    private func showsStyleCard(for search: String) -> Bool {
        guard !search.isEmpty else { return true }
        return ["name", "color", "colour", "icon", "glyph", "style"].contains { $0.hasPrefix(search) }
    }

    // Filled and outlined in the accent color so it reads as different from the action rows in both light and dark mode.
    private var styleCard: some View {
        let style = currentStyle

        return Button {
            present(.style)
        } label: {
            HStack(spacing: 12) {
                ShortcutIconTile(colorName: style.color, glyphName: style.glyph, size: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Name, color and icon")
                        .font(.headline)
                    Text(style.displayName)
                        .font(.subheadline)
                        .foregroundStyle(Color.helperText)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(accent.fill.opacity(colorScheme == .dark ? 0.12 : 0.18)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(accent.fill.opacity(0.7), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Color.clear)
    }

    private var automationsCard: some View {
        Button {
            showsAutomations = true
        } label: {
            PickerCard(title: "Automations", symbol: PickerIcons.automations)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Color.clear)
    }

    private func row(for action: CatalogAction) -> some View {
        HStack(spacing: 12) {
            if let symbol = PickerIcons.actions[action.name] {
                PickerIcon(symbol: symbol)
            }

            ActionRowText(action: action)
        }
    }

    // ===================================
    // CHOOSE
    // ===================================

    // The search field keeps focus when a sheet opens over it, and a sheet with no text field of its own has nothing that can dismiss that keyboard, so it is dropped first.
    private func present(_ destination: PickerSheet) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sheet = destination
    }

    // An action with parameters opens its form; one without is inserted straight away.
    private func choose(_ action: CatalogAction) {
        if action.params.isEmpty {
            onInsert(action.insertionText)
            dismiss()
        } else {
            present(.form(action))
        }
    }

    // ===================================
    // LOAD
    // ===================================

    private func load() async {
        guard catalog == nil else { return }

        do {
            catalog = try await Task.detached(priority: .userInitiated) {
                try ActionCatalog.load().addingControlFlowActions().addingVariableActions()
            }.value
            favorites.fold(Dictionary(uniqueKeysWithValues: (catalog?.actions ?? []).compactMap { action in
                action.foldedInto.map { (action.name, $0) }
            }))
        } catch {
            loadError = error.localizedDescription
        }
    }
}

// ===================================
// ROW TEXT
// ===================================

// An action's name, code and description. The favorites how-to draws its demo row with it too.
struct ActionRowText: View {
    let action: CatalogAction

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(action.displayName)
                .font(.body)
            if action.isDeprecated {
                Text("Deprecated, still works for now")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
            }
            Text(action.listSubtitle)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Color.helperText)
            if let description = action.shownDescription, !description.isEmpty {
                Text(description.withCodeWords)
                    .font(.caption)
                    .foregroundStyle(Color.helperText)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// ===================================
// SHEETS
// ===================================

// One sheet slot for both destinations, because two item sheets on the same view fight each other.
private enum PickerSheet: Identifiable {
    case help(CatalogAction)
    case form(CatalogAction)
    case trigger(CatalogTrigger)
    case style

    var id: String {
        switch self {
        case .help(let action):
            return "help-\(action.name)"
        case .form(let action):
            return "form-\(action.name)"
        case .trigger(let trigger):
            return "trigger-\(trigger.id)"
        case .style:
            return "style"
        }
    }
}


// ===================================
// KEYBOARD DISMISSAL
// ===================================

// While the keyboard is up, a downward drag should bring it down instead of dragging the whole sheet away, and a tap on anything that is not a text input should drop it. Once the keyboard is down the sheet closes with a swipe as usual.
private struct KeyboardDismissing: ViewModifier {
    @State private var keyboardUp = false

    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(keyboardUp)
            .scrollDismissesKeyboard(.interactively)
            .background(TapToDismissKeyboard())
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardUp = false
            }
    }
}

extension View {
    func dismissesKeyboard() -> some View {
        modifier(KeyboardDismissing())
    }
}

// A control that edits a text field (like the plus/minus button on a number) reports its frame here, so tapping it does not drop the keyboard the person is still typing on.
enum KeyboardKeepers {
    static var frame: CGRect = .zero
}

// SwiftUI has no "tap anywhere else" hook, so this watches taps on the window. It never swallows a tap (buttons and toggles still do their job), and it ignores taps on a text field or text view so tapping from one field to another just moves focus.
private struct TapToDismissKeyboard: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {}

    static func dismantleUIView(_ uiView: AnchorView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window {
                coordinator?.attach(to: window)
            } else {
                coordinator?.detach()
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private let recognizer = UITapGestureRecognizer()
        private weak var window: UIWindow?

        override init() {
            super.init()
            recognizer.addTarget(self, action: #selector(tapped))
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
        }

        func attach(to window: UIWindow) {
            guard self.window !== window else { return }
            detach()
            window.addGestureRecognizer(recognizer)
            self.window = window
        }

        func detach() {
            window?.removeGestureRecognizer(recognizer)
            window = nil
        }

        @objc private func tapped() {
            window?.endEditing(true)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // A little slack around the frame, because fingers land on edges.
            if KeyboardKeepers.frame != .zero, KeyboardKeepers.frame.insetBy(dx: -6, dy: -6).contains(touch.location(in: nil)) {
                return false
            }

            var view = touch.view
            while let current = view {
                if current is UITextField || current is UITextView { return false }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
