// ===================================
// Log Step Intent
// v0.0.6 BUILD 2026-12-17 17:55
// Cherri Shortcuts' first own Shortcuts action: Log Step adds one line, made of one or more messages and an optional level, to the in-app log without opening the app.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents

// ===================================
// LOG STEP
// ===================================

// The type name and the parameter keys ("messages", "level") are saved inside every shortcut that uses this action, so none of them change once this ships. "level" is optional with a default, so shortcuts saved before it existed keep working untouched.
struct LogStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Step"
    static let description = IntentDescription(
        "Records shortcut data in Cherri's developer log, with timestamps and selectable Info, Success, Warning, or Error levels. Log text, JSON, and other data to inspect execution and troubleshoot your shortcuts.",
        categoryName: "Cherri Shortcuts"
    )

    // The whole point is logging mid-shortcut without pulling the app up over it.
    static let openAppWhenRun = false

    // A list, so the action shows a + button: each slot takes typed text or a variable from any earlier action.
    @Parameter(title: "Messages")
    var messages: [String]

    @Parameter(title: "Level", default: .info)
    var level: LogLevel

    // Level sits in the optional section so the action still reads as a one-liner until someone wants it.
    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$messages)") {
            \.$level
        }
    }

    func perform() async throws -> some IntentResult {
        // One run of the action is one log line, so several messages become several lines inside it.
        let message = messages.joined(separator: "\n")
        IntentLogStore.append(kind: "step", message: message, level: level)
        return .result()
    }
}
