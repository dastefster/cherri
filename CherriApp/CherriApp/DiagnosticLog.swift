// ===================================
// Diagnostic Log
// v0.0.6 BUILD 2026-12-25 12:43
// The app's own rolling developer log: what Compile, Export, signing, Import and the Shortcuts actions did, with timings, sizes and error text, and, for the Make Shortcut action, the code it was given, kept as a separate detail that only goes into a report or a copy when the person asks for it (Include my code, Copy Log with Code). Kept on the device in the shared App Group, trimmed to the last 500 lines and 24 hours, and read only by the Diagnostic Log screen and the report sheet. It is separate from the Shortcut Log (IntentLogStore), which belongs to the person's own shortcuts.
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
    // Long text that belongs to the line but would crowd the screen: the code a shortcut action was given. The log screen folds it under the line. A report or a copy leaves it out unless the person asked for code. Optional so lines written before it existed still read.
    let detail: String?

    var logLevel: LogLevel {
        level.flatMap(LogLevel.init(rawValue:)) ?? .info
    }
}

// What the log screen shows for a line: a headline that always fits, and a body that unfolds on a tap. A line gets a body when it carries a detail (code), when its message runs over more than one line, or when it is one line too long to read at a glance.
nonisolated extension DiagnosticEntry {
    private static let longMessage = 400
    private static let headlineLength = 140

    private var messageLines: [Substring] {
        message.split(separator: "\n", omittingEmptySubsequences: false)
    }

    var headline: String {
        if messageLines.count > 1 { return String(messageLines[0]) }
        if detail == nil, message.count > Self.longMessage { return String(message.prefix(Self.headlineLength)) + "…" }
        return message
    }

    var body: String? {
        let rest = messageLines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        if !rest.isEmpty { parts.append(rest) }
        if let detail, !detail.isEmpty { parts.append(detail) }
        if parts.isEmpty { return detail == nil && message.count > Self.longMessage ? message : nil }
        return parts.joined(separator: "\n\n")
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
    // Code can run longer than an error, so a detail gets a larger cap of its own.
    private static let maxDetailLength = 20_000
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

    static func log(_ category: String, _ message: String, level: LogLevel = .info, detail: String? = nil) {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL else { return }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let entry = DiagnosticEntry(id: UUID(), date: Date(), category: category, message: clean(message), level: level.rawValue, detail: detail.map(cleanDetail))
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
    static func clean(_ message: String) -> String {
        let redacted = redact(stripColorCodes(message, bare: true))
        guard redacted.count > maxMessageLength else { return redacted }
        return String(redacted.prefix(maxMessageLength)) + "\n…(cut at \(maxMessageLength) characters)"
    }

    // The same redaction with a larger cap, for the code that rides along on a line. Only real escape sequences are stripped here, since a bare "[0m" could be the person's own text.
    static func cleanDetail(_ detail: String) -> String {
        let redacted = redact(stripColorCodes(detail, bare: false))
        guard redacted.count > maxDetailLength else { return redacted }
        return String(redacted.prefix(maxDetailLength)) + "\n…(cut at \(maxDetailLength) characters)"
    }

    private static func redact(_ text: String) -> String {
        // The share link, the record address Import asks for (which carries the same ID), and the one-off download address.
        text.replacingOccurrences(
            of: #"https://(?:www\.)?icloud\.com/shortcuts/(?:api/records/)?[A-Za-z0-9-]+|https://[A-Za-z0-9.-]*icloud-content\.com/[^\s"']+"#,
            with: "<iCloud link>",
            options: .regularExpression
        )
    }

    // The compiler colors its errors with terminal codes. They mean nothing here and showed up as a stray "[0m" in the log. The escape character itself is invisible, so a message strips it with or without it.
    private static func stripColorCodes(_ text: String, bare: Bool) -> String {
        text.replacingOccurrences(
            of: bare ? #"\x{1B}?\[[0-9;]{1,5}m"# : #"\x{1B}\[[0-9;]{1,5}m"#,
            with: "",
            options: .regularExpression
        )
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
    // A line's detail (code) is left out unless includeDetail is true, which only happens when the person asked for it: Include my code on a report, or Copy Log with Code.
    static func text(of entries: [DiagnosticEntry], includeDetail: Bool = false) -> String {
        return entries.map { entry in
            let when = clock(entry.date)
            let word = entry.logLevel.shortWord.padding(toLength: 5, withPad: " ", startingAt: 0)
            let category = entry.category.padding(toLength: 7, withPad: " ", startingAt: 0)
            let message = entry.message.replacingOccurrences(of: "\n", with: "\n    ")
            var line = "\(when) \(word) \(category) \(message)"
            if includeDetail, let detail = entry.detail {
                let indented = detail.split(separator: "\n", omittingEmptySubsequences: false).map { "    " + $0 }.joined(separator: "\n")
                line += "\n    Code:\n" + indented
            }
            return line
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
    static var deviceModel: String {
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
