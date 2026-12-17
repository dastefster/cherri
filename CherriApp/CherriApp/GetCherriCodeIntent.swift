
// ===================================
// Get Cherri Code Intent
// v0.0.4 BUILD 2026-12-17 17:21
// Cherri Shortcuts' first real Shortcuts action: hands it a shortcut and it returns the shortcut as Cherri code, read and decompiled entirely on the device.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import Foundation
import UniformTypeIdentifiers

// ===================================
// ERRORS
// ===================================

// What Shortcuts shows when the action fails, so each message says what to do about it.
nonisolated enum GetCherriCodeError: Error, CustomLocalizedStringResourceConvertible {
    case notAShortcut
    case cannotDecompile

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notAShortcut:
            return "This doesn't look like a shortcut Cherri can read."
        case .cannotDecompile:
            return "Cherri couldn't turn this shortcut into code yet. It may use an action Cherri doesn't know."
        }
    }
}

// ===================================
// GET CHERRI CODE
// ===================================

// The type name and the parameter key ("shortcut") are saved inside every shortcut that uses this action, so neither changes once this ships.
struct GetCherriCodeIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Cherri Code"
    static let description = IntentDescription(
        "Unlock the inner workings of your shortcuts. Convert any shortcut into readable Cherri code, exposing its complete structure and logic for inspection and development like never before.",
        categoryName: "Cherri Shortcuts"
    )

    // Nothing here needs the app on screen, and the result goes straight on to the next action.
    static let openAppWhenRun = false

    // Typed as a shortcut file so Shortcuts only offers real shortcuts. Proven on a phone with a shortcut picked from Choose from List.
    @Parameter(title: "Shortcut", supportedContentTypes: [UTType(importedAs: "com.apple.shortcut")])
    var shortcut: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Get Cherri code from \(\.$shortcut)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let name = Self.shortcutName(of: shortcut)

        let plist: Data
        do {
            plist = try ShortcutFileReader.readPlistData(from: shortcut.data)
        } catch {
            DiagnosticLog.log("intent", "Get Cherri Code: the input isn't a readable shortcut file (\(error))", level: .error)
            Self.debugLog("could not read \"\(name)\": \(error)")
            throw GetCherriCodeError.notAShortcut
        }

        do {
            let imported = try await ShortcutImporter.decompile(ShortcutImporter.Fetched(name: name, plist: plist, link: ""))
            DiagnosticLog.log("intent", "Get Cherri Code: \(imported.code.count) characters, \(imported.unsupportedActions.count) unsupported actions", level: .success)
            Self.debugLog("\"\(name)\": \(imported.code.count) characters of code, \(imported.unsupportedActions.count) unsupported actions")
            return .result(value: imported.code)
        } catch {
            DiagnosticLog.log("intent", "Get Cherri Code: decompile failed: \(error.localizedDescription)", level: .error)
            Self.debugLog("could not decompile \"\(name)\": \(error.localizedDescription)")
            throw GetCherriCodeError.cannotDecompile
        }
    }

    // ===================================
    // HELPERS
    // ===================================

    // The file is named after the shortcut, and the importer wants that name back as "#define name".
    static func shortcutName(of file: IntentFile) -> String {
        let name = (file.filename as NSString).deletingPathExtension
        return name.isEmpty ? "Shortcut" : name
    }

    // Only in debug builds: a release build writes nothing to the log that the person didn't ask for with Log Step.
    private static func debugLog(_ message: String) {
        #if DEBUG
        IntentLogStore.append(kind: "decompile", message: message)
        #endif
    }
}
