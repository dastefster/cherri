// ===================================
// Link Test Intent
// v0.0.1 BUILD 2026-12-04 18:10
// Debug-only experiment: puts several kinds of links in an action's info sheet (and in a parameter's description) to find out which ones show up as tappable and where each one goes.
// dev by @dastefster 🍒🔨
// ===================================

#if DEBUG
import AppIntents
import Foundation

// ===================================
// LINK TEST
// ===================================

// THROWAWAY: lives only in debug builds and is never meant to ship. It exists to settle one question before the "Send App Actions to Cherri" action is built: can the info (i) sheet hold a link that opens an email, or a web page, or does a link only scroll the sheet?
struct LinkTestIntent: AppIntent {
    static let title: LocalizedStringResource = "Link Test"
    static let description = IntentDescription(
        """
        Debug only. Tap each numbered link and note whether it is blue, and what happens.

        1. Plain web address: https://cherrilang.org/language/

        2. Plain email link: mailto:dastefster@gmail.com?subject=Cherri%20action%20submission

        3. Markdown web link: [Cherri docs](https://cherrilang.org/language/)

        4. Markdown email link: [Email test](mailto:dastefster@gmail.com?subject=Cherri%20action%20submission&body=Link%20test)

        5. Markdown Shortcuts link: [Open Shortcuts](shortcuts://)

        Note: the parameter below has a link in its own description too.
        """,
        categoryName: "Debugging"
    )

    static let openAppWhenRun = false

    // The link in this description tests the parameter rows of the sheet, which are formatted separately from the top text.
    @Parameter(
        title: "Note",
        description: "Parameter link test: [Email test](mailto:dastefster@gmail.com?subject=Cherri%20action%20submission) and https://cherrilang.org/language/"
    )
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Link test \(\.$note)")
    }

    func perform() async throws -> some IntentResult {
        return .result()
    }
}
#endif
