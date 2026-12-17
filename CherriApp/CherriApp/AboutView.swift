// ===================================
// About
// v0.0.2 BUILD 2026-12-17 04:44
// The About screen behind Settings: the app name and version over the Shortcuts-themed app icon, with the build, the compiler version and the developer's name at the bottom. Kept deliberately plain.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import Cherri

// ===================================
// ABOUT VIEW
// ===================================

struct AboutView: View {
    private var info: [String: Any]? { Bundle.main.infoDictionary }
    private var version: String { info?["CFBundleShortVersionString"] as? String ?? "?" }
    private var build: String { info?["CFBundleVersion"] as? String ?? "?" }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 28) {
                Text("Cherri Shortcuts \(version)")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                // The Shortcuts-themed icon at full 1024 size (AboutIcon is a copy of that icon set's art), so it stays sharp at this size. The corner radius is the usual iOS icon proportion.
                Image("AboutIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200, height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 45, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                    .accessibilityHidden(true)
            }

            Spacer()

            VStack(spacing: 4) {
                Text("Cherri Shortcuts \(version) (\(build))")
                Text("Cherri Compiler \(CherriCompilerVersion())")
                Text("Developed by Stefan Hottel 🍒🔨")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// ===================================
// PREVIEW
// ===================================

#Preview {
    NavigationStack { AboutView() }
}
