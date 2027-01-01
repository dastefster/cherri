// ===================================
// Glyph Shine
// v0.0.6 BUILD 2027-01-01 00:34
// The shiny icon tile for the glyph picker: a dark glass tile lit by a lamp that wanders across the sheet, with columns that drift up and down in opposite directions. One shared clock drives every tile so the motion keeps going while you scroll; each tile's face is drawn once and only moved, not repainted, on most ticks.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import QuartzCore

// ===================================
// SHARED CLOCK
// ===================================

// A display link that is added to the run loop's common modes. A plain TimelineView (or Timer) is paused while a scroll gesture is being tracked, which froze the drift and the beam under your finger; this keeps ticking.
@MainActor
@Observable
final class GlyphClock {
    private(set) var time = Date.timeIntervalSinceReferenceDate

    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var target: GlyphClockTarget?

    func start() {
        guard link == nil else { return }

        let target = GlyphClockTarget { [weak self] in
            MainActor.assumeIsolated { self?.time = Date.timeIntervalSinceReferenceDate }
        }
        let link = CADisplayLink(target: target, selector: #selector(GlyphClockTarget.tick))
        // 60, not 30: a 30 fps clock reached the screen as uneven 17 ms / 50 ms gaps, which showed as judder in the slow part of the bob. Each tick is cheap now that tile faces are cached.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)

        self.target = target
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        target = nil
    }
}

// CADisplayLink needs an Objective-C target; this is the smallest one that forwards to a closure.
final class GlyphClockTarget: NSObject {
    private let handler: () -> Void

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    @objc func tick() {
        handler()
    }
}

// ===================================
// SHINY GLYPH TILE
// ===================================

// Always dark, even in light mode: the glyph art is white, and the shine only reads against a dark face.
struct ShinyGlyphTile: View {
    @Environment(\.accent) private var accent
    let glyph: ShortcutGlyph
    let selected: Bool
    let clock: GlyphClock
    // Where the lamp rests, in the scroll view's own coordinate space (so it stays put on screen while tiles move through it).
    let lamp: CGPoint
    // How far the lamp wanders from its resting place, so no part of the grid stays dark.
    let travel: CGSize
    // Name of the coordinate space on the ScrollView.
    let space: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let gridSpacing: CGFloat = 10
    // The light is rounded to this many steps. Most ticks then leave a tile's face exactly as it was, so it isn't repainted; only the drift moves it.
    private static let lightSteps = 16.0

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(space))
            let column = Int((frame.minX / (frame.width + gridSpacing)).rounded())
            // With Reduce Motion on, every tile gets the same still glow and nothing moves. Not reading the clock also means these tiles never update on a tick.
            let raw = reduceMotion
                ? 0.3
                : Self.light(at: CGPoint(x: frame.midX, y: frame.midY), lamp: Self.wander(lamp, travel: travel, time: clock.time))
            let light = (raw * Self.lightSteps).rounded() / Self.lightSteps

            ShinyTileFace(glyph: glyph, selected: selected, light: light, ring: accent.fill)
                .equatable()
                // Painted once into a texture; the drift below just slides that texture.
                .drawingGroup()
                .shadow(color: selected ? accent.fill.opacity(0.5) : .clear, radius: selected ? 8 : 0)
                // A transform, not .offset: layout offsets are rounded to whole device pixels, so the slow ends of the bob sat still and then jumped a pixel. A transform can land between pixels.
                .transformEffect(CGAffineTransform(translationX: 0, y: reduceMotion ? 0 : Self.drift(column: column, time: clock.time)))
        }
        .frame(height: 54)
    }

    // ===================================
    // MOTION
    // ===================================

    // Neighboring columns move in opposite directions: one rises while the next sinks.
    private static func drift(column: Int, time: Double) -> CGFloat {
        let period = 5.0
        return CGFloat(sin(time * 2 * .pi / period + Double(column) * .pi) * 5)
    }

    // Two slow, unrelated sweeps so the lamp never retraces the same path.
    private static func wander(_ lamp: CGPoint, travel: CGSize, time: Double) -> CGPoint {
        CGPoint(
            x: lamp.x + CGFloat(sin(time * 0.30)) * travel.width,
            y: lamp.y + CGFloat(sin(time * 0.21 + 1.3)) * travel.height
        )
    }

    // ===================================
    // LIGHT
    // ===================================

    // A diagonal band, not a spot, so it reads as a beam sweeping across the grid. Returns 0.12...1, never fully dark.
    private static func light(at point: CGPoint, lamp: CGPoint) -> Double {
        let distance = (point.y - lamp.y) + (point.x - lamp.x) * 0.35
        let width = 110.0
        let beam = exp(-(distance * distance) / (2 * width * width))
        return 0.12 + 0.88 * beam
    }
}

// ===================================
// TILE FACE
// ===================================

// Everything that depends on the light. Equatable, so SwiftUI skips it when the (rounded) light hasn't changed.
private struct ShinyTileFace: View, Equatable {
    let glyph: ShortcutGlyph
    let selected: Bool
    let light: Double
    let ring: Color

    private let radius: CGFloat = 12

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        shape
            .fill(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.05)], startPoint: .top, endPoint: .bottom))
            .overlay {
                // Soft wash on the face where the beam crosses.
                shape.fill(RadialGradient(colors: [.white.opacity(0.18 * light), .clear], center: .top, startRadius: 0, endRadius: 42))
            }
            .overlay {
                // A halo behind the glyph. A gradient is much cheaper to repaint than the blurred shadow this replaced.
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.30 * light), .clear], center: .center, startRadius: 0, endRadius: 24))
                    .frame(width: 48, height: 48)
            }
            .overlay {
                GlyphPreviewImage(glyph: glyph, size: 20)
                    .foregroundStyle(.white)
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
                shape.strokeBorder(ring, lineWidth: selected ? 2 : 0)
            }
    }
}
