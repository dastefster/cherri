// ===================================
// Glyph Previews
// v0.0.3 BUILD 2026-12-01 08:42
// Pictures for the icon picker: the real Shortcuts art where GlyphArt has it, otherwise a hand-picked SF Symbol from this file, otherwise the catalog's own symbol. Anything with none of these stays name-only on purpose (brand marks and glyphs with no honest equivalent).
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// MODEL
// ===================================

enum GlyphPreview: Equatable {
    // Apple's own glyph, by asset name in GlyphArt.xcassets.
    case art(String)
    case symbol(String)
    case emoji(String)
}

// ===================================
// OVERRIDES
// ===================================

// Keyed by the glyph's Cherri name. Checked before the catalog's own symbol, so a bad generated match can be fixed here without touching the generated file. GlyphPreviewTests fails the build if a symbol name here doesn't exist on iOS or a key isn't a real glyph.
enum GlyphPreviews {
    static let overrides: [String: GlyphPreview] = symbols.mapValues { .symbol($0) }
        .merging(emojis.mapValues { .emoji($0) }) { symbol, _ in symbol }

    // ===================================
    // SF SYMBOLS
    // ===================================

    static let symbols: [String: String] = [
        "a11y": "accessibility",
        "airPods": "airpods",
        "appleHealthTrends": "chart.line.uptrend.xyaxis",
        "appleIntelligence": "apple.intelligence",
        "appleMathNotes": "function",
        "appleMeditate": "figure.mind.and.body",
        "appleMindfulness": "brain.head.profile",
        "appleNews": "newspaper.fill",
        "appleTV": "appletv.fill",
        "appleWatchWaves": "applewatch.radiowaves.left.and.right",
        "boxFilled": "shippingbox.fill",
        "boxOutline": "shippingbox",
        "braille": "hand.point.up.braille",
        "calculator": "x.squareroot",
        "carPlay": "car.fill",
        "cartoonHeart": "heart.fill",
        "chemical": "flask.fill",
        "circledQuestionMark": "questionmark.circle.fill",
        "circledRewind": "backward.circle.fill",
        "cloudService": "cloud.fill",
        "database": "cylinder.fill",
        "desktopSpeaker": "hifispeaker.fill",
        "documentOutlineAlt": "doc",
        "doubleQuote": "quote.opening",
        "doubleQuoteOutline": "quote.opening",
        "downloadArrow": "arrow.down.to.line",
        "dramaMask": "theatermasks.fill",
        "earPods": "earpods",
        "facetime": "video.fill",
        "feed": "dot.radiowaves.up.forward",
        "feedRight": "dot.radiowaves.right",
        "fileVault": "lock.rectangle.stack.fill",
        "flower": "camera.macro",
        "groceryStore": "cart.fill",
        "homePod": "homepod.fill",
        "homepod2": "homepod.2.fill",
        "homepodMini": "homepodmini.fill",
        "iPad": "ipad",
        "iPadAlt": "ipad.landscape",
        "iPhone": "iphone",
        "iPhoneApps": "apps.iphone",
        "iPhoneWave": "iphone.radiowaves.left.and.right",
        "iPod": "ipodtouch",
        "keyboardOld": "keyboard",
        "livePhoto": "livephoto",
        "livePlay": "livephoto.play",
        "loadingIndicatorAlt": "progress.indicator",
        "macProGen1": "macpro.gen1",
        "macProGen2": "macpro.gen2",
        "macProGen3": "macpro.gen3",
        "mathOperators": "plus.forwardslash.minus",
        "medicineBottle": "pills.fill",
        "movieCamera": "movieclapper.fill",
        "networkConnected": "network",
        "networkStorage": "externaldrive.connected.to.line.below.fill",
        "nightShift": "sunset.fill",
        "oneProngPuzzlePiece": "puzzlepiece.extension.fill",
        "personSpeech": "person.wave.2.fill",
        "personSprinting": "figure.run",
        "pointsCurvedSPath": "point.topleft.down.to.point.bottomright.curvepath.fill",
        "ram": "memorychip.fill",
        "rectangleSplitThreeOutline": "rectangle.split.3x1",
        "sashBook": "book.fill",
        "sendMessage": "paperplane.fill",
        "sendMessageOutline": "paperplane",
        "shazam": "shazam.logo.fill",
        "siri": "siri",
        "sloMo": "slowmo",
        "sparklingBell": "bell.badge.fill",
        "suitcases": "suitcase.fill",
        "timerSquare": "timer.square",
        "trueTone": "circle.lefthalf.filled",
        "twelveSquares": "square.grid.3x3.fill",
        "twoxTwoRectanglesOutline": "rectangle.grid.2x2",
        "unlockButton": "lock.open.fill",
        "uploadArrow": "arrow.up.to.line",
        "vaccinationCard": "syringe.fill",
        "videoIcon": "video.fill",
        "watch": "applewatch",
    ]

    // ===================================
    // EMOJI
    // ===================================

    // Emoji previews were tried and dropped: they're in color and the real Shortcuts glyphs are flat white, so the grid looked mismatched. Kept as an empty hook so the lookup below stays one code path.
    static let emojis: [String: String] = [:]
}

// ===================================
// LOOKUP
// ===================================

extension ShortcutGlyph {
    // The real Shortcuts art first, then a hand-picked override, then the catalog's own symbol, then nothing (the glyph shows by name only).
    var preview: GlyphPreview? {
        if GlyphArt.has(number) { return .art(GlyphArt.assetName(for: number)) }
        if let override = GlyphPreviews.overrides[name] { return override }
        if let symbol { return .symbol(symbol) }
        return nil
    }
}

// ===================================
// PREVIEW VIEW
// ===================================

// Draws a glyph's preview at the given point size. Falls back to the same dashed square the picker has always used.
struct GlyphPreviewImage: View {
    let glyph: ShortcutGlyph?
    var size: CGFloat

    var body: some View {
        switch glyph?.preview {
        case .art(let asset):
            // The art is a white template image with some padding in its cell, so it's drawn a little larger than a symbol of the same point size.
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size * 1.5, height: size * 1.5)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size, weight: .semibold))
        case .emoji(let character):
            Text(character)
                .font(.system(size: size))
        case nil:
            Image(systemName: "app.dashed")
                .font(.system(size: size, weight: .semibold))
        }
    }
}
