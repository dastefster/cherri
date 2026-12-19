// ===================================
// Log Step Intent
// v0.0.9 BUILD 2026-12-19 06:45
// Cherri Shortcuts' first own Shortcuts action: Log Step adds one line, made of one or more messages, an optional level and title, optional files or images, and optionally the device's details, to the in-app log without opening the app.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import UniformTypeIdentifiers

// ===================================
// LOG STEP
// ===================================

// The type name and the parameter keys ("messages", "level", "title", "attachments", "includeDeviceDetails") are saved inside every shortcut that uses this action, so none of them change once this ships. "level", "title", "attachments" and "includeDeviceDetails" are optional, so shortcuts saved before they existed keep working untouched.
struct LogStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Step"
    static let description = IntentDescription(
        """
        Records shortcut data in Cherri's developer log, with timestamps and selectable Info, Success, Warning, or Error levels. Log text, JSON, and other data to inspect execution and troubleshoot your shortcuts.

        • Messages: What to log. Several messages are joined, one per line, into a single log entry.
        • Level: Info, Success, Warning, or Error. Defaults to Info.
        • Title: An optional heading shown above the message in the log. Titles are searchable.
        • Attachments: Files or images to keep with the line. Images show as thumbnails, and any file can be opened from the log. Each file can be up to 25 MB, and the log keeps up to 150 MB of attachments in total, removing the oldest first.
        • Include Device Details: Adds the iOS version, device, app version, network, battery, Low Power Mode, and thermal state to the entry. Off by default.
        """,
        categoryName: "Cherri Shortcuts"
    )

    // The whole point is logging mid-shortcut without pulling the app up over it.
    static let openAppWhenRun = false

    // A list, so the action shows a + button: each slot takes typed text or a variable from any earlier action.
    @Parameter(title: "Messages")
    var messages: [String]

    @Parameter(title: "Level", default: .info)
    var level: LogLevel

    @Parameter(title: "Title")
    var title: String?

    // Any file type, and an image from an earlier action arrives here as a file too.
    @Parameter(title: "Attachments", default: [], supportedContentTypes: [.item])
    var attachments: [IntentFile]

    @Parameter(title: "Include Device Details", default: false)
    var includeDeviceDetails: Bool

    // Everything past the messages sits in the optional section so the action still reads as a one-liner until someone wants more.
    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$messages)") {
            \.$level
            \.$title
            \.$attachments
            \.$includeDeviceDetails
        }
    }

    func perform() async throws -> some IntentResult {
        // One run of the action is one log line, so several messages become several lines inside it.
        let message = messages.joined(separator: "\n")
        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        // Skipped while logging is paused, since the line would be dropped anyway.
        let details = includeDeviceDetails && !IntentLogStore.isPaused ? await DeviceDetails.collect() : nil
        // The files are kept under the line's id before the line is written, so a line never points at files that aren't there yet. Skipped while paused, like the line itself.
        let id = UUID()
        let kept = IntentLogStore.isPaused ? [] : LogMedia.shared.store(attachments, entryID: id)
        IntentLogStore.append(
            id: id,
            kind: "step",
            message: message,
            level: level,
            title: cleanTitle?.isEmpty == false ? cleanTitle : nil,
            deviceDetails: details,
            attachments: kept
        )
        return .result()
    }
}
