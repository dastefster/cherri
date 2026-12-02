// ===================================
// Edit Shortcut in Cherri Intent
// v0.0.1 BUILD 2026-12-02 17:15
// Cherri Shortcuts' third real Shortcuts action: put it at the bottom of a shortcut, after Get My Shortcuts, and the shortcut turns into Cherri code and opens in the editor. Works from the shortcut file itself, so it needs no iCloud link and no internet.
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
        "Opens Cherri Shortcuts with this shortcut turned into Cherri code in the editor. Put it at the bottom of a shortcut, right after Get My Shortcuts, to open that shortcut itself.",
        categoryName: "Cherri Shortcuts"
    )

    // The whole point is landing in the editor with the code in it.
    static let openAppWhenRun = true

    // Typed as a shortcut file, like Get Cherri Code. Get My Shortcuts fed straight into a file slot hands over the shortcut that is running, which is what makes "send this shortcut" possible without a link.
    @Parameter(title: "Shortcut", supportedContentTypes: [UTType(importedAs: "com.apple.shortcut")])
    var shortcut: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Edit \(\.$shortcut) in Cherri")
    }

    func perform() async throws -> some IntentResult {
        let name = GetCherriCodeIntent.shortcutName(of: shortcut)

        let plist: Data
        do {
            plist = Self.removingTrailingHandoff(from: try ShortcutFileReader.readPlistData(from: shortcut.data))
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

    // The shortcut being sent ends with this action and the Get My Shortcuts before it. Those two only exist to do the sending, so they are cut before decompiling, and the person's code doesn't end with lines they never wrote.
    private static func removingTrailingHandoff(from data: Data) -> Data {
        guard
            var plist = try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil) as? [String: Any],
            var actions = plist["WFWorkflowActions"] as? [[String: Any]],
            let last = actions.last,
            identifier(of: last).hasSuffix("EditShortcutInCherriIntent")
        else {
            return data
        }

        actions.removeLast()
        if let previous = actions.last, identifier(of: previous) == "is.workflow.actions.getmyworkflows" {
            actions.removeLast()
        }

        plist["WFWorkflowActions"] = actions
        return (try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)) ?? data
    }

    private static func identifier(of action: [String: Any]) -> String {
        action["WFWorkflowActionIdentifier"] as? String ?? ""
    }

    // Only in debug builds: a release build writes nothing to the log that the person didn't ask for with Log Step.
    private static func debugLog(_ message: String) {
        #if DEBUG
        IntentLogStore.append(kind: "edit-shortcut", message: message)
        #endif
    }
}
