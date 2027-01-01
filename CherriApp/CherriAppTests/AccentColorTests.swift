// ===================================
// Accent Color Tests
// v0.0.3 BUILD 2027-01-01 05:47
// Checks that buttons and links stay readable in every ready-made color and across thousands of custom ones, in light and dark, and that the hex box and the recent colors treat one color as one color however it's typed.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Testing
import UIKit
@testable import CherriApp

@MainActor
struct AccentColorTests {
    // ===================================
    // CONTRAST
    // ===================================

    // The pages and cards a link can sit on.
    private static let lightPages: [UInt32] = [0xFFFFFF, 0xF2F2F7]
    private static let darkPages: [UInt32] = [0x000000, 0x1C1C1E, 0x2C2C2E]

    // What's wrong with a color, or nil. 4.5 is the usual minimum for text, and 3 is what Apple's own white on blue buttons are held to.
    private static func problem(_ choice: AccentChoice) -> String? {
        let label: UInt32 = choice.blackLabel ? 0x000000 : 0xFFFFFF

        for page in lightPages where AccentContrast.ratio(choice.text.light, page) < 4.5 { return "link is faint on \(HexCode.text(page))" }
        for page in darkPages where AccentContrast.ratio(choice.text.dark, page) < 4.5 { return "link is faint on \(HexCode.text(page))" }
        for button in [choice.button.light, choice.button.dark] where AccentContrast.ratio(label, button) < 3 { return "label is faint on \(HexCode.text(button))" }
        if AccentContrast.ratio(choice.button.light, 0xFFFFFF) < 1.3 { return "button vanishes in light mode" }
        if AccentContrast.ratio(choice.button.dark, 0x1C1C1E) < 1.5 { return "button vanishes in dark mode" }
        return nil
    }

    @Test func readyMadeColorsAreReadable() {
        for choice in AccentChoice.all {
            #expect(Self.problem(choice) == nil, "\(choice.title): \(Self.problem(choice) ?? "")")
        }
    }

    @Test func anyCustomColorIsReadable() {
        var tried = 0
        var failures: [String] = []
        let steps: [UInt32] = stride(from: 0, through: 255, by: 15).map { UInt32($0) }

        for red in steps {
            for green in steps {
                for blue in steps {
                    let hex = red << 16 | green << 8 | blue
                    tried += 1
                    if let problem = Self.problem(.custom(hex)) { failures.append("\(HexCode.text(hex)): \(problem)") }
                }
            }
        }

        #expect(failures.isEmpty, "\(failures.count) of \(tried): \(failures.prefix(10))")
        #expect(tried > 5000)
    }

    // A color that already works is left exactly as it was picked.
    @Test func colorsAreOnlyChangedWhenTheyHaveToBe() {
        let blue = AccentChoice.custom(0x0A84FF)
        #expect(blue.button.light == 0x0A84FF && blue.button.dark == 0x0A84FF)
        #expect(AccentChoice.custom(0x8E3B8F).text.light == 0x8E3B8F)
        #expect(AccentChoice.custom(0xFFE600).blackLabel)
        #expect(AccentChoice.custom(0xFFE600).text.light != 0xFFE600)
    }

    @Test func withoutPremiumItsAlwaysPurple() {
        for id in AccentChoice.all.map(\.id) + [AccentChoice.customID, "gone"] {
            #expect(AccentSettings.choice(id: id, custom: 0xFF0000, premium: false) == .standard)
        }
        #expect(AccentSettings.choice(id: "gone", custom: 0, premium: true) == .standard)
    }

    // ===================================
    // PICTURES
    // ===================================

