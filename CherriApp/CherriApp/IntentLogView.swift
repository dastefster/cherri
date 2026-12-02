// ===================================
// Intent Log View
// v0.0.5 BUILD 2026-12-02 16:35
// Viewer for the Log Step action's log, reached from Settings: one block per shortcut run, newest first, each line a card showing its level, its time and the gap since the previous line, with a search bar that narrows the lines.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// LOG LIST
// ===================================

struct IntentLogView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [IntentLogEntry] = []
    @State private var confirmingClear = false
    @State private var query = ""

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

    // Search narrows the lines inside each run instead of regrouping, so the gaps stay the real ones from the unfiltered log.
    private var visibleRuns: [Run] {
        guard !trimmedQuery.isEmpty else { return runs }

        return runs.compactMap { run in
            let matches = run.rows.filter { $0.entry.message.localizedCaseInsensitiveContains(trimmedQuery) }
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

    private static func color(for level: LogLevel) -> Color {
        switch level {
        case .info: .blue
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }

    // ===================================
    // CARD
    // ===================================

    // The header sits on the page and the message gets its own card, so a long message reads as a block of its own.
    private func card(for row: Row) -> some View {
        let level = row.entry.logLevel
        let tint = Self.color(for: level)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: level.symbolName)
                    .foregroundStyle(tint)
                Text(level.title)
                    .fontWeight(.semibold)
                    .foregroundStyle(tint)
                Spacer(minLength: 8)
                Group {
                    if let gap = row.gap {
                        Text("+\(gap.formatted(.number.precision(.fractionLength(2)))) s")
                    }
                    Text(row.entry.date.formatted(.dateTime.hour().minute().second().secondFraction(.fractional(3))))
                }
                .foregroundStyle(.secondary)
            }
            .font(.caption.monospacedDigit())

            Text(row.entry.message)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    // ===================================
    // BODY
    // ===================================

    var body: some View {
        List {
            ForEach(visibleRuns) { run in
                Section {
                    ForEach(run.rows, id: \.entry.id) { row in
                        card(for: row)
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
                ContentUnavailableView.search(text: trimmedQuery)
            }
        }
        .searchable(text: $query, prompt: "Search the log")
        .navigationTitle("Shortcut Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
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
        .onAppear { entries = IntentLogStore.read() }
        // Coming back from Shortcuts is the normal way to look at this, so reload then too.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { entries = IntentLogStore.read() }
        }
    }
}
