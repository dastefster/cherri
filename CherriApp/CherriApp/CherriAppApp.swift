
// ===================================
// Cherri App Entry Point
// v0.0.6 BUILD 2027-01-01 03:49
// Launches the main screen and starts the Premium store so purchases and refunds are picked up from the first frame.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

@main
struct CherriAppApp: App {
    @StateObject private var premium = PremiumStore.shared

    init() {
        FontLibrary.registerAll()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(premium)
                .accentRoot()
                .task {
                    premium.start()
                    DiagnosticLog.logLaunch()
                    ReportUploader.shared.start()
                }
        }
    }
}
