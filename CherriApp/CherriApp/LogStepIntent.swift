// ===================================
// Log Step Intent
// v0.0.2 BUILD 2026-12-02 15:50
// Cherri Shortcuts' first own Shortcuts action: Log Step adds one line to the in-app log without opening the app.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents

// ===================================
// LOG STEP
// ===================================

// The type name and the parameter key ("message") are saved inside every shortcut that uses this action, so neither changes once this ships.
struct LogStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Step"
    static let description = IntentDescription(
        "Adds a line to the Cherri Shortcuts log, with the time it ran. Open the log in the app to see where a shortcut got to.",
        categoryName: "Cherri Shortcuts"
    )

    // The whole point is logging mid-shortcut without pulling the app up over it.
    static let openAppWhenRun = false

    @Parameter(title: "Message")
    var message: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$message)")
    }

    func perform() async throws -> some IntentResult {
        IntentLogStore.append(kind: "step", message: message)
        return .result()
    }
}
