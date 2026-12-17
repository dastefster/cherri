// ===================================
// Brand
// v0.0.1 BUILD 2026-12-17@09:19
// The Cherri cherry red, with the same light and dark pair as the website.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import AppKit


// ===================================
// COLORS
// ===================================

extension Color {
    // #C43226 on light backgrounds. On dark ones it switches to the brighter #F96E65, so it stays readable instead of sinking into black.
    static let cherry = Color(nsColor: NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor(srgbRed: 0xF9 / 255, green: 0x6E / 255, blue: 0x65 / 255, alpha: 1)
        }
        return NSColor(srgbRed: 0xC4 / 255, green: 0x32 / 255, blue: 0x26 / 255, alpha: 1)
    })
}
