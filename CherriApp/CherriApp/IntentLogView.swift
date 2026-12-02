// ===================================
// Intent Log View
// v0.0.3 BUILD 2026-12-02 15:45
// Viewer for the Log Step action's log, reached from Settings: one block per shortcut run, newest first, with the gap since the previous line so per-step latency is easy to read.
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
        // Newest first, like the runs themselves.
        let rows: [Row]
    }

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
            return Run(id: first.id, start: first.date, duration: last.date.timeIntervalSince(first.date), rows: rows.reversed())
        }
    }

    private func title(for run: Run) -> String {
        let when = run.start.formatted(.dateTime.month(.abbreviated).day().hour().minute().second())
        let count = run.rows.count
        let span = run.duration.formatted(.number.precision(.fractionLength(2)))
        return "\(when) · \(count) \(count == 1 ? "line" : "lines") · \(span) s"
    }

    var body: some View {
        List {
            if entries.isEmpty {
                Text("Add a Log Step action to a shortcut, run it, and its lines show up here.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(runs) { run in
                    Section(title(for: run)) {
                        ForEach(run.rows, id: \.entry.id) { row in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.entry.message)
                                HStack {
                                    Text(row.entry.date.formatted(.dateTime.hour().minute().second().secondFraction(.fractional(3))))
                                    if let gap = row.gap {
                                        Text("+\(gap.formatted(.number.precision(.fractionLength(2)))) s")
                                    }
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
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
