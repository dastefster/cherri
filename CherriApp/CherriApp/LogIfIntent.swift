// ===================================
// Log If Intent
// v0.0.2 BUILD 2026-12-19 06:55
// Cherri Shortcuts' conditional logger: compares a value, then adds one line to the in-app log if it matches and, if you like, a different line if it doesn't, without opening the app.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import UniformTypeIdentifiers

// ===================================
// LOG IF
// ===================================

// The type name and the parameter keys (input, condition, comparisonValue, caseSensitive, thenMessages, thenLevel, thenTitle, otherwiseMessages, otherwiseLevel, otherwiseTitle, includeDeviceDetails, attachments) are saved inside every shortcut that uses this action, so none of them change once this ships. Everything past the first five is optional, so new ones can be added later without touching shortcuts saved before them.
struct LogIfIntent: AppIntent {
    static let title: LocalizedStringResource = "Log If"
    static let description = IntentDescription(
        """
        Logs only when a condition is met, like an If action for Cherri's developer log. Compare a value, then choose what to log when it matches and, if you like, what to log when it doesn't. A side with no messages logs nothing.

        • Input: The value to check.
        • Condition: How to compare the input: is, is not, contains, does not contain, begins with, ends with, has any value, or does not have any value.
        • Value: What to compare the input against. Not needed for the two "any value" conditions.
        • Case Sensitive: On by default. Turn it off to ignore uppercase and lowercase when comparing.
        • Messages: What to log. Several messages are joined, one per line, into a single log entry. There is one set for when the condition is met and one for when it isn't.
        • Level and Title: Optional for each side. Level is Info, Success, Warning, or Error, and defaults to Info. A title is shown above the message in the log and is searchable.
        • Attachments: Files or images to keep with the entry, whichever side logs. Images show as thumbnails, and any file can be opened from the log. Each file can be up to 25 MB, and the log keeps up to 150 MB of attachments in total, removing the oldest first.
        • Include Device Details: Adds the iOS version, device, app version, network, battery, Low Power Mode, and thermal state to the entry. Off by default.
        """,
        categoryName: "Cherri Shortcuts"
    )

    // Same reason as Log Step: logging mid-shortcut shouldn't pull the app up over it.
    static let openAppWhenRun = false

    // Optional on purpose: an empty variable arrives as nothing, and "has any value" has to be able to see that.
    @Parameter(title: "Input")
    var input: String?

    @Parameter(title: "Condition", default: .isEqual)
    var condition: LogCondition

    @Parameter(title: "Value")
    var comparisonValue: String?

    @Parameter(title: "Case Sensitive", default: true)
    var caseSensitive: Bool

    @Parameter(title: "Then Messages")
    var thenMessages: [String]

    @Parameter(title: "Then Level", default: .info)
    var thenLevel: LogLevel

    @Parameter(title: "Then Title")
    var thenTitle: String?

    // Defaults to nothing, so "log only when true" needs no second set of messages.
    @Parameter(title: "Otherwise Messages", default: [])
    var otherwiseMessages: [String]

    @Parameter(title: "Otherwise Level", default: .info)
    var otherwiseLevel: LogLevel

    @Parameter(title: "Otherwise Title")
    var otherwiseTitle: String?

    @Parameter(title: "Include Device Details", default: false)
    var includeDeviceDetails: Bool

    // One list for both sides: the files describe the moment being logged, not the branch. They are only kept when a side actually logs.
    @Parameter(title: "Attachments", default: [], supportedContentTypes: [.item])
    var attachments: [IntentFile]

    // The two "any value" conditions have nothing to compare against, so the value and case sensitivity step aside for them.
    static var parameterSummary: some ParameterSummary {
        Switch(\.$condition) {
            Case(.hasAnyValue) {
                Summary("If \(\.$input) \(\.$condition), log \(\.$thenMessages), otherwise log \(\.$otherwiseMessages)") {
                    \.$thenLevel
                    \.$thenTitle
                    \.$otherwiseLevel
                    \.$otherwiseTitle
                    \.$attachments
                    \.$includeDeviceDetails
                }
            }
            Case(.doesNotHaveAnyValue) {
                Summary("If \(\.$input) \(\.$condition), log \(\.$thenMessages), otherwise log \(\.$otherwiseMessages)") {
                    \.$thenLevel
                    \.$thenTitle
                    \.$otherwiseLevel
                    \.$otherwiseTitle
                    \.$attachments
                    \.$includeDeviceDetails
                }
            }
            DefaultCase {
                Summary("If \(\.$input) \(\.$condition) \(\.$comparisonValue), log \(\.$thenMessages), otherwise log \(\.$otherwiseMessages)") {
                    \.$caseSensitive
                    \.$thenLevel
                    \.$thenTitle
                    \.$otherwiseLevel
                    \.$otherwiseTitle
                    \.$attachments
                    \.$includeDeviceDetails
                }
            }
        }
    }

    func perform() async throws -> some IntentResult {
        let passed = condition.matches(input: input, comparison: comparisonValue, caseSensitive: caseSensitive)
        let messages = passed ? thenMessages : otherwiseMessages
        let level = passed ? thenLevel : otherwiseLevel
        let title = passed ? thenTitle : otherwiseTitle

        // An empty variable arrives as one empty message, which counts as nothing to log.
        guard messages.contains(where: { !$0.isEmpty }) else { return .result() }

        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        // Skipped while logging is paused, since the line would be dropped anyway.
        let details = includeDeviceDetails && !IntentLogStore.isPaused ? await DeviceDetails.collect() : nil
        // The files are kept only now that a side is really logging, so a branch that logs nothing never copies them.
        let id = UUID()
        let kept = IntentLogStore.isPaused ? [] : LogMedia.shared.store(attachments, entryID: id)
        IntentLogStore.append(
            id: id,
            kind: "log-if",
            message: messages.joined(separator: "\n"),
            level: level,
            title: cleanTitle?.isEmpty == false ? cleanTitle : nil,
            deviceDetails: details,
            attachments: kept
        )
        return .result()
    }
}
