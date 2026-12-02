
// ===================================
// Pending Edit Handoff
// v0.0.1 BUILD 2026-12-02 11:40
// Carries Cherri code from the Edit in Cherri action to the editor. The action saves the code to a file in the shared App Group; the editor takes it once, the moment the app is active.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// HANDOFF
// ===================================

// nonisolated on purpose: the project defaults to the main actor, and an intent can run while no UI is up.
nonisolated enum PendingEdit {
    // Posted by the action after saving, for when the app is already running and has no reason to re-check on its own.
    static let savedNotification = Notification.Name("CherriPendingEditSaved")

    // Keep identical to SharedImport.groupID and the entitlements.
    private static let groupID = "group.com.dastefster.CherriApp"
    private static let fileName = "pending-edit.txt"

    // Code left unclaimed this long was probably forgotten, and loading it later with no warning would be a surprise. Same window as a shared link.
    private static let maxAge: TimeInterval = 15 * 60

    private static let lock = NSLock()

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    // ===================================
    // SAVE
    // ===================================

    // False when the shared container isn't reachable or the write fails, so the action can say so instead of opening an app with nothing in it.
    static func save(_ code: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL else { return false }
        do {
            // Until-first-unlock, not the default, because a Shortcuts automation can run while the phone is locked.
            try Data(code.utf8).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    // ===================================
    // TAKE
    // ===================================

    // Returns the saved code once and deletes it, so the app becoming active and the notification arriving together load it only once.
    static func take() -> String? {
        lock.lock()
        defer { lock.unlock() }

        guard let url = fileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        defer { try? FileManager.default.removeItem(at: url) }

        let saved = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        guard let saved, Date().timeIntervalSince(saved) <= maxAge else { return nil }
        guard let data = try? Data(contentsOf: url), let code = String(data: data, encoding: .utf8) else { return nil }

        return code
    }
}
