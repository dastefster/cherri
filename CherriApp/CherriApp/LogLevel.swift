// ===================================
// Log Level
// v0.0.3 BUILD 2026-12-02 16:35
// The four levels a log line can carry. Log Step offers them as a dropdown, and the log screen uses them for icons, colors and filtering.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents

// ===================================
// LEVEL
// ===================================

// The case names and raw values are saved inside every shortcut that picks a level, so they never change once this ships. Adding a new level later is safe; renaming or removing one is not.
nonisolated enum LogLevel: String, Codable, CaseIterable, Sendable, AppEnum {
    case info
    case success
    case warning
    case error

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Level")

    static let caseDisplayRepresentations: [LogLevel: DisplayRepresentation] = [
        .info: DisplayRepresentation(title: "Info"),
        .success: DisplayRepresentation(title: "Success"),
        .warning: DisplayRepresentation(title: "Warning"),
        .error: DisplayRepresentation(title: "Error")
    ]

    // The word the log screen shows above a line. Display only, so it can change freely.
    var title: String {
        switch self {
        case .info: "Info"
        case .success: "Success"
        case .warning: "Warning"
        case .error: "Error"
        }
    }

    // What the log screen draws beside a line. Display only, so these can change freely.
    var symbolName: String {
        switch self {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }
}
