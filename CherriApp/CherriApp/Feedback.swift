// ===================================
// Feedback
// v0.0.4 BUILD 2026-12-19 08:55
// The email link behind the Contact row in Settings and "Send by email instead". Reports from the app go through the report sheet (ReportSheet); the Google Form that used to sit here is gone.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// FEEDBACK EMAIL
// ===================================

enum Feedback {
    static let mailURL = URL(string: "mailto:dastefster@gmail.com?subject=Cherri%20Shortcuts%20feedback")!
}
