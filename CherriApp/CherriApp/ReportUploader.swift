// ===================================
// Report Uploader
// v0.0.1 BUILD 2026-12-17 06:37
// Decides when saved reports get sent. A new report is tried at once; anything that couldn't go (offline, server busy or down) is tried again when the app opens, when it comes back to the foreground, and when the phone's connection returns. A report still unsent after a week is dropped. Nothing is sent that the person didn't tap Send on, because only the report sheet puts a report in the queue.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Network
import UIKit

// ===================================
// UPLOADER
// ===================================

final class ReportUploader {
    static let shared = ReportUploader()

    enum Outcome {
        case sent(String)
        case queued(PendingReport, String)
        case rejected(String)
        case notSaved
    }

    // Reports being sent right now, so the connection coming back mid-send can't send one twice.
    private var inFlight: Set<UUID> = []
    private var started = false
    private var monitor: NWPathMonitor?
    private var foregroundObserver: NSObjectProtocol?

    // ===================================
    // STARTING
    // ===================================

    // Called once at launch. Cleans out old reports, then watches for the moments a retry could succeed.
    func start() {
        guard !started else { return }
        started = true

        let dropped = ReportQueue.dropExpired()
        if dropped > 0 {
            DiagnosticLog.log("report", "Dropped \(dropped) unsent report(s) older than a week", level: .warning)
        }

        // The monitor reports on its own queue, so the handler hops back to the main actor before touching anything.
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { @Sendable path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in await ReportUploader.shared.flush() }
        }
        monitor.start(queue: DispatchQueue(label: "cherri.report-path"))
        self.monitor = monitor

        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { @Sendable _ in
            Task { @MainActor in await ReportUploader.shared.flush() }
        }

        Task { await flush() }
    }

    // ===================================
    // SENDING
    // ===================================

    // Tries every waiting report, oldest first. The first one that can't go stops the rest, since they would fail the same way.
    func flush() async {
        for report in ReportQueue.pending() {
            if case .retryLater = await attempt(report) { break }
        }
    }

    // Saves the report first, then tries to send it, so nothing is lost if the send fails or the app closes.
    func submit(_ payload: ReportPayload) async -> Outcome {
        let report: PendingReport
        do {
            report = try ReportQueue.enqueue(payload)
        } catch {
            DiagnosticLog.log("report", "Report could not be saved: \(error.localizedDescription)", level: .error)
            return .notSaved
        }
        DiagnosticLog.log("report", "Report saved, sending (code \(payload.includesCode ? "included" : "not included"))")
        return await retry(report)
    }

    // The sheet's Try Again button.
    func retry(_ report: PendingReport) async -> Outcome {
        switch await attempt(report) {
        case .sent(let id): return .sent(id)
        case .retryLater(let reason): return .queued(report, reason)
        case .rejected(let reason): return .rejected(reason)
        }
    }

    private func attempt(_ report: PendingReport) async -> ReportSendResult {
        guard inFlight.insert(report.id).inserted else { return .retryLater("already sending") }
        defer { inFlight.remove(report.id) }

        let result = await ReportQueue.send(report)
        switch result {
        case .sent(let id):
            ReportQueue.remove(report)
            DiagnosticLog.log("report", "Report sent\(id.isEmpty ? "" : " as \(id)")", level: .success)
        case .retryLater(let reason):
            DiagnosticLog.log("report", "Report not sent yet, will retry: \(reason)", level: .warning)
        case .rejected(let reason):
            ReportQueue.remove(report)
            DiagnosticLog.log("report", "Report not accepted: \(reason)", level: .error)
        }
        return result
    }
}
