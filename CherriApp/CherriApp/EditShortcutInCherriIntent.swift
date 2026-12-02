// ===================================
// Edit Shortcut in Cherri Intent
// v0.0.2 BUILD 2026-12-02 18:25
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
            return "This doesn't look like a shortcut Cherri can read."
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
        "Opens Cherri Shortcuts with a shortcut turned into Cherri code in the editor. Choose the shortcut with Get My Shortcuts and Choose from List.",
        categoryName: "Cherri Shortcuts"
    )

    // The whole point is landing in the editor with the code in it.
    static let openAppWhenRun = true

    // Typed as a shortcut file, like Get Cherri Code. Get My Shortcuts fed straight into this slot does NOT mean "the shortcut that is running" (phone test, 2026-12-02: it handed over a different one), so the person picks with Choose from List first.
    @Parameter(title: "Shortcut", supportedContentTypes: [UTType(importedAs: "com.apple.shortcut")])
    var shortcut: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Edit \(\.$shortcut) in Cherri")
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
