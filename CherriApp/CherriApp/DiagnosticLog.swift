// ===================================
// Diagnostic Log
// v0.0.3 BUILD 2026-12-17 05:42
// The app's own rolling developer log: what Compile, Export, signing, Import and the Shortcuts actions did, with timings, sizes and error text, and never a shortcut's contents. Kept on the device in the shared App Group, trimmed to the last 500 lines and 24 hours, and read only by the Diagnostic Log screen and the report sheet. It is separate from the Shortcut Log (IntentLogStore), which belongs to the person's own shortcuts.
// dev by @dastefster 🍒🔨
// ===================================

import Cherri
import Foundation

// ===================================
// MODEL
// ===================================

nonisolated struct DiagnosticEntry: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    // Where it came from: app, compile, sign, export, import, intent. Display and filtering only, so new ones can be added freely.
    let category: String
    let message: String
    // Kept as the raw string so a level a future version adds can't make an older build drop the whole line.
    let level: String?

    var logLevel: LogLevel {
        level.flatMap(LogLevel.init(rawValue:)) ?? .info
    }
}

// ===================================
// LOG
// ===================================

// nonisolated on purpose: the project defaults to the main actor, and an intent can log while no UI is up.
nonisolated enum DiagnosticLog {
    // Keep identical to IntentLogStore, SharedImport.groupID and the entitlements.
    private static let groupID = "group.com.dastefster.CherriApp"
    private static let fileName = "diagnostic-log.jsonl"

    private static let maxLines = 500
    private static let maxAge: TimeInterval = 24 * 60 * 60
    // Error text can be long (the compiler prints a whole doc block), so one line is capped and the log can't be flooded by a single failure.
    private static let maxMessageLength = 4_000
    // Past this size the file is trimmed. Trimming also drops oldest lines until it is back under the target, so a run of huge errors can't leave it permanently over.
    private static let trimThreshold: UInt64 = 256 * 1024
    private static let trimTarget = 200 * 1024

    private static let lock = NSLock()

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    // ===================================
    // WRITE
    // ===================================

    static func log(_ category: String, _ message: String, level: LogLevel = .info) {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL else { return }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let entry = DiagnosticEntry(id: UUID(), date: Date(), category: category, message: clean(message), level: level.rawValue)
        guard var line = try? encoder.encode(entry) else { return }
        line.append(0x0A)

        // Until-first-unlock, not the default, because a Shortcuts action can run while the phone is locked.
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(
                atPath: url.path,
                contents: nil,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
            )
        }

        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }

        do {
            let size = try handle.seekToEnd()
            try handle.write(contentsOf: line)
            if size + UInt64(line.count) > trimThreshold {
                trim(url)
            }
        } catch {
            // A log must never break the thing that is writing to it.
        }
    }

    // Redacts, then caps. Shortcut iCloud links never go in the log: a link is a way into someone's shortcut, so it only travels in a report when the person adds it themselves.
    private static func clean(_ message: String) -> String {
        let redacted = message.replacingOccurrences(
            of: #"https://(?:www\.)?icloud\.com/shortcuts/[A-Za-z0-9]+"#,
            with: "<iCloud link>",
            options: .regularExpression
        )
        guard redacted.count > maxMessageLength else { return redacted }
        return String(redacted.prefix(maxMessageLength)) + "\n…(cut at \(maxMessageLength) characters)"
    }

    // Caller holds the lock.
    private static func trim(_ url: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let oldest = Date().addingTimeInterval(-maxAge)

        var kept: [Data] = data
            .split(separator: 0x0A, omittingEmptySubsequences: true)
            .map { Data($0) }
            .filter { line in
                guard let entry = try? decoder.decode(DiagnosticEntry.self, from: line) else { return false }
                return entry.date >= oldest
            }
        if kept.count > maxLines { kept = Array(kept.suffix(maxLines)) }

        var total = kept.reduce(0) { $0 + $1.count + 1 }
        while total > trimTarget, kept.count > 1 {
            total -= kept.removeFirst().count + 1
        }

        var trimmed = Data()
        for line in kept {
            trimmed.append(line)
            trimmed.append(0x0A)
        }
        try? trimmed.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // ===================================
    // READ
    // ===================================

    // Oldest first, and only what the 24 hour window allows. A line cut off by a crash mid-write is skipped instead of failing the whole log.
    static func read() -> [DiagnosticEntry] {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return [] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let oldest = Date().addingTimeInterval(-maxAge)
        return data
            .split(separator: 0x0A, omittingEmptySubsequences: true)
            .compactMap { try? decoder.decode(DiagnosticEntry.self, from: Data($0)) }
            .filter { $0.date >= oldest }
            .suffix(maxLines)
            .map { $0 }
    }

    // ===================================
    // TEXT
    // ===================================

    // Always 24 hour HH:mm:ss, whatever the phone's region, so a log line reads the same on every device. DateFormatter is Sendable, so a plain constant is enough.
    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    static func clock(_ date: Date) -> String {
        clockFormatter.string(from: date)
    }

    // The log as plain text for sharing and for the report: time, level, category, message. Continuation lines of a long message are indented four spaces so each entry still reads as one block without pushing the text across the page.
    static func text(of entries: [DiagnosticEntry]) -> String {
        return entries.map { entry in
            let when = clock(entry.date)
            let word = entry.logLevel.shortWord.padding(toLength: 5, withPad: " ", startingAt: 0)
            let category = entry.category.padding(toLength: 7, withPad: " ", startingAt: 0)
            let message = entry.message.replacingOccurrences(of: "\n", with: "\n    ")
            return "\(when) \(word) \(category) \(message)"
        }
        .joined(separator: "\n")
    }

    // ===================================
    // LAUNCH HEADER
    // ===================================

    // The versions and device, written once per launch so any slice of the log carries what it came from.
    @MainActor
    static func logLaunch() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let route = LocalSigner.usesMac ? "My Mac" : "Cherri Server"

        log("app", "Launch: app \(version) (\(build)), compiler \(CherriCompilerVersion()), iOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(deviceModel), signing: \(route)")
    }

    // The hardware identifier ("iPhone17,2"), which says far more than the marketing name would.
    private static var deviceModel: String {
        var system = utsname()
        uname(&system)
        return withUnsafePointer(to: &system.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }
}

// ===================================
// LEVEL WORDS
// ===================================

extension LogLevel {
    // The short word the log screen and the exported text use. Display only, so it can change freely.
    nonisolated var shortWord: String {
        switch self {
        case .info: "INFO"
        case .success: "OK"
        case .warning: "WARN"
        case .error: "ERROR"
        }
    }
}
