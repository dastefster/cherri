// ===================================
// Intent Log View
// v0.0.1 BUILD 2026-12-02 05:30
// Spike viewer for the Shortcuts action log: newest first, with the gap since the previous line so per-step latency is easy to read.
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

    // Newest first, each paired with how long after the line before it (older) it was written.
    private var rows: [(entry: IntentLogEntry, gap: TimeInterval?)] {
        var result: [(IntentLogEntry, TimeInterval?)] = []
        for (index, entry) in entries.enumerated() {
            let gap = index > 0 ? entry.date.timeIntervalSince(entries[index - 1].date) : nil
            result.append((entry, gap))
        }
        return result.reversed()
    }

    var body: some View {
        List {
            if entries.isEmpty {
                Text("Nothing logged yet. Run a shortcut that uses Log Step, then come back.")
                    .foregroundStyle(.secondary)
            } else {
                Section("\(entries.count) lines") {
                    ForEach(rows, id: \.entry.id) { row in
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
