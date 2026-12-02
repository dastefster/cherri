//
//  CherriAppTests.swift
//  CherriAppTests
//
//  Created by Stefan Hottel on 10/15/26.
//

import Testing
import UIKit
@testable import CherriApp

struct CherriAppTests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
    }

    // ===================================
    // GLYPH PREVIEWS
    // ===================================

    // The SF Symbol names in GlyphPreviews were checked on a Mac; this runs the same check on the iOS runtime the app ships on, so a name that doesn't exist here fails the build instead of showing a blank tile.
    @Test func glyphPreviewSymbolsExistOnIOS() {
        var missing: [String] = []

        for (glyph, preview) in GlyphPreviews.overrides {
            if case .symbol(let name) = preview, UIImage(systemName: name) == nil {
                missing.append("\(glyph) -> \(name)")
            }
        }

        for glyph in ShortcutGlyphs.all {
            if let name = glyph.symbol, UIImage(systemName: name) == nil {
                missing.append("\(glyph.name) -> \(name) (catalog)")
            }
        }

        #expect(missing.isEmpty, "Missing SF Symbols: \(missing.sorted())")
    }

    @Test func glyphPreviewKeysAreRealGlyphs() {
        let names = Set(ShortcutGlyphs.all.map(\.name))
        let unknown = GlyphPreviews.overrides.keys.filter { !names.contains($0) }

        #expect(unknown.isEmpty, "Overrides for glyphs that don't exist: \(unknown.sorted())")
    }

    // Every number in the generated index must have an image in GlyphArt.xcassets, so deleting or renaming an asset fails the build instead of showing a blank tile.
    @Test func glyphArtIndexMatchesAssets() {
        let bundle = Bundle(for: PremiumStore.self)
        let missing = GlyphArt.numbers.filter { UIImage(named: GlyphArt.assetName(for: $0), in: bundle, compatibleWith: nil) == nil }

        #expect(missing.isEmpty, "Indexed glyphs with no image: \(missing.sorted())")
    }

}
