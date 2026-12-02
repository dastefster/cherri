
// ===================================
// Edit in Cherri Intent
// v0.0.1 BUILD 2026-12-02 11:40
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
        "Opens Cherri Shortcuts with this Cherri code loaded in the editor, ready to edit and compile.",
        categoryName: "Cherri Shortcuts"
    )

    // The whole point is landing in the editor with the code in it.
    static let openAppWhenRun = true

    // Code needs the keyboard left alone: no smart quotes or dashes, no autocorrect, and room for many lines.
    @Parameter(
        title: "Code",
        inputOptions: String.IntentInputOptions(capitalizationType: .none, multiline: true, autocorrect: false, smartQuotes: false, smartDashes: false)
    )
    var code: String

    static var parameterSummary: some ParameterSummary {
        Summary("Edit \(\.$code) in Cherri")
    }

    func perform() async throws -> some IntentResult {
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EditInCherriError.noCode
        }
        guard PendingEdit.save(code) else {
            throw EditInCherriError.couldNotHandOver
        }

        // The app picks the code up when it becomes active; this covers the case where it was already open.
        NotificationCenter.default.post(name: PendingEdit.savedNotification, object: nil)
        return .result()
    }
}
