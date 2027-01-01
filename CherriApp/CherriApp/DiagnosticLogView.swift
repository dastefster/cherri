// ===================================
// Diagnostic Log View
// v0.0.6 BUILD 2027-01-01 00:34
// Read-only viewer for the app's Diagnostic Log, reached from Settings: compact monospaced rows (time, level, category, message) oldest to newest, opened scrolled to the latest line, with an All / Problems / Errors filter. A line with more to read (a long error, or the code a shortcut action was given) sits on a faint gray card with a chevron and unfolds in place. Copy, Share and Report an Issue buttons. There is no pause or clear on purpose: it is the app's own log, trimmed automatically.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit

// ===================================
// LOG SCREEN
// ===================================

struct DiagnosticLogView: View {
    @Environment(\.accent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [DiagnosticEntry] = []
    @State private var filter = Filter.all
    @State private var showingReport = false
    @State private var justCopied = false
    // Where the scrolling area and the bottom bar sit on screen, so a row that just unfolded can tell whether it still fits.
    @State private var viewport: CGRect = .zero
    @State private var barTop: CGFloat = .infinity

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
                    // A plain VStack, not a lazy one: a lazy stack guesses at the height of rows it hasn't drawn, and when a row grew the guess shifted and threw the scroll position to the bottom. 500 short rows is nothing for a plain stack.
                    VStack(alignment: .leading, spacing: 0) {
                        Text("This log stays on your device. It records what the app did (compile, export, signing, import) and, for the Make Shortcut action, the code it was given, which you can open under its line. It keeps the last 500 lines or 24 hours. It only leaves your phone if you copy or share it, or send a report. Code goes along with a report only when Include my code is on, and with a copy only when you pick Copy Log with Code.")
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
                            DiagnosticRow(entry: entry) { frame in
                                keepUnfoldedRowInView(entry.id, frame, proxy)
                            }
                        }

                        // Anchor for jumping to the newest line.
                        Color.clear.frame(height: 1).id("bottom")
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { viewport = $0 }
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
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button("Copy Log", systemImage: "doc.on.doc") { copy(withCode: false) }
                    Button("Copy Log with Code", systemImage: "curlybraces") { copy(withCode: true) }
                } label: {
                    Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                }
                .disabled(shown.isEmpty)
                .accessibilityLabel("Copy Log")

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
                    .foregroundStyle(accent.link)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(accent.link.opacity(0.15)))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.bar)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barTop = $0 }
        }
        .sheet(isPresented: $showingReport) {
            ReportSheet(context: ReportContext(error: latestError))
        }
    }

    // ===================================
    // COPY
    // ===================================

    // The copy leaves code out unless the person picked the with-code entry, the same rule a report follows with Include my code.
    private func copy(withCode: Bool) {
        UIPasteboard.general.string = DiagnosticLog.text(of: shown, includeDetail: withCode)
        withAnimation { justCopied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { justCopied = false }
        }
    }

    // ===================================
    // SCROLLING
    // ===================================

    // After a row unfolds, the log stays exactly where it is if the whole row still fits on screen. Only when the bottom of the row would run off the screen does it move, and only far enough to bring the bottom into view (or the top, for a row taller than the screen).
    private func keepUnfoldedRowInView(_ id: UUID, _ frame: RowFrame, _ proxy: ScrollViewProxy) {
        Task {
            // Wait out the unfold animation so the row has its full height.
            try? await Task.sleep(for: .milliseconds(300))
            let visibleBottom = min(viewport.maxY, barTop)
            let row = frame.rect
            guard row.maxY > visibleBottom else { return }
            let tooTall = row.height > visibleBottom - viewport.minY
            withAnimation(.snappy(duration: 0.25)) {
                proxy.scrollTo(id, anchor: tooTall ? .top : .bottom)
            }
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

// Where a row sits on screen, kept in a plain box so tracking it never redraws the row.
private final class RowFrame {
    var rect: CGRect = .zero
}

// One line per entry, colored by part, so a whole failed export fits on a screen. A line with more to read shows its headline with a chevron and unfolds in place, so the log stays short until someone asks for the rest. Warnings and errors get a faint tint behind them so they stand out while scrolling.
private struct DiagnosticRow: View {
    @Environment(\.accent) private var accent
    let entry: DiagnosticEntry
    // Called after the row unfolds, with where the row sits, so the screen can keep it in view.
    let onUnfold: (RowFrame) -> Void
    @State private var expanded = false
    @State private var frame = RowFrame()

    // Time, level and category in their own colors, then the headline. The words are padded so the columns line up, which only works because the font is monospaced.
    private var line: AttributedString {
        let level = entry.logLevel

        var time = AttributedString(DiagnosticLog.clock(entry.date) + " ")
        time.foregroundColor = Color.secondary

        var word = AttributedString(level.shortWord.padding(toLength: 5, withPad: " ", startingAt: 0) + " ")
        word.foregroundColor = level.tint

        var category = AttributedString(entry.category.padding(toLength: 7, withPad: " ", startingAt: 0) + " ")
        category.foregroundColor = accent.link

        return time + word + category + AttributedString(entry.headline)
    }

    var body: some View {
        let level = entry.logLevel
        let more = entry.body

        VStack(alignment: .leading, spacing: 0) {
            if let more {
                // The whole line is the button, not just the chevron, so it is easy to hit.
                Button(action: toggle) {
                    HStack(spacing: 8) {
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.primary.opacity(0.75))
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                            .frame(width: 24, height: 24)
                    }
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(expanded ? "Hides the rest of this line" : "Shows the rest of this line")
                .accessibilityValue(expanded ? "Unfolded" : "Folded")

                if expanded {
                    Text(more)
                        .font(.system(.caption2, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.07)))
                        .textSelection(.enabled)
                        .padding(.bottom, 8)
                        .transition(.opacity)
                }
            } else {
                Text(line)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(.vertical, 5)
            }
        }
        .padding(.horizontal)
        // Warnings and errors wear their color. A plain line that can unfold gets a faint gray card (darker than the code box inside it), so it reads as something you can open. A one-point gap keeps two cards from melting together.
        .background(level == .warning || level == .error ? level.tint.opacity(0.10) : (more == nil ? Color.clear : Color.primary.opacity(0.06)))
        .padding(.bottom, more == nil ? 0 : 1)
        // Only a row that can unfold tracks its position, so scrolling past hundreds of plain rows costs nothing.
        .onGeometryChange(for: CGRect.self) { proxy in
            more == nil ? .zero : proxy.frame(in: .global)
        } action: { frame.rect = $0 }
    }

    private func toggle() {
        withAnimation(.snappy(duration: 0.25)) { expanded.toggle() }
        if expanded { onUnfold(frame) }
    }
}
