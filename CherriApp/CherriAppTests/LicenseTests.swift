// ===================================
// License Tests
// v0.0.1 BUILD 2027-01-01 08:21
// Checks that the full GPL and the library licenses are really inside the app, and that joining the GPL's lines for the phone doesn't change a word.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Testing
@testable import CherriApp

@MainActor
struct LicenseTests {

    // ===================================
    // TESTS
    // ===================================

    @Test func theWholeGPLIsInTheApp() {
        #expect(GPLText.full.contains("GNU GENERAL PUBLIC LICENSE"))
        #expect(GPLText.full.contains("END OF TERMS AND CONDITIONS"))

        let original = GPLText.full.split(whereSeparator: \.isWhitespace)
        let shown = GPLText.paragraphs.joined(separator: " ").split(whereSeparator: \.isWhitespace)
        #expect(original.count > 2500)
        #expect(original == shown)
    }

    @Test func everyLibraryHasItsLicense() {
        #expect(ThirdPartyLicense.all.count >= 30)
        #expect(ThirdPartyLicense.all.allSatisfy { $0.text.count > 200 })
    }
}
