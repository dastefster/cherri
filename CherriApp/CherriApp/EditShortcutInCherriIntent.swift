// ===================================
// Edit Shortcut in Cherri Intent
// v0.0.4 BUILD 2026-12-17 17:21
// Cherri Shortcuts' fourth real Shortcuts action: hand it a shortcut (pick one with Get My Shortcuts and Choose from List) and that shortcut turns into Cherri code and opens in the editor. Works from the shortcut file itself, so it needs no iCloud link and no internet.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import Foundation
import UniformTypeIdentifiers

// ===================================
// ERRORS
// ===================================

nonisolated enum EditShortcutInCherriError: Error, CustomLocalizedStringResourceConvertible {
    case notAShortcut
    case cannotDecompile
    case couldNotHandOver

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notAShortcut:
            return "Cherri needs a shortcut here, not text. Pick one with Get My Shortcuts and Choose from List, then use that."
        case .cannotDecompile:
            return "Cherri couldn't turn this shortcut into code yet. It may use an action Cherri doesn't know."
        case .couldNotHandOver:
            return "Cherri couldn't pass the code to the app. Try again."
        }
    }
}

// ===================================
// EDIT SHORTCUT IN CHERRI
// ===================================

// The type name and the parameter key ("shortcut") are saved inside every shortcut that uses this action, so neither changes once this ships.
struct EditShortcutInCherriIntent: AppIntent {
    static let title: LocalizedStringResource = "Edit Shortcut in Cherri"
    static let description = IntentDescription(
        "Imports an existing shortcut into Cherri, converting it into Cherri code and opening it directly in the editor. Select a shortcut using Get My Shortcuts and Choose from List.",
        categoryName: "Cherri Shortcuts"
    )

    // The app only comes forward once the shortcut is read and turned into code, so a wrong input (text instead of a shortcut) fails in Shortcuts without a pointless flash of the editor.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    // Typed as a shortcut file, like Get Cherri Code. Get My Shortcuts fed straight into this slot does NOT mean "the shortcut that is running" (phone test, 2026-12-02: it handed over a different one), so the person picks with Choose from List first.
    @Parameter(title: "Shortcut", supportedContentTypes: [UTType(importedAs: "com.apple.shortcut")])
    var shortcut: IntentFile

    static var parameterSummary: some ParameterSummary {
        // Worded differently from Edit in Cherri ("Edit code ...") because the two looked identical in the Shortcuts editor. Only the wording changes; saved shortcuts use the type name and parameter key.
        Summary("Edit shortcut \(\.$shortcut) in Cherri")
    }

    func perform() async throws -> some IntentResult {
        let name = GetCherriCodeIntent.shortcutName(of: shortcut)

        let plist: Data
        do {
            plist = try ShortcutFileReader.readPlistData(from: shortcut.data)
        } catch {
            Self.debugLog("could not read \"\(name)\": \(error)")
            throw EditShortcutInCherriError.notAShortcut
        }

        let imported: ShortcutImporter.Imported
        do {
            imported = try await ShortcutImporter.decompile(ShortcutImporter.Fetched(name: name, plist: plist, link: ""))
        } catch {
            Self.debugLog("could not decompile \"\(name)\": \(error.localizedDescription)")
            throw EditShortcutInCherriError.cannotDecompile
        }

        guard PendingEdit.save(imported.code) else {
            throw EditShortcutInCherriError.couldNotHandOver
        }

        Self.debugLog("\"\(name)\": \(imported.code.count) characters of code, \(imported.unsupportedActions.count) unsupported actions")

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

    // ===================================
    // HELPERS
    // ===================================

    // Only in debug builds: a release build writes nothing to the log that the person didn't ask for with Log Step.
    private static func debugLog(_ message: String) {
        #if DEBUG
        IntentLogStore.append(kind: "edit-shortcut", message: message)
        #endif
    }
}
