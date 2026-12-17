// ===================================
// Feedback
// v0.0.3 BUILD 2026-12-17 10:48
// The email link behind Send Feedback and "Email instead". Reports from the app go through the report sheet (ReportSheet); the Google Form that used to sit here is gone.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// FEEDBACK EMAIL
// ===================================

enum Feedback {
    static let mailURL = URL(string: "mailto:dastefster@gmail.com?subject=Cherri%20Shortcuts%20feedback")!
}
