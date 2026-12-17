// ===================================
// Report Queue
// v0.0.2 BUILD 2026-12-17 06:37
// Keeps reports that have been written but not yet delivered, as small files in the app's private storage, so a report survives going offline or closing the app, and sends one to the signing server's /report endpoint. This file only saves, lists, removes and sends; ReportUploader decides when to try, and drops any report that has waited over a week.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// PENDING REPORT
// ===================================

nonisolated struct PendingReport: Codable, Identifiable, Sendable {
    let id: UUID
    let created: Date
    let payload: ReportPayload
}

// ===================================
// SEND RESULT
// ===================================

// retryLater means the report is still good and the same send could work later (offline, server busy or down). rejected means the server saw it and will never take it, so keeping it would only retry forever.
nonisolated enum ReportSendResult: Sendable {
    case sent(String)
    case retryLater(String)
    case rejected(String)
}

nonisolated private struct ReportReply: Decodable {
    let id: String?
}

// ===================================
// QUEUE
// ===================================

nonisolated enum ReportQueue {
    private static let folderName = "PendingReports"

    // A report that still hasn't gone after this long is dropped, because by then it describes a build the person has probably replaced.
    private static let lifetime: TimeInterval = 7 * 24 * 60 * 60

    private static var folder: URL {
        URL.applicationSupportDirectory.appending(path: folderName, directoryHint: .isDirectory)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // ===================================
    // SAVING
    // ===================================

    // Written before anything else happens, so a report is never lost to a failed upload or a quit right after Send.
    @discardableResult
    static func enqueue(_ payload: ReportPayload) throws -> PendingReport {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let report = PendingReport(id: UUID(), created: Date(), payload: payload)
        let data = try encoder.encode(report)
        try data.write(to: fileURL(for: report.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return report
    }

    // ===================================
    // READING
    // ===================================

    // Oldest first, so they go out in the order they were written. A file that can't be read is skipped.
    static func pending() -> [PendingReport] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let reports = urls
            .filter { $0.pathExtension == "json" }
            .compactMap { url in (try? Data(contentsOf: url)).flatMap { try? decoder.decode(PendingReport.self, from: $0) } }
        return reports.sorted { $0.created < $1.created }
    }

    // ===================================
    // REMOVING
    // ===================================

    static func remove(_ report: PendingReport) {
        try? FileManager.default.removeItem(at: fileURL(for: report.id))
    }

    // Returns how many were dropped so the caller can log it.
    @discardableResult
    static func dropExpired() -> Int {
        let cutoff = Date().addingTimeInterval(-lifetime)
        let expired = pending().filter { $0.created < cutoff }
        expired.forEach(remove)
        return expired.count
    }

    // ===================================
    // SENDING
    // ===================================

    // One attempt at delivering one report. It looks the same to the server as an Export: the CherriApp user agent, plus App Attest proof when the phone can make it.
    static func send(_ report: PendingReport) async -> ReportSendResult {
        guard let body = try? JSONEncoder().encode(report.payload) else {
            return .rejected("The report could not be prepared.")
        }

        var request = URLRequest(url: ShortcutSigner.server.appendingPathComponent("report"), timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(ShortcutSigner.userAgent(detail: "report"), forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        for (header, value) in await AppAttest.shared.headers(for: body) {
            request.setValue(value, forHTTPHeaderField: header)
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .retryLater("No response from the server.") }

            switch http.statusCode {
            case 200:
                // The server has the report at this point, so even an unreadable reply counts as sent. Retrying would only file it twice.
                return .sent((try? JSONDecoder().decode(ReportReply.self, from: data))?.id ?? "")
            case 404, 429, 500...599:
                return .retryLater("HTTP \(http.statusCode)")
            default:
                return .rejected("The server didn't accept the report (HTTP \(http.statusCode)).")
            }
        } catch {
            if let urlError = error as? URLError, offlineCodes.contains(urlError.code) {
                return .retryLater("offline")
            }
            return .retryLater(error.localizedDescription)
        }
    }

    private static let offlineCodes: Set<URLError.Code> = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff]

    private static func fileURL(for id: UUID) -> URL {
        folder.appending(path: "\(id.uuidString).json", directoryHint: .notDirectory)
    }
}
