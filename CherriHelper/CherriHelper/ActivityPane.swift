// ===================================
// Activity Pane
// v0.0.3 BUILD 2026-12-17@09:15
// The Activity tab in Settings: every signing this Mac has done, with a chart, a few totals, and a switch for remembering shortcut names.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import Charts


// ===================================
// MODEL
// ===================================

@MainActor
final class ActivityModel: ObservableObject {
    // Oldest first, the order they were recorded in.
    @Published private(set) var records: [SignRecord] = []

    init() {
        reload()
        NotificationCenter.default.addObserver(forName: SigningHistory.didChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    func reload() {
        records = SigningHistory.shared.snapshot()
    }

    func clear() {
        SigningHistory.shared.clear()
    }
}


// ===================================
// TOTALS
// ===================================

private struct ActivityStats {
    let today: Int
    let week: Int
    let all: Int
    let typical: Double?
    let average: Double?
    let slowest: Double?
    let retried: Int
    let failed: Int

    init(_ records: [SignRecord]) {
        let calendar = Calendar.current
        let weekAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        let signed = records.filter { $0.outcome == .signed }

        today = signed.filter { calendar.isDateInToday($0.date) }.count
        week = signed.filter { $0.date >= weekAgo }.count
        all = signed.count

        // The middle value, not the average, so one 15-second stall doesn't make a normal day look slow.
        let times = signed.map { $0.totalSeconds }.sorted()
        typical = times.isEmpty ? nil : times[times.count / 2]
        average = times.isEmpty ? nil : times.reduce(0, +) / Double(times.count)
        slowest = times.last

        retried = records.filter { $0.attempts > 1 }.count
        failed = records.filter { $0.outcome != .signed }.count
    }
}


// ===================================
// FORMATTING
// ===================================

private enum ActivityFormat {
    static func seconds(_ value: Double) -> String {
        String(format: "%.1f s", value)
    }

    static func bytes(_ value: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .file)
    }

    static func when(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday \(time)" }
        return date.formatted(date: .abbreviated, time: .omitted) + " " + time
    }

    // Used for the chart colors and the badge in the list.
    static func result(_ record: SignRecord) -> String {
        switch record.outcome {
        case .signed: return record.attempts > 1 ? "Retried" : "Normal"
        case .failed: return "Failed"
        case .busy: return "Busy"
        case .rejected: return "Rejected"
        }
    }

    // The tooltip: where the time went, and what the Mac was like.
    static func detail(_ record: SignRecord) -> String {
        var lines = [
            "Waited in line: " + seconds(record.waitSeconds),
            "Signing: " + seconds(record.signSeconds),
            "Tries: \(record.attempts)"
        ]
        if let first = record.firstAttemptSeconds {
            lines.append("First try stopped after " + seconds(first) + (record.retryReason.map { " (\($0))" } ?? ""))
        }
        if let code = record.errorCode { lines.append("Error code: \(code)") }
        lines.append("Mac: heat \(record.thermal), Low Power Mode \(record.lowPower ? "on" : "off"), \(record.onBattery ? "on battery" : "plugged in")")
        return lines.joined(separator: "\n")
    }
}


// ===================================
// PIECES
// ===================================

private struct StatBlock: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// Shared by the legend and the rows so the columns always line up.
private enum Columns {
    static let badge: CGFloat = 64
    static let size: CGFloat = 116
    static let time: CGFloat = 84
    static let rowHeight: CGFloat = 41
}

private struct ActivityRow: View {
    let record: SignRecord

    private var badgeColor: Color {
        switch record.outcome {
        case .signed: return .orange
        case .failed: return .red
        case .busy: return .yellow
        case .rejected: return .gray
        }
    }

    private var showsBadge: Bool {
        record.outcome != .signed || record.attempts > 1
    }

    private var sizes: String {
        record.bytesOut > 0
            ? "\(ActivityFormat.bytes(record.bytesIn)) → \(ActivityFormat.bytes(record.bytesOut))"
            : ActivityFormat.bytes(record.bytesIn)
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(ActivityFormat.when(record.date)).font(.callout)
                Text(record.name ?? record.phone ?? "iPhone")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // The badge has its own column, so the sizes stay lined up whether or not a row has one.
            Group {
                if showsBadge {
                    Text(ActivityFormat.result(record))
                        .font(.caption2.bold())
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.18), in: Capsule())
                } else {
                    Color.clear
                }
            }
            .frame(width: Columns.badge)