    // Left half one color, right half another, with see-through corners left empty when asked.
    private static func picture(_ left: UInt32, _ right: UInt32, width: Int = 40, height: Int = 20, clear: Bool = false) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor(hex: left).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
            guard !clear else { return }
            UIColor(hex: right).setFill()
            context.fill(CGRect(x: width / 2, y: 0, width: width / 2, height: height))
        }
    }

    @Test func picturesGiveBackTheirExactColors() throws {
        let maroon: UInt32 = 0x711F25
        let image = try #require(Self.picture(maroon, 0x00C2A8).pngData().flatMap { PickableImage(data: $0) })
        #expect(image.width == 40 && image.height == 20)
        #expect(image.color(x: 0, y: 0) == maroon)
        #expect(image.color(x: 19, y: 19) == maroon)
        #expect(image.color(x: 20, y: 0) == 0x00C2A8)
        #expect(image.color(x: 39, y: 19) == 0x00C2A8)
        #expect(image.color(x: 40, y: 0) == nil && image.color(x: -1, y: 0) == nil && image.color(x: 0, y: 20) == nil)

        // See-through is white.
        let logo = try #require(Self.picture(maroon, 0, clear: true).pngData().flatMap { PickableImage(data: $0) })
        #expect(logo.color(x: 5, y: 5) == maroon)
        #expect(logo.color(x: 30, y: 5) == 0xFFFFFF)

        #expect(PickableImage(data: Data("not a picture".utf8)) == nil)
    }

    // A photo taken sideways is stored sideways, and a big one is brought down in size.
    @Test func picturesComeInTheRightWayUp() throws {
        let sideways = UIImage(cgImage: try #require(Self.picture(0xFF0000, 0x0000FF, width: 400, height: 200).cgImage), scale: 1, orientation: .right)
        let image = try #require(sideways.jpegData(compressionQuality: 1).flatMap { PickableImage(data: $0) })
        #expect(image.width == 200 && image.height == 400)
        let (top, bottom) = (try #require(image.color(x: 100, y: 20)), try #require(image.color(x: 100, y: 380)))
        #expect(top >> 16 > 0xF0 && top & 0xFF < 0x10, "\(HexCode.text(top))")
        #expect(bottom & 0xFF > 0xF0 && bottom >> 16 < 0x10, "\(HexCode.text(bottom))")

        let large = try #require(Self.picture(0x711F25, 0xFFFFFF, width: 6000, height: 3000).pngData().flatMap { PickableImage(data: $0) })
        #expect(large.width == 2048 && large.height == 1024)
        #expect(large.color(x: 500, y: 500) == 0x711F25)
    }

    @Test func theMagnifierStaysOnScreen() {
        let space = CGSize(width: 390, height: 600)
        for point in [CGPoint(x: 0, y: 0), CGPoint(x: 390, y: 600), CGPoint(x: 195, y: 90), CGPoint(x: 195, y: 300), CGPoint(x: 5, y: 599)] {
            let center = ImageColorView.loupeCenter(for: point, in: space)
            #expect(center.x >= 63 && center.x <= 327 && center.y >= 63 && center.y <= 537, "\(point) puts it at \(center)")
            // Never on top of the spot itself.
            #expect(abs(center.y - point.y) > 70)
        }
        #expect(ImageColorView.pixel(at: -20, of: 100, count: 10) == 0)
        #expect(ImageColorView.pixel(at: 55, of: 100, count: 10) == 5)
        #expect(ImageColorView.pixel(at: 400, of: 100, count: 10) == 9)
    }

    // ===================================
    // HEX CODES
    // ===================================

    @Test func hexCodesAreReadHoweverTheyreWritten() {
        for typed in ["ff5733", "#FF5733", "#ff5733", " #Ff5733; ", "0xFF5733", "color: #ff5733;", "#FF5733FF"] {
            #expect(HexCode.value(of: HexCode.characters(in: typed)) == 0xFF5733, "\(typed)")
        }
        for typed in ["", "#", "12345", "GG8800", "#GG8800", "hello"] {
            #expect(HexCode.value(of: HexCode.characters(in: typed)) == nil, "\(typed)")
        }
        #expect(HexCode.hasBadLetter("GG8800"))
        #expect(!HexCode.hasBadLetter("FF8800"))
    }

    @Test func gingerellaHasHerOwnColor() {
        #expect(AccentChoice.custom(HexCode.value(of: HexCode.characters(in: "#ce834b")) ?? 0).title == "Gingerella Orange")
        #expect(AccentChoice.custom(0xCE834C).title == "Custom")
    }

    @Test func recentColorsKeepTheLastTwentyOnce() {
        var saved = ""
        for typed in ["#ff5733", "3A86FF", "FF5733"] {
            saved = RecentHexCodes.adding(HexCode.value(of: HexCode.characters(in: typed)) ?? 0, to: saved)
        }
        #expect(RecentHexCodes.list(from: saved) == [0xFF5733, 0x3A86FF])

        for number in 1...30 { saved = RecentHexCodes.adding(UInt32(number), to: saved) }
        #expect(RecentHexCodes.list(from: saved) == (11...30).reversed().map { UInt32($0) })
        #expect(RecentHexCodes.list(from: RecentHexCodes.removing(20, from: saved)).count == 19)
    }
}
