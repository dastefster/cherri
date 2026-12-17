// ===================================
// Feedback Menu
// v0.0.3 BUILD 2026-12-17 10:48
// The screen behind Settings → Send Feedback: one row that opens the report sheet (ReportSheet) and one for email, each with a colored icon tile like the rest of Settings.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// FEEDBACK VIEW
// ===================================

struct FeedbackView: View {
    @Environment(\.openURL) private var openURL
    @State private var showingReport = false

    var body: some View {
        List {
            Section {
                // Buttons rather than Links, so the title keeps the normal text color instead of turning link blue.
                Button { showingReport = true } label: {
                    SettingsLabel(title: "Report an Issue", symbol: "flag.fill", color: .green)
                }
                Button(action: { openURL(Feedback.mailURL) }) {
                    SettingsLabel(title: "Email", symbol: "envelope.fill", color: .blue)
                }
            } footer: {
                Text("A report shows you exactly what would be sent before you send it. Email opens a new message in Mail.")
                    .foregroundStyle(Color.helperText)
            }
        }
        .foregroundStyle(.primary)
        .navigationTitle("Send Feedback")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingReport) {
            ReportSheet(context: ReportContext())
        }
    }
}
