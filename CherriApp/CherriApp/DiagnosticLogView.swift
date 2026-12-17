// ===================================
// Diagnostic Log View
// v0.0.3 BUILD 2026-12-17 06:28
// Read-only viewer for the app's Diagnostic Log, reached from Settings: compact monospaced rows (time, level, category, message) oldest to newest, opened scrolled to the latest line, with an All / Problems / Errors filter, long errors folded until asked for, a Share button, and a Report an Issue button. There is no pause or clear on purpose: it is the app's own log, trimmed automatically.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// LOG SCREEN
// ===================================

struct DiagnosticLogView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [DiagnosticEntry] = []
    @State private var filter = Filter.all
    @State private var showingReport = false

    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        // Warnings and errors together, since a warning is usually the first sign of the error that follows.
        case problems = "Problems"
        case errors = "Errors"

        var id: String { rawValue }
    }

    private var shown: [DiagnosticEntry] {
        switch filter {
        case .all: entries
        case .problems: entries.filter { $0.logLevel == .warning || $0.logLevel == .error }
        case .errors: entries.filter { $0.logLevel == .error }
        }
    }

    // The most recent error in the log, in full, so the report sheet can show and send all of it.
    private var latestError: String? {
        entries.last(where: { $0.logLevel == .error })?.message
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $filter) {
                ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.bottom, 8)

            ScrollViewReader { proxy in
                ScrollView {
                    // A plain VStack, not a lazy one: a lazy stack guesses at the height of rows it hasn't drawn, and when a row grew (Show all) the guess shifted and threw the scroll position to the bottom. 500 short rows is nothing for a plain stack.
                    VStack(alignment: .leading, spacing: 0) {
                        Text("This log stays on your device. It records what the app did (compile, export, signing, import), never your shortcut's contents. It keeps the last 500 lines or 24 hours, and only leaves your phone if you send a report.")
                            .font(.caption)
                            .foregroundStyle(Color.helperText)
                            .padding(.horizontal)
                            .padding(.bottom, 12)

                        if shown.isEmpty {
                            Text(entries.isEmpty
                                 ? "Nothing logged yet. Compile, export or import something and it shows up here."
                                 : "Nothing matches this filter.")
                                .font(.footnote)
                                .foregroundStyle(Color.helperText)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        }

                        ForEach(shown) { entry in
                            DiagnosticRow(entry: entry) {
                                keepInView(entry.id, proxy)
                            }
                        }

                        // Anchor for jumping to the newest line.
                        Color.clear.frame(height: 1).id("bottom")
                    }
                }
                .refreshable { entries = DiagnosticLog.read() }
                .onAppear {
                    entries = DiagnosticLog.read()
                    jumpToBottom(proxy)
                }
                .onChange(of: filter) { jumpToBottom(proxy) }
                .onChange(of: scenePhase) {
                    if scenePhase == .active { entries = DiagnosticLog.read() }
                }
            }
        }
        .padding(.top, 8)
        .navigationTitle("Diagnostic Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: DiagnosticLog.text(of: shown)) {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(shown.isEmpty)
                .accessibilityLabel("Share Log")
            }
        }
        .safeAreaInset(edge: .bottom) {
            // Opens the in-app report sheet with the latest error from the log.
            Button { showingReport = true } label: {
                Label("Report an Issue", systemImage: "flag.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("CherriPurpleText"))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Color("CherriPurpleText").opacity(0.15)))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .sheet(isPresented: $showingReport) {
            ReportSheet(context: ReportContext(error: latestError))
        }
    }

    // After a row is folded or unfolded, put its top back at the top of the screen so the log never wanders off from the line being read.
    private func keepInView(_ id: UUID, _ proxy: ScrollViewProxy) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            proxy.scrollTo(id, anchor: .top)
        }
    }

    // Waits a beat so the rows exist before the scroll is asked for.
    private func jumpToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }
}

// ===================================
// ROW
// ===================================

// One line per entry, colored by part, so a whole failed export fits on a screen. Warnings and errors get a faint tint behind them so they stand out while scrolling.
private struct DiagnosticRow: View {
    let entry: DiagnosticEntry
    // Called after the row folds or unfolds, so the screen can keep it in view.
    let onToggle: () -> Void
    @State private var expanded = false

    private static let foldedLines = 6
    private static let foldedLength = 400

    private var isFoldable: Bool {
        entry.message.count > Self.foldedLength
            || entry.message.split(separator: "\n", omittingEmptySubsequences: false).count > Self.foldedLines
    }

    // Time, level and category in their own colors, then the message. The words are padded so the columns line up, which only works because the font is monospaced.
    private var line: AttributedString {
        let level = entry.logLevel

        var time = AttributedString(DiagnosticLog.clock(entry.date) + " ")
        time.foregroundColor = Color.secondary

        var word = AttributedString(level.shortWord.padding(toLength: 5, withPad: " ", startingAt: 0) + " ")
        word.foregroundColor = level.tint

        var category = AttributedString(entry.category.padding(toLength: 7, withPad: " ", startingAt: 0) + " ")
        category.foregroundColor = Color("CherriPurpleText")

        return time + word + category + AttributedString(entry.message)
    }

    var body: some View {
        let level = entry.logLevel

        VStack(alignment: .leading, spacing: 4) {
            Text(line)
                .font(.system(.caption, design: .monospaced))
                .lineLimit(isFoldable && !expanded ? Self.foldedLines : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

            if isFoldable {
                // Borderless so the whole row doesn't take the tap.
                Button(expanded ? "Show less" : "Show all") {
                    expanded.toggle()
                    onToggle()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 5)
        .background(level == .warning || level == .error ? level.tint.opacity(0.10) : Color.clear)
    }
}
