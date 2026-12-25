
// ===================================
// Edit in Cherri Intent
// v0.0.4 BUILD 2026-12-25 18:18
// Cherri Shortcuts' second real Shortcuts action: hands Cherri code to the app, which opens with the code loaded in the editor, ready to edit and compile.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import Foundation

// ===================================
// ERRORS
// ===================================

nonisolated enum EditInCherriError: Error, CustomLocalizedStringResourceConvertible {
    case noCode
    case couldNotHandOver

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noCode:
            return "There's no Cherri code to edit."
        case .couldNotHandOver:
            return "Cherri couldn't pass the code to the app. Try again."
        }
    }
}

// ===================================
// EDIT IN CHERRI
// ===================================

// The type name and the parameter key ("code") are saved inside every shortcut that uses this action, so neither changes once this ships.
struct EditInCherriIntent: AppIntent {
    static let title: LocalizedStringResource = "Edit in Cherri"
    static let description = IntentDescription(
        "Master your Cherri code in the editor. Opens Cherri Shortcuts with your code loaded and ready to edit and compile.",
        categoryName: "Cherri Shortcuts"
    )

    // The app only comes forward once the code is checked and saved, so bad input fails in Shortcuts without a pointless flash of the editor.
    // (openAppWhenRun opened the app before perform() ran, which is why a bad input still opened it.)
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    // Code needs the keyboard left alone: no smart quotes or dashes, no autocorrect, and room for many lines.
    @Parameter(
        title: "Code",
        inputOptions: String.IntentInputOptions(capitalizationType: .none, multiline: true, autocorrect: false, smartQuotes: false, smartDashes: false)
    )
    var code: String

    static var parameterSummary: some ParameterSummary {
        // Worded differently from Edit Shortcut in Cherri ("Edit shortcut ...") because the two looked identical in the Shortcuts editor. Only the wording changes; saved shortcuts use the type name and parameter key.
        Summary("Edit code \(\.$code) in Cherri")
    }

    func perform() async throws -> some IntentResult {
        let code = AIAnswer.unfenced(code)
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EditInCherriError.noCode
        }
        guard PendingEdit.save(code) else {
            throw EditInCherriError.couldNotHandOver
        }

        // Bring the app forward now that there is something to show. If that can't happen, the saved code is taken back so it doesn't surprise the person the next time they open the app.
        do {
            try await continueInForeground(alwaysConfirm: false)
        } catch {
            _ = PendingEdit.take()
            throw error
        }

        // The app picks the code up when it becomes active; this covers the case where it was already open.
        NotificationCenter.default.post(name: PendingEdit.savedNotification, object: nil)
        return .result()
    }
}
