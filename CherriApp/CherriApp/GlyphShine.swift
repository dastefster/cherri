// ===================================
// Glyph Shine
// v0.0.1 BUILD 2026-12-03 05:20
// The shiny icon tile for the glyph picker: a dark glass tile whose edge catches a lamp fixed to the screen, so tiles light up as they scroll past it.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// SHINY GLYPH TILE
// ===================================

// Always dark, even in light mode: the glyph art is white, and the shine only reads against a dark face.
struct ShinyGlyphTile: View {
    let glyph: ShortcutGlyph
    let selected: Bool
    // Where the lamp sits, in the scroll view's own coordinate space (so it stays put on screen while tiles move through it).
    let lamp: CGPoint
    // Name of the coordinate space on the ScrollView.
    let space: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let radius: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(space))
            // With Reduce Motion on, every tile gets the same still glow instead of reacting to scrolling.
            let light = reduceMotion ? 0.3 : Self.light(at: CGPoint(x: frame.midX, y: frame.midY), lamp: lamp)

            tile(light: light)
        }
        .frame(height: 54)
    }

    // ===================================
    // LIGHT
    // ===================================

    // A diagonal band, not a spot, so it reads as a beam sweeping across the grid. Returns 0...1.
    private static func light(at point: CGPoint, lamp: CGPoint) -> Double {
        let distance = (point.y - lamp.y) + (point.x - lamp.x) * 0.35
        let width = 70.0
        return exp(-(distance * distance) / (2 * width * width))
    }

    // ===================================
    // TILE
    // ===================================

    private func tile(light: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return shape
            .fill(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.05)], startPoint: .top, endPoint: .bottom))
            .overlay {
                // Soft wash on the face where the beam crosses.
                shape.fill(RadialGradient(colors: [.white.opacity(0.18 * light), .clear], center: .top, startRadius: 0, endRadius: 42))
            }
            .overlay {
                GlyphPreviewImage(glyph: glyph, size: 20)
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.55 * light), radius: 6)
            }
            .overlay {
                // The rim: a hairline that brightens with the beam, strongest on the corner facing it.
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.10 + 0.75 * light), .white.opacity(0.05 + 0.15 * light)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .overlay {
                shape.strokeBorder(Color.accentColor, lineWidth: selected ? 2 : 0)
            }
            .shadow(color: selected ? Color.accentColor.opacity(0.5) : .clear, radius: 8)
    }
}
