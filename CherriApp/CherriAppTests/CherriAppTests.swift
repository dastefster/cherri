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

    // ===================================
    // UNSUPPORTED ACTION NOTICE
    // ===================================

    private static let sampleCatalog = ThirdPartyActionCatalog(actions: [
        "com.sindresorhus.Actions.CounterIntent": ThirdPartyAction(app: "Actions", title: "Counter", hasEntity: false, bundleID: "com.sindresorhus.Actions"),
        "io.tailscale.ipn.macsys.PingAppIntent": ThirdPartyAction(app: "Tailscale", title: "Ping Device", hasEntity: true, bundleID: "io.tailscale.ipn.macsys"),
    ])

    @Test func noticeForActionsAppOffersButtonAndRestartTip() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Count", identifiers: ["com.sindresorhus.Actions.CounterIntent"], catalog: Self.sampleCatalog)
        #expect(notice.offersOpenActions)
        #expect(notice.message.contains("Actions app"))
        #expect(notice.message.contains("restart your device"))
        #expect(notice.message.contains("• Counter"))
        #expect(!notice.message.contains("choose it again"))
    }

    @Test func noticeForOtherAppHidesButtonAndTipsEntity() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Ping", identifiers: ["io.tailscale.ipn.macsys.PingAppIntent"], catalog: Self.sampleCatalog)
        #expect(!notice.offersOpenActions)
        #expect(notice.message.contains("Tailscale"))
        #expect(notice.message.contains("choose it again"))
    }

    @Test func noticeForMixedAppsHidesButton() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Both", identifiers: ["com.sindresorhus.Actions.CounterIntent", "io.tailscale.ipn.macsys.PingAppIntent"], catalog: Self.sampleCatalog)
        #expect(!notice.offersOpenActions)
        #expect(notice.message.contains("other apps"))
    }

    @Test func noticeForUnknownKeepsIdentifierAndMakesNoAppClaim() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Mystery", identifiers: ["is.workflow.actions.somethingnew"], catalog: Self.sampleCatalog)
        #expect(!notice.offersOpenActions)
        #expect(notice.message.contains("is.workflow.actions.somethingnew"))
        #expect(!notice.message.contains("Actions app"))
        #expect(!notice.message.contains("kept as written"))
    }

    @Test func noticeCapsLongLists() {
        let identifiers = (1...10).map { "unknown.app.Action\($0)" }
        let notice = UnsupportedActionNotice.make(shortcutName: "Long", identifiers: identifiers, catalog: Self.sampleCatalog)
        #expect(notice.message.contains("…and 4 more"))
        #expect(!notice.message.contains("Action7"))
    }

    @Test func bundledCatalogLoadsAndKnowsCounter() {
        let catalog = ThirdPartyActionCatalog.bundled
        let entry = catalog.action(for: "com.sindresorhus.Actions.CounterIntent")
        #expect(entry?.app == "Actions")
        #expect(entry?.bundleID == UnsupportedActionNotice.actionsAppBundleID)
        // All 718 rows should be readable, not just most of them.
        #expect(catalog.actions.count == 718)
    }

    // The Actions app keeps 141 of its intents in an extension, but a phone's shortcut names them with the APP's id. Filed under the extension's id, these were all treated as unknown.
    @Test func extensionIntentsAreKnownByTheAppsId() {
        let catalog = ThirdPartyActionCatalog.bundled
        let entry = catalog.action(for: "com.sindresorhus.Actions.IsBluetoothOnIntent")
        #expect(entry?.bundleID == UnsupportedActionNotice.actionsAppBundleID)
        #expect(catalog.action(for: "com.sindresorhus.Actions.Intents-Extension.IsBluetoothOnIntent") == nil)

        let notice = UnsupportedActionNotice.make(
            shortcutName: "Bluetooth",
            identifiers: ["com.sindresorhus.Actions.IsBluetoothOnIntent", "com.sindresorhus.Actions.DateToUnixTimeIntent"],
            catalog: catalog
        )
        #expect(notice.offersOpenActions)
        #expect(!notice.message.contains("com.sindresorhus.Actions.IsBluetoothOnIntent"))
    }

    @Test func catalogKeepsGoodRowsWhenOneRowIsBroken() {
        let json = #"{"a.Good":["App","Good",0,"a"],"a.Bad":["App",null,0,"a"]}"#
        let catalog = ThirdPartyActionCatalog.decode(Data(json.utf8))
        #expect(catalog.action(for: "a.Good")?.title == "Good")
        #expect(catalog.action(for: "a.Bad") == nil)
    }

    // ===================================
    // LOG IF CONDITIONS
    // ===================================

    @Test func logConditionsCompareText() {
        // Text conditions are exact unless case sensitivity is turned off.
        #expect(LogCondition.isEqual.matches(input: "Hello", comparison: "Hello", caseSensitive: true))
        #expect(!LogCondition.isEqual.matches(input: "Hello", comparison: "hello", caseSensitive: true))
        #expect(LogCondition.isEqual.matches(input: "Hello", comparison: "hello", caseSensitive: false))
        #expect(LogCondition.isNot.matches(input: "Hello", comparison: "hello", caseSensitive: true))
        #expect(!LogCondition.isNot.matches(input: "Hello", comparison: "hello", caseSensitive: false))

        #expect(LogCondition.contains.matches(input: "low battery now", comparison: "battery", caseSensitive: true))
        #expect(!LogCondition.contains.matches(input: "low Battery now", comparison: "battery", caseSensitive: true))
        #expect(LogCondition.contains.matches(input: "low Battery now", comparison: "battery", caseSensitive: false))
        #expect(LogCondition.doesNotContain.matches(input: "all good", comparison: "error", caseSensitive: true))
        #expect(!LogCondition.doesNotContain.matches(input: "an Error", comparison: "error", caseSensitive: false))

        #expect(LogCondition.beginsWith.matches(input: "Error: nope", comparison: "Error", caseSensitive: true))
        #expect(!LogCondition.beginsWith.matches(input: "An Error", comparison: "Error", caseSensitive: true))
        #expect(LogCondition.endsWith.matches(input: "file.json", comparison: ".json", caseSensitive: true))
        #expect(!LogCondition.endsWith.matches(input: "file.json.bak", comparison: ".json", caseSensitive: true))
        #expect(LogCondition.endsWith.matches(input: "FILE.JSON", comparison: ".json", caseSensitive: false))
    }

    @Test func logConditionsHandleEmptyAndMissingValues() {
        // Missing input reads as empty text.
        #expect(LogCondition.doesNotHaveAnyValue.matches(input: nil, comparison: nil, caseSensitive: true))
        #expect(LogCondition.doesNotHaveAnyValue.matches(input: "", comparison: nil, caseSensitive: true))
        #expect(!LogCondition.hasAnyValue.matches(input: nil, comparison: nil, caseSensitive: true))
        #expect(LogCondition.hasAnyValue.matches(input: "0", comparison: nil, caseSensitive: true))
        #expect(LogCondition.isNot.matches(input: nil, comparison: "x", caseSensitive: true))
        #expect(LogCondition.doesNotContain.matches(input: nil, comparison: "x", caseSensitive: true))

        // An empty comparison value behaves like an empty string in code.
        #expect(LogCondition.contains.matches(input: "abc", comparison: "", caseSensitive: true))
        #expect(LogCondition.beginsWith.matches(input: "abc", comparison: nil, caseSensitive: true))
        #expect(LogCondition.endsWith.matches(input: "abc", comparison: "", caseSensitive: true))
        #expect(!LogCondition.doesNotContain.matches(input: "abc", comparison: "", caseSensitive: true))
        #expect(LogCondition.isEqual.matches(input: nil, comparison: "", caseSensitive: true))
    }
}
