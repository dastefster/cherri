// ===================================
// Make Shortcut From Cherri Code Intent
// v0.0.8 BUILD 2026-12-25 18:18
// A Shortcuts action that compiles Cherri code, signs it the way Export does, and returns the finished .shortcut file, so a shortcut can hand it straight to the Shortcuts import screen without opening the app. Notes an AI left about missing steps become a Comment action at the top.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import Cherri
import Foundation
import UniformTypeIdentifiers

// ===================================
// ERRORS
// ===================================

// What Shortcuts shows when the action fails. The compile message comes straight from the compiler, so the person can see what to fix or hand it back to the model.
nonisolated enum MakeShortcutError: Error, CustomLocalizedStringResourceConvertible {
    case emptyCode
    case compile(String)
    case nothingToBuild(String)
    case signing(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .emptyCode:
            return "There's no code to build. Pass Cherri code into this action."
        case .compile(let message):
            return "Cherri couldn't compile this code: \(message)"
        case .nothingToBuild(let message):
            return "Cherri didn't build a shortcut. \(message)"
        case .signing(let message):
            return "Cherri compiled the code but couldn't sign it. \(message)"
        }
    }
}

// ===================================
// MAKE SHORTCUT FROM CHERRI CODE
// ===================================

// The type name and the parameter key ("code") are saved inside every shortcut that uses this action, so neither changes once this ships.
struct MakeShortcutFromCherriCodeIntent: AppIntent {
    static let title: LocalizedStringResource = "Make Shortcut from Cherri Code"
    static let description = IntentDescription(
        "Compiles Cherri code and signs it, then gives you back a shortcut file ready to run.",
        categoryName: "Cherri Shortcuts"
    )

    // Nothing here needs the app on screen, and the file goes straight on to the next action.
    static let openAppWhenRun = false

    @Parameter(title: "Code")
    var code: String

    static var parameterSummary: some ParameterSummary {
        Summary("Make a shortcut from \(\.$code)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let source = AIAnswer.unfenced(code).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { throw MakeShortcutError.emptyCode }
        let name = Self.shortcutName(from: source)
        DiagnosticLog.log("intent", "Make Shortcut from Cherri Code: started (\(source.split(separator: "\n", omittingEmptySubsequences: false).count) lines)", detail: source)

        // Compiled off the main thread, the same way Export does it.
        var plist: Data
        do {
            plist = try await Self.compile(source)
        } catch {
            DiagnosticLog.log("compile", "Failed (Make Shortcut action): \(error.localizedDescription)", level: .error)
            Self.debugLog("compile failed for \"\(name)\": \(error.localizedDescription)")
            throw MakeShortcutError.compile(error.localizedDescription)
        }

        // Code made only of "// MISSING:" comments compiles without error into a shortcut with nothing in it. Handing that back looked like a success, so say what is missing instead.
        if EmptyShortcutCheck.actionCount(inPlist: plist) == 0 {
            let message = EmptyShortcutCheck.message(for: source)
            DiagnosticLog.log("intent", "Make Shortcut from Cherri Code: nothing to build. \(message)", level: .error)
            throw MakeShortcutError.nothingToBuild(message)
        }

        // After the check above, which has to count only what the code itself does. The notes are extra, so if they won't compile the shortcut goes out without them.
        if let annotated = AIAnswer.addingNotes(to: source) {
            do {
                plist = try await Self.compile(annotated)
                DiagnosticLog.log("intent", "Make Shortcut from Cherri Code: added the code's MISSING and TODO notes as a comment")
            } catch {
                DiagnosticLog.log("intent", "Make Shortcut from Cherri Code: couldn't add the notes: \(error.localizedDescription)", level: .warning)
            }
        }

        if EmptyShortcutCheck.triggerCount(inPlist: plist) > 0 {
            DiagnosticLog.log("intent", "Make Shortcut from Cherri Code: \(EmptyShortcutCheck.triggerNotice)")
        }

        // The same signer Export uses, so "My Mac" never falls back to the developer's server.
        let signed: Data
        do {
            signed = try await ShortcutSigner.sign(plist: plist, name: name, compilerVersion: CherriCompilerVersion())
        } catch {
            Self.debugLog("signing failed for \"\(name)\": \(error.localizedDescription)")
            throw MakeShortcutError.signing(error.localizedDescription)
        }

        DiagnosticLog.log("intent", "Make Shortcut from Cherri Code: done, \(signed.count) bytes", level: .success)
        Self.debugLog("\"\(name)\": signed \(signed.count) bytes")
        let file = IntentFile(data: signed, filename: "\(name).shortcut", type: UTType(importedAs: "com.apple.shortcut"))
        return .result(value: file)
    }

    // ===================================
    // HELPERS
    // ===================================

    private static func compile(_ source: String) async throws -> Data {
        try await Task.detached(priority: .userInitiated) { () throws -> Data in
            var error: NSError?
            guard let data = CherriCompile(source, "Shortcut", &error) else {
                throw error ?? NSError(domain: "CherriApp", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unknown error"])
            }
            return data
        }.value
    }

    // Same rule as Export: the name comes from "#define name", falls back to "Shortcut", and file-name-hostile characters are swapped out.
    // This copies ContentView's private helper, so a later cleanup can move both onto one shared function.
    static func shortcutName(from code: String) -> String {
        let fallback = "Shortcut"
        guard let regex = try? NSRegularExpression(pattern: #"^[ \t]*#define[ \t]+name[ \t]+(.+?)[ \t]*$"#, options: [.anchorsMatchLines]),
              let match = regex.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)),
              let range = Range(match.range(at: 1), in: code) else { return fallback }
        let cleaned = String(code[range])
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? fallback : String(cleaned.prefix(80))
    }

    // Only in debug builds: a release build writes nothing to the log that the person didn't ask for with Log Step.
    private static func debugLog(_ message: String) {
        #if DEBUG
        IntentLogStore.append(kind: "make-shortcut", message: message)
        #endif
    }
}