            Text(sizes)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: Columns.size)

            Text(ActivityFormat.seconds(record.totalSeconds))
                .monospacedDigit()
                .frame(width: Columns.time, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .frame(height: Columns.rowHeight)
        .help(ActivityFormat.detail(record))
    }
}

private struct ActivityLegend: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Time and device").frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: Columns.badge)
                Text("Size change").frame(width: Columns.size)
                Text("Signing time").frame(width: Columns.time, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .frame(height: 24)
            Divider()
        }
        // Opaque, because it stays pinned at the top while the rows scroll underneath it.
        .background(Color(nsColor: .windowBackgroundColor))
    }
}


// ===================================
// PANE
// ===================================

struct ActivityPane: View {
    @StateObject private var activity = ActivityModel()
    @AppStorage(SigningHistory.namesKey) private var rememberNames = false
    @State private var range = 50
    @State private var confirmingClear = false

    private var shown: [SignRecord] {
        range == 0 ? activity.records : Array(activity.records.suffix(range))
    }

    var body: some View {
        PaneFrame {
            if activity.records.isEmpty {
                Text("Nothing here yet. Sign something from your iPhone and it shows up here.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 40)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    summary
                    chart
                    list
                }
            }

            Row(label: "Privacy") {
                Toggle("Remember shortcut names", isOn: $rememberNames)
                Note(text: "Turn on to include each shortcut's name. Everything here stays private on your Mac for 90 days.")
                HStack {
                    Button("Open as Text File") {
                        if let url = SigningHistory.shared.exportText() { NSWorkspace.shared.open(url) }
                    }
                    Button("Clear History…") { confirmingClear = true }
                }
                .disabled(activity.records.isEmpty)
            }
        }
        .alert("Clear signing history?", isPresented: $confirmingClear) {
            Button("Clear", role: .destructive) { activity.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }

    // Two even rows of four, so every number sits in a column with the ones above and below it.
    private var summary: some View {
        let stats = ActivityStats(activity.records)
        return Grid(horizontalSpacing: 8, verticalSpacing: 12) {
            GridRow {
                StatBlock(value: "\(stats.today)", label: "Signed today")
                StatBlock(value: "\(stats.week)", label: "Last 7 days")
                StatBlock(value: "\(stats.all)", label: "All time")
                StatBlock(value: stats.typical.map(ActivityFormat.seconds) ?? "–", label: "Typical time")
            }
            GridRow {
                StatBlock(value: stats.slowest.map(ActivityFormat.seconds) ?? "–", label: "Slowest")
                StatBlock(value: stats.average.map(ActivityFormat.seconds) ?? "–", label: "Average time")
                StatBlock(value: "\(stats.retried)", label: "Needed a retry")
                StatBlock(value: "\(stats.failed)", label: "Failed")
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }

    private var chart: some View {
        // Starts at zero and always spans at least 10 seconds, but stretches if something takes longer, so no dot ever falls off the top.
        let top = max(10, (shown.map { $0.totalSeconds }.max() ?? 0).rounded(.up))
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Time per signing").font(.title2.weight(.semibold))
                Spacer()
                Picker("Show", selection: $range) {
                    Text("Last 50").tag(50)
                    Text("Last 200").tag(200)
                    Text("All").tag(0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 210)
            }
            Chart(Array(shown.enumerated()), id: \.element.id) { item in
                PointMark(x: .value("Signing", item.offset), y: .value("Seconds", item.element.totalSeconds))
                    .foregroundStyle(by: .value("Result", ActivityFormat.result(item.element)))
            }
            .chartForegroundStyleScale(
                domain: ["Normal", "Retried", "Failed", "Busy", "Rejected"],
                range: [Color.green, Color.orange, Color.red, Color.yellow, Color.gray]
            )
            .chartYScale(domain: 0...top)
            .chartXAxis(.hidden)
            .chartYAxisLabel("seconds")
            // The colors match the badges in the list, so a separate legend would only repeat them.
            .chartLegend(.hidden)
            .frame(height: 110)
        }
    }

    // Sized to show exactly five rows under the pinned legend.
    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section(header: ActivityLegend()) {
                        ForEach(Array(activity.records.reversed().prefix(500))) { record in
                            ActivityRow(record: record)
                            Divider()
                        }
                    }
                }
            }
            .frame(height: 25 + 5 * (Columns.rowHeight + 1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
            Note(text: "Hover over a row to see more details. Retried means the first sign attempt stalled.")
        }
    }
}
