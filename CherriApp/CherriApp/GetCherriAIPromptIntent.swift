// ===================================
// Get Cherri AI Prompt Intent
// v0.0.2 BUILD 2026-12-17 05:35
// A Shortcuts action that hands back the full "write this in Cherri" prompt for a request, so a Use Model action can write the code. The prompt lives in the app, not in the shortcut.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import Foundation

// ===================================
// GET CHERRI AI PROMPT
// ===================================

// The type name and the parameter key ("request") are saved inside every shortcut that uses this action, so neither changes once this ships.
struct GetCherriAIPromptIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Cherri AI Prompt"
    static let description = IntentDescription(
        "Gives you the instructions that teach an AI model to write Cherri code. Pass the result to a Use Model action to turn a plain-English request into a shortcut.",
        categoryName: "Cherri Shortcuts"
    )

    // Nothing here needs the app on screen, and the result goes straight on to the next action.
    static let openAppWhenRun = false

    @Parameter(title: "Request")
    var request: String

    static var parameterSummary: some ParameterSummary {
        Summary("Get Cherri AI prompt for \(\.$request)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // The prompt ends where the request begins, so the model reads the request last.
        let prompt = CherriAIPrompt.text + "\n\nREQUEST:\n" + request
        DiagnosticLog.log("intent", "Get Cherri AI Prompt: built \(prompt.count) characters for a \(request.count) character request", level: .success)
        Self.debugLog("built a prompt of \(prompt.count) characters for a request of \(request.count) characters")
        return .result(value: prompt)
    }

    // ===================================
    // HELPERS
    // ===================================

    // Only in debug builds: a release build writes nothing to the log that the person didn't ask for with Log Step.
    private static func debugLog(_ message: String) {
        #if DEBUG
        IntentLogStore.append(kind: "ai-prompt", message: message)
        #endif
    }
}
