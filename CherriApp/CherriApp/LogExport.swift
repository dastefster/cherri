// ===================================
// Log Export
// v0.0.1 BUILD 2026-12-19 07:45
// Turns lines of the Shortcut Log into a plain text or JSON file for the share sheet. Attachments are listed by name, type and size only, never included.
// dev by @dastefster 🍒🔨
// ===================================

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

// ===================================
// FORMAT
// ===================================

nonisolated enum LogExportFormat: Sendable {
    case text
    case json

    var fileExtension: String {
        switch self {
        case .text: "txt"
        case .json: "json"
        }
    }
}

// ===================================
// EXPORTER
// ===================================

nonisolated enum LogExporter {
    // Fixed format and locale on purpose: a file that gets pasted into a bug report or read by a script must not change with the phone's region.
    private static func formatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }

    private static func offsetText(_ timeZone: TimeZone, at date: Date) -> String {
        let seconds = timeZone.secondsFromGMT(for: date)
        let sign = seconds < 0 ? "-" : "+"
        let hours = abs(seconds) / 3600
        let minutes = abs(seconds) % 3600 / 60
        return String(format: "UTC%@%02d:%02d", sign, hours, minutes)
    }

    private static func sizeText(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    // What the system calls the type ("JPEG image"), falling back to the raw identifier for one it doesn't know.
    private static func typeText(_ attachment: LogAttachment) -> String {
        attachment.type?.localizedDescription ?? attachment.typeIdentifier ?? "Unknown type"
    }

    static func fileName(_ format: LogExportFormat, at date: Date, timeZone: TimeZone = .current) -> String {
        "Shortcut Log \(formatter("yyyy-MM-dd HHmm", timeZone: timeZone).string(from: date)).\(format.fileExtension)"
    }

    // ===================================
    // TEXT
    // ===================================

    static func text(_ entries: [IntentLogEntry], exportedAt: Date, timeZone: TimeZone = .current) -> String {
        let stamp = formatter("yyyy-MM-dd HH:mm:ss.SSS", timeZone: timeZone)
        let rule = String(repeating: "-", count: 40)

        var output = "Shortcut Log\n"
        output += "Exported \(stamp.string(from: exportedAt))\n"
        output += "Times are \(timeZone.identifier) (\(offsetText(timeZone, at: exportedAt)))\n"
        output += entries.count == 1 ? "1 line\n" : "\(entries.count) lines\n"

        for entry in entries {
            output += "\n\(rule)\n"
            output += "\(stamp.string(from: entry.date)) · \(entry.logLevel.title)\n"
            if let title = entry.title, !title.isEmpty { output += "\(title)\n" }
            output += "\(entry.message)\n"

            if let attachments = entry.attachments, !attachments.isEmpty {
                output += "\nAttachments\n"
                for attachment in attachments {
                    var line = "\(attachment.name) · \(typeText(attachment)) · \(sizeText(attachment.byteCount))"
                    // A file too big to keep is only a name and size, and that is worth saying since the log can't give it back.
                    if !attachment.stored { line += " · not kept" }
                    output += "\(line)\n"
                }
            }

            if let details = entry.deviceDetails, !details.isEmpty {
                output += "\nDevice Details\n"
                for detail in details { output += "\(detail.label): \(detail.value)\n" }
            }
        }
        return output
    }

    // ===================================
    // JSON
    // ===================================

    private struct JSONFile: Encodable {
        let exportedAt: String
        let timeZone: String
        let count: Int
        let entries: [JSONEntry]
    }

    private struct JSONEntry: Encodable {
        let id: String
        let date: String
        let level: String
        let kind: String
        let title: String?
        let message: String
        let deviceDetails: [DeviceDetail]?
        let attachments: [JSONAttachment]?
    }

    private struct JSONAttachment: Encodable {
        let name: String
        let type: String?
        let typeDescription: String?
        let bytes: Int
        // False when the file was too big to keep, so only its name and size are known.
        let kept: Bool
    }

    static func json(_ entries: [IntentLogEntry], exportedAt: Date, timeZone: TimeZone = .current) throws -> Data {
        let iso = ISO8601DateFormatter()
        iso.timeZone = timeZone
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let file = JSONFile(
            exportedAt: iso.string(from: exportedAt),
            timeZone: timeZone.identifier,
            count: entries.count,
            entries: entries.map { entry in
                JSONEntry(
                    id: entry.id.uuidString,
                    date: iso.string(from: entry.date),
                    level: entry.logLevel.rawValue,
                    kind: entry.kind,
                    title: entry.title.flatMap { $0.isEmpty ? nil : $0 },
                    message: entry.message,
                    deviceDetails: entry.deviceDetails.flatMap { $0.isEmpty ? nil : $0 },
                    attachments: entry.attachments.flatMap { list in
                        list.isEmpty ? nil : list.map {
                            JSONAttachment(
                                name: $0.name,
                                type: $0.typeIdentifier,
                                typeDescription: $0.type?.localizedDescription,
                                bytes: $0.byteCount,
                                kept: $0.stored
                            )
                        }
                    }
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    // ===================================
    // FILE
    // ===================================

    // Each export gets its own folder, so one being shared can't be pulled out from under it by the next. Folders older than an hour are cleared.
    static func write(_ entries: [IntentLogEntry], as format: LogExportFormat, at date: Date = Date()) throws -> URL {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent("log-export", isDirectory: true)

        if let old = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey]) {
            for folder in old {
                let created = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
                if date.timeIntervalSince(created) > 3600 { try? manager.removeItem(at: folder) }
            }
        }

        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(fileName(format, at: date))

        switch format {
        case .text:
            try Data(text(entries, exportedAt: date).utf8).write(to: url)
        case .json:
            try json(entries, exportedAt: date).write(to: url)
        }
        return url
    }
}

// ===================================
// SHARE SHEET
// ===================================

// Two types rather than one with two representations, so each menu item offers exactly the file it names. The file is only written when the share sheet asks for it.
nonisolated struct LogTextExport: Transferable, Sendable {
    let entries: [IntentLogEntry]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { export in
            SentTransferredFile(try LogExporter.write(export.entries, as: .text))
        }
    }
}

nonisolated struct LogJSONExport: Transferable, Sendable {
    let entries: [IntentLogEntry]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { export in
            SentTransferredFile(try LogExporter.write(export.entries, as: .json))
        }
    }
}
