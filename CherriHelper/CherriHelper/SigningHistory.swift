// ===================================
// Signing History
// v0.0.3 BUILD 2026-12-17@09:15
// Remembers every signing on this Mac (when, how big, how long, how it went) in a private file that never leaves the Mac.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import IOKit.ps


// ===================================
// RECORD
// ===================================

nonisolated struct SignRecord: Codable, Identifiable, Sendable {
    enum Outcome: String, Codable, Sendable {
        case signed, failed, busy, rejected
    }

    let id: UUID
    let date: Date
    var name: String?
    var phone: String?
    var bytesIn: Int
    var bytesOut: Int
    // Time spent in line for one of the two signing slots, and time spent actually signing (a quiet retry is included).
    var waitSeconds: Double
    var signSeconds: Double
    // Everything the Mac did for this request, from the full request arriving to the reply being ready.
    var totalSeconds: Double
    var attempts: Int
    var outcome: Outcome
    var errorCode: String?
    // What the Mac was like at the time, since a hot or battery-saving Mac is a common reason for a slow patch.
    var thermal: String
    var lowPower: Bool
    var onBattery: Bool
    // Only present when the first try failed and the retry took over. Optional, so older lines still load.
    var firstAttemptSeconds: Double?
    var retryReason: String?
}


// ===================================
// STORE
// ===================================

// One JSON record per line, so a crash can only ever damage the last line. Kept apart from the log on purpose: the log goes out with "Report a Problem", and shortcut names must never ride along.
nonisolated final class SigningHistory: @unchecked Sendable {
    static let shared = SigningHistory()
    static let namesKey = "rememberShortcutNames"
    static let didChange = Notification.Name("CherriHelperSigningHistoryDidChange")

    private static let maxAge: TimeInterval = 90 * 24 * 3600
    private static let maxRecords = 5000

    private let queue = DispatchQueue(label: "com.dastefster.CherriHelper.history")
    private let url = StoragePaths.supportFolder.appendingPathComponent("signing-history.jsonl")
    private var records: [SignRecord] = []

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private init() {
        queue.sync { load() }
    }

    func add(_ record: SignRecord) {
        queue.async { [self] in
            records.append(record)
            append(record)
            // Trimming rewrites the file, so it waits until there is a fair amount to drop.
            if records.count > Self.maxRecords + 200 {
                records = Array(records.suffix(Self.maxRecords))
                rewrite()
            }
            post()
        }
    }

    func snapshot() -> [SignRecord] {
        queue.sync { records }
    }

    func clear() {
        queue.async { [self] in
            records = []
            try? FileManager.default.removeItem(at: url)
            post()
        }
    }

    // Bad lines and records past the age limit are dropped quietly when the app starts.
    private func load() {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let cutoff = Date().addingTimeInterval(-Self.maxAge)

        let lines = text.split(separator: "\n")
        let loaded = lines.compactMap { try? decoder.decode(SignRecord.self, from: Data($0.utf8)) }
        records = Array(loaded.filter { $0.date >= cutoff }.suffix(Self.maxRecords))
        if records.count != lines.count { rewrite() }
    }

    private func append(_ record: SignRecord) {
        guard var line = try? encoder.encode(record) else { return }
        line.append(10)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: line)
        try? handle.close()
    }

    private func rewrite() {
        var data = Data()
        for record in records {
            if let line = try? encoder.encode(record) { data.append(line); data.append(10) }
        }
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func post() {
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
}


// ===================================
// MAC STATE
// ===================================

extension SigningHistory {
    static func macState() -> (thermal: String, lowPower: Bool, onBattery: Bool) {
        let thermal: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermal = "nominal"
        case .fair: thermal = "fair"
        case .serious: thermal = "serious"
        case .critical: thermal = "critical"
        @unknown default: thermal = "unknown"
        }
        return (thermal, ProcessInfo.processInfo.isLowPowerModeEnabled, isOnBattery)
    }

    private static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (source as String) == "Battery Power"
    }
}


// ===================================
// TEXT EXPORT
// ===================================

extension SigningHistory {
    // The saved file is JSON, one record per line, which is awkward to read. This writes a plain-text copy laid out like a log, for any text editor.
    func exportText() -> URL? {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss"

        var lines = [
            "Cherri Helper signing history, newest first (made \(stamp.string(from: Date())))",
            "Sizes are the shortcut going in -> the signed shortcut coming out.",
            ""
        ]
        for record in snapshot().reversed() {
            lines.append(Self.textLine(record, stamp: stamp))
        }

        let url = StoragePaths.supportFolder.appendingPathComponent("Signing History.txt")
        guard (try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url, options: .atomic)) != nil else { return nil }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return url
    }

    private static func textLine(_ record: SignRecord, stamp: DateFormatter) -> String {
        let sizeIn = ByteCountFormatter.string(fromByteCount: Int64(record.bytesIn), countStyle: .file)
        let sizeOut = record.bytesOut > 0 ? ByteCountFormatter.string(fromByteCount: Int64(record.bytesOut), countStyle: .file) : "-"
        let columns = [
            stamp.string(from: record.date),
            record.outcome.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0),
            String(format: "%5.1fs", record.totalSeconds),
            "\(sizeIn) -> \(sizeOut)",
            record.phone ?? "iPhone"
        ]

        var line = columns.joined(separator: "  ")
        line += String(format: "  | waited %.1fs, signing %.1fs, tries %d", record.waitSeconds, record.signSeconds, record.attempts)
        if let first = record.firstAttemptSeconds {
            line += String(format: ", first try stopped at %.1fs", first) + (record.retryReason.map { " (\($0))" } ?? "")
        }
        if let code = record.errorCode { line += ", error \(code)" }
        line += "  | heat \(record.thermal), low power \(record.lowPower ? "on" : "off"), \(record.onBattery ? "battery" : "plugged in")"
        if let name = record.name { line += "  | \(name)" }
        return line
    }
}
