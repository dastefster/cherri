// ===================================
// Log Card View
// v0.0.2 BUILD 2026-12-02 17:20
// One line of the Shortcut Log: a header with the level, the gap and the time, and the message in its own card, folded to a few lines until you ask for the rest.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// SHARE TEXT
// ===================================

extension IntentLogEntry {
    // What Share sends: when and at what level, then the message. Copy sends the message alone, since that's usually what gets pasted.
    var shareText: String {
        let when = date.formatted(.dateTime.month(.abbreviated).day().hour().minute().second())
        return "\(when) · \(logLevel.title)\n\(message)"
    }
}

// ===================================
// LEVEL COLOR
// ===================================

extension LogLevel {
    // Display only, so it can change freely.
    var tint: Color {
        switch self {
        case .info: .blue
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}

// ===================================
// CARD
// ===================================

// The header sits on the page and the message gets its own card, so a long message reads as a block of its own.
struct LogCard: View {
    let entry: IntentLogEntry
    // How long after the line before it this one was written. Nil for the first line of a run.
    let gap: TimeInterval?

    // Messages longer than this fold up, so one big dump doesn't push the rest of the run off the screen.
    private static let foldedLines = 6

    @State private var expanded = false
    @State private var lineCount = 0

    private var isFoldable: Bool {
        lineCount > Self.foldedLines
    }

    var body: some View {
        let level = entry.logLevel

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: level.symbolName)
                    .foregroundStyle(level.tint)
                Text(level.title)
                    .fontWeight(.semibold)
                    .foregroundStyle(level.tint)
                Spacer(minLength: 8)
                Group {
                    if let gap {
                        Text("+\(gap.formatted(.number.precision(.fractionLength(2)))) s")
                    }
                    Text(entry.date.formatted(.dateTime.hour().minute().second().secondFraction(.fractional(3))))
                }
                .foregroundStyle(.secondary)
            }
            .font(.caption.monospacedDigit())

            VStack(alignment: .leading, spacing: 10) {
                LogMessageText(
                    text: entry.message,
                    lineLimit: expanded ? nil : Self.foldedLines,
                    lineCount: $lineCount
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                if isFoldable {
                    // Borderless, or the whole list row would take the tap.
                    Button {
                        expanded.toggle()
                    } label: {
                        Text(expanded ? "Show less" : "Show all \(lineCount) lines")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
