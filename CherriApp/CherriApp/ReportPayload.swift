// ===================================
// Report Payload
// v0.0.2 BUILD 2026-12-21 16:28
// What a bug report contains and how it is put together: the versions and device, the Diagnostic Log, the error being reported, and the few things the person chooses to add. Nothing from the person's shortcuts is included unless they turn on Include my code. The same payload is what the signing server's /report endpoint receives, and its text form is what the preview and the email fallback show.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Cherri

// ===================================
// PAYLOAD
// ===================================

// The field names match what the server's /report endpoint reads, so renaming one here means changing the server too. Optional fields are left out of the JSON when nil.
nonisolated struct ReportPayload: Codable, Sendable {
    var app: String
    var compiler: String
    var ios: String
    var device: String
    var signing: String
    var note: String?
    var email: String?
    var icloudLink: String?
    var error: String?
    var log: String
    var includesCode: Bool
    var code: String?
}

// The part of a report that doesn't depend on what the person types, read once when the sheet opens so typing in the note box never re-reads the log file.
nonisolated struct ReportSnapshot: Sendable {
    var app: String
    var compiler: String
    var ios: String
    var device: String
    var signing: String
    var log: String
    // The same log with the code its lines carry. Only used when the person turned on Include my code.
    var logWithCode: String
    var logEntries: Int
}

// ===================================
// BUILDER
// ===================================

enum ReportBuilder {
    // The server's body limit is 2 MB, so these keep even a full log plus a long file well under it. The newest log lines are the ones kept.
    private static let maxLogCharacters = 400_000
    private static let maxCodeCharacters = 500_000
    private static let maxErrorCharacters = 20_000
    static let maxNoteCharacters = 4_000

    // ===================================
    // SNAPSHOT
    // ===================================

    static func snapshot() -> ReportSnapshot {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion

        let entries = DiagnosticLog.read()
        let text = DiagnosticLog.text(of: entries)
        let textWithCode = DiagnosticLog.text(of: entries, includeDetail: true)

        return ReportSnapshot(
            app: "\(version) (\(build))",
            compiler: CherriCompilerVersion(),
            ios: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            device: DiagnosticLog.deviceModel,
            signing: LocalSigner.usesMac ? "My Mac" : "Cherri Server",
            log: text.count > maxLogCharacters ? String(text.suffix(maxLogCharacters)) : text,
            logWithCode: textWithCode.count > maxLogCharacters ? String(textWithCode.suffix(maxLogCharacters)) : textWithCode,
            logEntries: entries.count
        )
    }

    // ===================================
    // PAYLOAD
    // ===================================

    // code is nil unless the person turned the switch on, and that is the only way code ever gets into a report. The code kept on log lines follows the same rule: the log without it goes when the switch is off.
    static func payload(snapshot: ReportSnapshot, error: String?, note: String, email: String, link: String, code: String?) -> ReportPayload {
        ReportPayload(
            app: snapshot.app,
            compiler: snapshot.compiler,
            ios: snapshot.ios,
            device: snapshot.device,
            signing: snapshot.signing,
            note: nonEmpty(note).map { String($0.prefix(maxNoteCharacters)) },
            email: validEmail(email),
            icloudLink: validLink(link),
            error: error.flatMap(nonEmpty).map { String($0.prefix(maxErrorCharacters)) },
            log: code != nil ? snapshot.logWithCode : snapshot.log,
            includesCode: code != nil,
            code: code.map { String($0.prefix(maxCodeCharacters)) }
        )
    }

    // ===================================
    // CHECKS
    // ===================================

    private static func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // Only a plain iCloud shortcut link goes along, because that is the one kind of link the server accepts. Anything else is left out rather than sent.
    static func validLink(_ raw: String) -> String? {
        guard let trimmed = nonEmpty(raw), let url = URL(string: trimmed),
              url.scheme == "https", let host = url.host, host == "icloud.com" || host == "www.icloud.com",
              url.query == nil, url.fragment == nil else { return nil }

        let parts = url.pathComponents
        guard parts.count == 3, parts[1] == "shortcuts", !parts[2].isEmpty,
              parts[2].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return "https://\(host)/shortcuts/\(parts[2])"
    }

    // A loose check, only there to catch an address typed wrong. The person chose to give it, so it only ever goes into a reply.
    static func validEmail(_ raw: String) -> String? {
        guard let trimmed = nonEmpty(raw), trimmed.count <= 200 else { return nil }
        let halves = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard halves.count == 2, !halves[0].isEmpty, halves[1].contains("."), !halves[1].hasPrefix("."), !halves[1].hasSuffix(".") else { return nil }
        return trimmed
    }

    // ===================================
    // TEXT FORM
    // ===================================

    // Exactly what would be sent, as plain text. The preview screen and the email fallback both show this.
    static func text(for payload: ReportPayload) -> String {
        var lines = [
            "Cherri Shortcuts report",
            "App: \(payload.app)",
            "Compiler: \(payload.compiler)",
            "iOS: \(payload.ios)",
            "Device: \(payload.device)",
            "Signing: \(payload.signing)"
        ]

        if let note = payload.note { lines += ["", "Note:", note] }
        if let email = payload.email { lines += ["", "Email: \(email)"] }
        if let link = payload.icloudLink { lines += ["", "Shortcut link: \(link)"] }
        if let error = payload.error { lines += ["", "Error:", error] }

        lines += ["", "Log:", payload.log]

        if let code = payload.code { lines += ["", "Code:", code] }
        return lines.joined(separator: "\n")
    }
}
