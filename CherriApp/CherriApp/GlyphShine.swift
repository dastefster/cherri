// ===================================
// Glyph Shine
// v0.0.3 BUILD 2026-12-03 05:35
// The shiny icon tile for the glyph picker: a dark glass tile lit by a lamp that wanders across the sheet, with columns that drift up and down in opposite directions. One shared clock drives every tile so the motion keeps going while you scroll.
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
        // The motion is slow, and dozens of tiles redraw on every tick.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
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

    private let radius: CGFloat = 12
    private let gridSpacing: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(space))
            let column = Int((frame.minX / (frame.width + gridSpacing)).rounded())
            // With Reduce Motion on, every tile gets the same still glow and nothing moves. Not reading the clock also means these tiles never redraw on a tick.
            let light = reduceMotion
                ? 0.3
                : Self.light(at: CGPoint(x: frame.midX, y: frame.midY), lamp: Self.wander(lamp, travel: travel, time: clock.time))

            tile(light: light)
                .offset(y: reduceMotion ? 0 : Self.drift(column: column, time: clock.time))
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
