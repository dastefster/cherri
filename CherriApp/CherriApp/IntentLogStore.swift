// ===================================
// Intent Log Store
// v0.0.2 BUILD 2026-12-02 16:05
// Append-only log in the shared App Group that Cherri Shortcuts' own Shortcuts actions write to (one JSON line per step), and the in-app log list reads. Each step is written the moment it runs, so a crash in the shortcut still leaves everything logged so far.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// MODEL
// ===================================

nonisolated struct IntentLogEntry: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    // Which action wrote it ("step" for Log Step); lets later actions share one log.
    let kind: String
    let message: String
    // Optional because every line written before levels existed has none. Kept as the raw string so a level a future version adds can't make an older build drop the whole line.
    let level: String?

    // Lines without a level, or with one this build doesn't know, read as info.
    var logLevel: LogLevel {
        level.flatMap(LogLevel.init(rawValue:)) ?? .info
    }
}

// ===================================
// STORE
// ===================================

// nonisolated on purpose: the project defaults to the main actor, and an intent can run while no UI is up.
nonisolated enum IntentLogStore {
    // Keep identical to SharedImport.groupID and the entitlements.
    private static let groupID = "group.com.dastefster.CherriApp"
    private static let fileName = "intent-log.jsonl"

    // When the file passes this size the oldest half is dropped, so the log can never grow without bound.
    private static let maxBytes: UInt64 = 256 * 1024

    // One process writes today (intents run inside the app). If the actions ever move to an App Intents extension, this must become NSFileCoordinator.
    private static let lock = NSLock()

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    // ===================================
    // WRITE
    // ===================================

    static func append(kind: String, message: String, level: LogLevel = .info) {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL else { return }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let entry = IntentLogEntry(id: UUID(), date: Date(), kind: kind, message: message, level: level.rawValue)
        guard var line = try? encoder.encode(entry) else { return }
        line.append(0x0A)

        // Until-first-unlock, not the default, because a Shortcuts automation can run while the phone is locked.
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
            if size + UInt64(line.count) > maxBytes {
                trimOldest(url)
            }
        } catch {
            // A log must never break the shortcut that is writing to it.
        }
    }

    // Caller holds the lock.
    private static func trimOldest(_ url: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        let lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
        let kept = lines.suffix(lines.count / 2)

        var trimmed = Data()
        for line in kept {
            trimmed.append(contentsOf: line)
            trimmed.append(0x0A)
        }
        try? trimmed.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // ===================================
    // READ
    // ===================================

    // Oldest first. A line cut off by a crash mid-write is skipped instead of failing the whole log.
    static func read() -> [IntentLogEntry] {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return [] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return data
            .split(separator: 0x0A, omittingEmptySubsequences: true)
            .compactMap { try? decoder.decode(IntentLogEntry.self, from: Data($0)) }
    }

    // ===================================
    // CLEAR
    // ===================================

    static func clear() {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
