// ===================================
// Intent Log View
// v0.0.22 BUILD 2027-01-01 00:34
// Viewer for the Log Step action's log, reached from Settings: one block per shortcut run, newest first unless the sort option says oldest first, each line a card showing its level, its time and the gap since the previous line, with a search bar (messages, titles and attachment names) and a level filter that narrow the lines, and a swipe on any card to copy, share or delete it, with a short "Copied to Clipboard" toast after a copy, a pause button that stops new lines from being logged until it is resumed, a trash menu that deletes either every line or only the lines the search and level filter are showing, and a Select mode for ticking several lines and deleting them together, and an Export menu that shares the lines on screen, or the ticked ones, as a plain text or JSON file.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit

// ===================================
// LOG LIST
// ===================================

struct IntentLogView: View {
    @Environment(\.accent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [IntentLogEntry] = []
    // Set by the trash menu, and cleared when the confirmation closes either way.
    @State private var pendingDelete: BulkDelete?
    // Select mode: tapping a card ticks it instead of doing nothing, and the swipe actions step aside.
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    // Remembered between visits. Newest on top is what you want when checking the run you just did, oldest on top reads like a console.
    @AppStorage("intentLogNewestFirst") private var newestFirst = true
    @State private var query = ""
    // Every level is shown until the filter menu turns some off.
    @State private var shownLevels = Set(LogLevel.allCases)
    @State private var paused = IntentLogStore.isPaused
    @State private var showingCopied = false
    // Kept so a second copy restarts the timer instead of the first one hiding the toast early.
    @State private var hideToast: Task<Void, Never>?

    // A pause longer than this between two lines means the shortcut was run again, so a new block starts.
    // Shortcuts steps land milliseconds apart, so this only has to be longer than the slowest step you'd wait on.
    private static let runGap: TimeInterval = 5

    private struct Row {
        let entry: IntentLogEntry
        // How long after the line before it (older) this one was written. Nil for the first line of a run.
        let gap: TimeInterval?
    }

    private struct Run: Identifiable {
        let id: UUID
        let start: Date
        let duration: TimeInterval
        // Lines in the run before any search narrowed it, so the header can say "2 of 4".
        let total: Int
        // In the same direction as the runs themselves.
        let rows: [Row]
    }

    // ===================================
    // RUNS AND SEARCH
    // ===================================

    // Runs and the lines inside them both follow the sort option, so the whole screen reads in one direction.
    private var runs: [Run] {
        var grouped: [[IntentLogEntry]] = []
        for entry in entries {
            if let last = grouped.last?.last, entry.date.timeIntervalSince(last.date) <= Self.runGap {
                grouped[grouped.count - 1].append(entry)
            } else {
                grouped.append([entry])
            }
        }

        // Built oldest first, since that is the order the gaps are measured in, then turned around if the newest should be on top.
        let built: [Run] = grouped.compactMap { lines in
            guard let first = lines.first, let last = lines.last else { return nil }
            let rows = lines.enumerated().map { index, entry in
                Row(entry: entry, gap: index > 0 ? entry.date.timeIntervalSince(lines[index - 1].date) : nil)
            }
            return Run(id: first.id, start: first.date, duration: last.date.timeIntervalSince(first.date), total: rows.count, rows: rows)
        }
        guard newestFirst else { return built }

        return built.reversed().map { run in
            Run(id: run.id, start: run.start, duration: run.duration, total: run.total, rows: run.rows.reversed())
        }
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isFiltering: Bool {
        shownLevels.count != LogLevel.allCases.count
    }

    // Search and the level filter narrow the lines inside each run instead of regrouping, so the gaps stay the real ones from the unfiltered log.
    private var visibleRuns: [Run] {
        let searching = !trimmedQuery.isEmpty
        guard searching || isFiltering else { return runs }

        return runs.compactMap { run in
            let matches = run.rows.filter { row in
                shownLevels.contains(row.entry.logLevel)
                    && (!searching
                        || row.entry.message.localizedCaseInsensitiveContains(trimmedQuery)
                        || (row.entry.title?.localizedCaseInsensitiveContains(trimmedQuery) ?? false)
                        || (row.entry.attachments?.contains { $0.name.localizedCaseInsensitiveContains(trimmedQuery) } ?? false))
            }
            guard !matches.isEmpty else { return nil }
            return Run(id: run.id, start: run.start, duration: run.duration, total: run.total, rows: matches)
        }
    }

    private func title(for run: Run) -> String {
        let when = run.start.formatted(.dateTime.month(.abbreviated).day().hour().minute().second())
        let count = run.rows.count
        let lines = count == run.total
            ? "\(count) \(count == 1 ? "line" : "lines")"
            : "\(count) of \(run.total) lines"
        let span = run.duration.formatted(.number.precision(.fractionLength(2)))
        return "\(when) · \(lines) · \(span) s"
    }

    // ===================================
    // PAUSE
    // ===================================

    private func togglePaused() {
        paused.toggle()
        IntentLogStore.isPaused = paused
    }

    // Stays on screen the whole time logging is off, so nobody wonders later why a shortcut left no lines.
    private var pausedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill")
                .foregroundStyle(.orange)
            Text("Logging is paused")
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            Button("Resume") { togglePaused() }
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // ===================================
    // DELETE
    // ===================================

    // Removes lines from the file and from the list in one go. Runs are worked out from the lines' times, so taking a line out of the middle of a run can split it in two if its neighbours were more than the run gap apart.
    private func delete(_ ids: Set<UUID>) {
        IntentLogStore.delete(ids: ids)
        selected.subtract(ids)
        withAnimation { entries.removeAll { ids.contains($0.id) } }
    }

    // ===================================
    // BULK DELETE
    // ===================================

    private enum BulkDelete {
        case all
        case filtered
        case selected
    }

    // Whatever the search and level filter are showing right now, which is not the same as the whole log.
    private var filteredIDs: Set<UUID> {
        Set(visibleRuns.flatMap { $0.rows.map(\.entry.id) })
    }

    private var isNarrowed: Bool {
        isFiltering || !trimmedQuery.isEmpty
    }

    // One flag per dialog: the selection's confirmation is tied to its button, every other kind to the screen.
    private func pendingBinding(selected isSelectedKind: Bool) -> Binding<Bool> {
        Binding(
            get: {
                guard let kind = pendingDelete else { return false }
                return (kind == .selected) == isSelectedKind
            },
            set: { shown in
                if !shown, let kind = pendingDelete, (kind == .selected) == isSelectedKind {
                    pendingDelete = nil
                }
            }
        )
    }

    @ViewBuilder
    private var dialogActions: some View {
        Button(dialogButton, role: .destructive) {
            if let kind = pendingDelete { confirmDelete(kind) }
        }
        Button("Cancel", role: .cancel) {}
    }

    private func lineCountText(_ count: Int) -> String {
        "\(count) \(count == 1 ? "line" : "lines")"
    }

    private var dialogTitle: String {
        switch pendingDelete {
        case .filtered: "Delete \(lineCountText(filteredIDs.count)) shown?"
        case .selected: "Delete \(lineCountText(selectedVisibleIDs.count))?"
        default: "Clear the log?"
        }
    }

    private var dialogButton: String {
        switch pendingDelete {
        case .filtered: "Delete Filtered"
        case .selected: "Delete Selected"
        default: "Clear Log"
        }
    }

    private var dialogMessage: String {
        switch pendingDelete {
        case .filtered: "This deletes only the lines the search and filter are showing. It can't be undone."
        case .selected: "This deletes the lines you ticked. It can't be undone."
        default: "This deletes every logged line. It can't be undone."
        }
    }

    private func confirmDelete(_ kind: BulkDelete) {
        switch kind {
        case .all:
            IntentLogStore.clear()
            withAnimation { entries = [] }
            setSelecting(false)
        case .filtered:
            delete(filteredIDs)
        case .selected:
            delete(selectedVisibleIDs)
            setSelecting(false)
        }
    }

    // Only ticked lines that are still on screen count, so narrowing the filter after ticking can't delete a line you can't see.
    private var selectedVisibleIDs: Set<UUID> {
        selected.intersection(filteredIDs)
    }

    private var allVisibleSelected: Bool {
        !filteredIDs.isEmpty && filteredIDs.isSubset(of: selected)
    }

    private func setSelecting(_ on: Bool) {
        selecting = on
        selected = []
    }

    private func toggleSelected(_ id: UUID) {
        if selected.contains(id) {
            selected.remove(id)
        } else {
            selected.insert(id)
        }
    }

    private var trashMenu: some View {
        Menu {
            // Only means something while a search or level filter is narrowing the list, otherwise it would be Delete All twice.
            Button(role: .destructive) { pendingDelete = .filtered } label: {
                Label("Delete Filtered (\(filteredIDs.count))", systemImage: "line.3.horizontal.decrease.circle")
            }
            .disabled(!isNarrowed || filteredIDs.isEmpty)

            Button(role: .destructive) { pendingDelete = .all } label: {
                Label("Delete All (\(entries.count))", systemImage: "trash")
            }
        } label: {
            Image(systemName: "trash")
        }
        .accessibilityLabel("Delete")
        .disabled(entries.isEmpty)
    }

    // ===================================
    // EXPORT
    // ===================================

    // In the same order as the screen. While selecting it is only the ticked lines, otherwise whatever the search and level filter are showing, which is everything when nothing narrows it.
    private var exportEntries: [IntentLogEntry] {
        let shown = visibleRuns.flatMap { $0.rows.map(\.entry) }
        return selecting ? shown.filter { selected.contains($0.id) } : shown
    }

    private var exportMenu: some View {
        let entries = exportEntries
        let scope = selecting ? "Selected" : (isNarrowed ? "Shown" : "All")
        return Menu {
            Section("Export \(scope) (\(lineCountText(entries.count)))") {
                ShareLink(item: LogTextExport(entries: entries), preview: SharePreview("Shortcut Log.txt")) {
                    Label("Text", systemImage: "doc.plaintext")
                }
                ShareLink(item: LogJSONExport(entries: entries), preview: SharePreview("Shortcut Log.json")) {
                    Label("JSON", systemImage: "curlybraces")
                }
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
        }
        .accessibilityLabel("Export")
        .disabled(entries.isEmpty)
    }

    // ===================================
    // COPY TOAST
    // ===================================

    private func copy(_ message: String) {
        UIPasteboard.general.string = message
        UIAccessibility.post(notification: .announcement, argument: "Copied to Clipboard")

        hideToast?.cancel()
        withAnimation(.spring(duration: 0.35)) { showingCopied = true }
        hideToast = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { showingCopied = false }
        }
    }

    // A card in the middle of the screen, styled like a system alert but with no buttons, that says it worked and goes away by itself.
    // It's centered so it can't be missed, and it ignores touches so it never blocks the list while it fades.
    private var copiedToast: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 38))
                .foregroundStyle(.green)
            Text("Copied to Clipboard")
                .font(.headline)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 4)
        .allowsHitTesting(false)
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    // ===================================
    // LEVEL FILTER
    // ===================================

    // Counts come from the whole log, so the menu shows what is there before you hide anything.
    private func count(of level: LogLevel) -> Int {
        entries.filter { $0.logLevel == level }.count
    }

    private func binding(for level: LogLevel) -> Binding<Bool> {
        Binding(
            get: { shownLevels.contains(level) },
            set: { isOn in
                if isOn {
                    shownLevels.insert(level)
                } else {
                    shownLevels.remove(level)
                }
            }
        )
    }

    // The menu stays open while you tick levels, so a combination takes one visit.
    private var filterMenu: some View {
        Menu {
            ForEach(LogLevel.allCases, id: \.self) { level in
                Toggle(isOn: binding(for: level)) {
                    Label("\(level.title) (\(count(of: level)))", systemImage: level.symbolName)
                }
            }
            Divider()
            // Lives here because the toolbar is already full. It doesn't count as a filter, so the icon doesn't fill for it.
            Section("Sort") {
                Picker("Sort", selection: $newestFirst) {
                    Label("Newest First", systemImage: "arrow.down").tag(true)
                    Label("Oldest First", systemImage: "arrow.up").tag(false)
                }
                .pickerStyle(.inline)
            }
            Divider()
            Button("Show All Levels") {
                shownLevels = Set(LogLevel.allCases)
            }
            .disabled(!isFiltering)
            // Everything starts ticked, so clearing first saves unticking four rows to look at just one level.
            Button("Clear All") {
                shownLevels = []
            }
            .disabled(shownLevels.isEmpty)
        } label: {
            Image(systemName: isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .menuActionDismissBehavior(.disabled)
        .disabled(entries.isEmpty)
    }

    // ===================================
    // BODY
    // ===================================

    var body: some View {
        List {
            ForEach(visibleRuns) { run in
                Section {
                    ForEach(run.rows, id: \.entry.id) { row in
                        HStack(alignment: .top, spacing: 10) {
                            if selecting {
                                Image(systemName: selected.contains(row.entry.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selected.contains(row.entry.id) ? accent.link : .secondary)
                                    .padding(.top, 2)
                                    .accessibilityHidden(true)
                            }
                            LogCard(entry: row.entry, gap: row.gap)
                                // The message is a selectable text view that would swallow the tap, so a clear layer goes over the whole card.
                                .overlay {
                                    if selecting {
                                        Color.clear
                                            .contentShape(Rectangle())
                                            .onTapGesture { toggleSelected(row.entry.id) }
                                            .accessibilityAddTraits(selected.contains(row.entry.id) ? [.isButton, .isSelected] : .isButton)
                                            .accessibilityLabel("\(row.entry.logLevel.title) line")
                                    }
                                }
                        }
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            // A long press belongs to the text view's own selection, so the card's actions live on the swipe.
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if !selecting {
                                    // First, so it sits at the screen edge like Delete does in Mail. No full swipe, so a delete always takes a deliberate tap.
                                    Button(role: .destructive) {
                                        delete([row.entry.id])
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }

                                    Button {
                                        copy(row.entry.message)
                                    } label: {
                                        Label("Copy", systemImage: "doc.on.doc")
                                    }
                                    .tint(.blue)

                                    ShareLink(item: row.entry.shareText) {
                                        Label("Share", systemImage: "square.and.arrow.up")
                                    }
                                    .tint(.indigo)
                                }
                            }
                    }
                } header: {
                    Text(title(for: run))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        // Oldest first puts the latest lines at the bottom, so the list opens there.
        .defaultScrollAnchor(newestFirst ? .top : .bottom)
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView(
                    "No Log Yet",
                    systemImage: "list.bullet.rectangle",
                    description: Text("Add a Log Step action to a shortcut, run it, and its lines show up here.")
                )
            } else if visibleRuns.isEmpty {
                if trimmedQuery.isEmpty {
                    ContentUnavailableView {
                        Label("No Matching Lines", systemImage: "line.3.horizontal.decrease.circle")
                    } description: {
                        Text(shownLevels.isEmpty
                            ? "No levels are ticked. Pick one from the filter menu, or show them all."
                            : "None of the lines have the levels you picked.")
                    } actions: {
                        Button("Show All Levels") {
                            shownLevels = Set(LogLevel.allCases)
                        }
                    }
                } else {
                    ContentUnavailableView.search(text: trimmedQuery)
                }
            }
        }
        .overlay(alignment: .center) {
            if showingCopied {
                copiedToast
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if paused {
                pausedBanner
            }
        }
        .searchable(text: $query, prompt: "Search the log")
        .navigationTitle(selecting ? "\(selectedVisibleIDs.count) Selected" : "Shortcut Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if selecting {
                    filterMenu
                    Button("Done") { setSelecting(false) }
                        .fontWeight(.semibold)
                } else {
                    Button { togglePaused() } label: {
                        Image(systemName: paused ? "play.circle" : "pause.circle")
                    }
                    .accessibilityLabel(paused ? "Resume Logging" : "Pause Logging")
                    filterMenu
                    Button { setSelecting(true) } label: {
                        Image(systemName: "checkmark.circle")
                    }
                    .accessibilityLabel("Select")
                    .disabled(entries.isEmpty)
                    exportMenu
                    trashMenu
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button(allVisibleSelected ? "Deselect All" : "Select All") {
                    selected = allVisibleSelected ? [] : filteredIDs
                }
                .disabled(filteredIDs.isEmpty)
                Spacer()
                exportMenu
                Spacer()
                Button(selectedVisibleIDs.isEmpty ? "Delete" : "Delete (\(selectedVisibleIDs.count))", role: .destructive) {
                    pendingDelete = .selected
                }
                .disabled(selectedVisibleIDs.isEmpty)
                // On the button itself, so the confirmation opens right above it instead of at the top of the screen.
                .confirmationDialog(
                    dialogTitle,
                    isPresented: pendingBinding(selected: true),
                    titleVisibility: .visible
                ) {
                    dialogActions
                } message: {
                    Text(dialogMessage)
                }
            }
        }
        .toolbar(selecting ? .visible : .hidden, for: .bottomBar)
        // The trash menu's two confirmations hang off the screen, so they open up by the trash icon. Delete Selected has its own on its button at the bottom.
        .confirmationDialog(
            dialogTitle,
            isPresented: pendingBinding(selected: false),
            titleVisibility: .visible
        ) {
            dialogActions
        } message: {
            Text(dialogMessage)
        }
        .refreshable { entries = IntentLogStore.read() }
        .onAppear {
            entries = IntentLogStore.read()
            paused = IntentLogStore.isPaused
        }
        // Coming back from Shortcuts is the normal way to look at this, so reload then too.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                entries = IntentLogStore.read()
                paused = IntentLogStore.isPaused
            }
        }
    }
}
