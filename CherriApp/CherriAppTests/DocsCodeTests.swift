// ===================================
// Docs Code Tests
// v0.0.2 BUILD 2026-12-25 17:58
// Compiles every code sample in the Guide and the Documentation, so nothing the app teaches can be wrong. Also checks when the AI setup shows by itself.
// dev by @dastefster 🍒🔨
// ===================================

import Cherri
import Foundation
import Testing
@testable import CherriApp

@MainActor
struct DocsCodeTests {
    @Test func everySampleCompiles() {
        for section in guideSections + docTopics {
            var earlier = ""
            for block in section.blocks {
                guard case .code(let source) = block else { continue }

                // A sample can lean on a variable from the one before it, the way it reads on the page.
                let alone = message(for: source)
                if let alone, message(for: earlier + source) != nil {
                    Issue.record("\(section.title): \(source)\n\(alone)")
                }
                earlier += source + "\n"
            }
        }
    }

    @Test func aiSetupShowsOnceAndOnlyInItsVersion() {
        #expect(AISetupIntro.isDue(seen: false, running: "1.2.0"))
        #expect(!AISetupIntro.isDue(seen: true, running: "1.2.0"))
        #expect(!AISetupIntro.isDue(seen: false, running: "1.2.1"))
    }

    private func message(for source: String) -> String? {
        var error: NSError?
        return CherriCompile(source, "Sample", &error) == nil ? error?.localizedDescription ?? "Unknown error" : nil
    }
}
