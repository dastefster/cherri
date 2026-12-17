// ===================================
// Signer
// v0.0.4 BUILD 2026-12-17@08:11
// Runs Apple's `shortcuts sign` in a temp folder that is deleted as soon as signing finishes.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation


// ===================================
// SIGNING
// ===================================

final class Signer {
    enum Failure: LocalizedError {
        case busy
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .busy: return "busy"
            case .failed(let reason): return reason
            }
        }
    }

    // Filled in by sign() so the caller can record where the time went, even when signing fails.
    nonisolated struct Timing {
        var waited = 0.0
        var signing = 0.0
        var attempts = 0
        // Set only when the first try failed and the quiet retry took over: how long that first try took and what the signer said.
        var firstAttemptSeconds: Double?
        var firstFailure: String?
    }

    private static let signedMagic = Data("AEA1".utf8)
    private static let maxConcurrentSigns = 2
    private static let queueWaitSeconds = 20.0
    private static let signTimeoutSeconds = 45.0

    // A healthy sign takes about 3 seconds at any size, but Apple's tool sometimes stalls for ~12 seconds and then fails with a misleading "file doesn't exist". Cutting the first try short means that stall costs about 8 seconds instead of 15, and the retry still gets the full window.
    private static func firstAttemptSeconds(forBytes bytes: Int) -> Double {
        min(20, 6 + Double(bytes) / 100_000)
    }

    private let slots = DispatchSemaphore(value: Signer.maxConcurrentSigns)

    func sign(plist: Data, timing: inout Timing) throws -> Data {
        let queued = Date()
        guard slots.wait(timeout: .now() + Self.queueWaitSeconds) == .success else {
            timing.waited = Date().timeIntervalSince(queued)
            throw Failure.busy
        }
        defer { slots.signal() }

        timing.waited = Date().timeIntervalSince(queued)
        let signingStarted = Date()
        defer { timing.signing = Date().timeIntervalSince(signingStarted) }

        let work = FileManager.default.temporaryDirectory.appendingPathComponent("cherri-helper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let input = work.appendingPathComponent("in.shortcut")
        let output = work.appendingPathComponent("out.shortcut")
        try plist.write(to: input)

        // One quiet retry, because an occasional single sign failed during prototype testing and then worked.
        var lastError = "unknown error"
        for attempt in 1...2 {
            timing.attempts = attempt
            let attemptStarted = Date()
            let timeout = attempt == 1 ? Self.firstAttemptSeconds(forBytes: plist.count) : Self.signTimeoutSeconds
            switch run(input: input, output: output, timeout: timeout) {
            case .success(let signed):
                return signed
            case .failure(let reason):
                lastError = reason.errorDescription ?? "signing failed"
                if attempt == 1 {
                    timing.firstAttemptSeconds = Date().timeIntervalSince(attemptStarted)
                    timing.firstFailure = lastError
                    Log.write(String(format: "sign attempt 1 failed after %.1fs, retrying: %@", timing.firstAttemptSeconds ?? 0, lastError))
                }
                try? FileManager.default.removeItem(at: output)
            }
        }
        throw Failure.failed(lastError)
    }

    private func run(input: URL, output: URL, timeout: Double) -> Result<Data, Failure> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["sign", "--mode", "anyone", "--input", input.path, "--output", output.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }

        do { try process.run() } catch { return .failure(.failed("could not start shortcuts: \(error.localizedDescription)")) }

        if exited.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return .failure(.failed("signing timed out"))
        }

        let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if process.terminationStatus == 0, let signed = try? Data(contentsOf: output) {
            if signed.starts(with: Self.signedMagic) { return .success(signed) }
            return .failure(.failed("signer returned an unexpected file"))
        }

        let reason = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").last.map(String.init) ?? "signing failed"
        return .failure(.failed(String(reason.prefix(200))))
    }
}
