// ===================================
// Intent Log View
// v0.0.13 BUILD 2026-12-02 17:40
// Viewer for the Log Step action's log, reached from Settings: one block per shortcut run, newest first, each line a card showing its level, its time and the gap since the previous line, with a search bar and a level filter that narrow the lines, and a swipe on any card to copy or share it, with a short "Copied to Clipboard" toast after a copy, and a pause button that stops new lines from being logged until it is resumed.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit

// ===================================
// LOG LIST
// ===================================

struct IntentLogView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [IntentLogEntry] = []
    @State private var confirmingClear = false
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
        // Newest first, like the runs themselves.
        let rows: [Row]
    }

    // ===================================
    // RUNS AND SEARCH
    // ===================================

    // Runs newest first, and lines newest first inside each run.
    private var runs: [Run] {
        var grouped: [[IntentLogEntry]] = []
        for entry in entries {
            if let last = grouped.last?.last, entry.date.timeIntervalSince(last.date) <= Self.runGap {
                grouped[grouped.count - 1].append(entry)
            } else {
                grouped.append([entry])
            }
        }

        return grouped.reversed().compactMap { lines in
            guard let first = lines.first, let last = lines.last else { return nil }
            let rows = lines.enumerated().map { index, entry in
                Row(entry: entry, gap: index > 0 ? entry.date.timeIntervalSince(lines[index - 1].date) : nil)
            }
            return Run(id: first.id, start: first.date, duration: last.date.timeIntervalSince(first.date), total: rows.count, rows: rows.reversed())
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
                    && (!searching || row.entry.message.localizedCaseInsensitiveContains(trimmedQuery))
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
                        LogCard(entry: row.entry, gap: row.gap)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            // A long press belongs to the text view's own selection, so the card's actions live on the swipe.
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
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
                } header: {
                    Text(title(for: run))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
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
        .navigationTitle("Shortcut Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { togglePaused() } label: {
                    Image(systemName: paused ? "play.circle" : "pause.circle")
                }
                .accessibilityLabel(paused ? "Resume Logging" : "Pause Logging")
                filterMenu
                Button(role: .destructive) { confirmingClear = true } label: {
                    Image(systemName: "trash")
                }
                .disabled(entries.isEmpty)
            }
        }
        .confirmationDialog("Clear the log?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear Log", role: .destructive) {
                IntentLogStore.clear()
                entries = []
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes every logged line. It can't be undone.")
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
