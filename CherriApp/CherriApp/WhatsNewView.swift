// ===================================
// What's New Screen
// v0.0.8 BUILD 2027-01-01 00:34
// The release notes screen: the app icon on top, then one section per version, newest first, each line a colored icon tile with a title and a short description (the same tiles as Settings, just bigger), and a small thank-you line at the very end. Pushed from Settings, About, and also shown once as a sheet with a Continue button after an update (see WhatsNewReleases for the data and the rule).
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// WHAT'S NEW VIEW
// ===================================

struct WhatsNewView: View {
    @Environment(\.accent) private var accent
    let releases: [WhatsNewRelease]
    var showsAISetupLink = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                ForEach(Array(releases.enumerated()), id: \.element.id) { index, release in
                    if index > 0 {
                        Divider().padding(.vertical, 24)
                    }
                    section(release)
                }

                // Quiet on purpose: thin and small at the end of the list, in the app's purple so it doesn't read as another description.
                Text("Thank you for using Cherri Shortcuts")
                    .font(.footnote.weight(.light))
                    .foregroundStyle(accent.link)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .navigationTitle("What's New")
        .navigationBarTitleDisplayMode(.inline)
    }

    // ===================================
    // HEADER
    // ===================================

    private var header: some View {
        Image("AboutIcon")
            .resizable()
            .scaledToFit()
            .frame(width: 88, height: 88)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 28)
            .accessibilityHidden(true)
    }

    // ===================================
    // SECTIONS AND ROWS
    // ===================================

    private func section(_ release: WhatsNewRelease) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(release.version)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)

            ForEach(release.items) { item in
                row(item)
            }
        }
    }

    private func row(_ item: WhatsNewItem) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: item.symbol)
                .font(.system(size: 22, weight: item.weight))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(item.color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.detail)
                    .font(.subheadline)
                    .foregroundStyle(Color.helperText)
                    .fixedSize(horizontal: false, vertical: true)
                if item.opensAISetup && showsAISetupLink {
                    NavigationLink("See how to set it up") { AISetupView() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent.link)
                        .padding(.top, 4)
                }
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// ===================================
// WHAT'S NEW SHEET
// ===================================

// The same screen inside its own navigation bar, with a pinned button like the Welcome screen's, for the once-after-an-update presentation.
struct WhatsNewSheet: View {
    let releases: [WhatsNewRelease]
    let onContinue: () -> Void

    @AppStorage(AISetupIntro.seenKey) private var hasSeenAISetup = false

    var body: some View {
        NavigationStack {
            // Without the link when the slideshow is what comes next anyway.
            WhatsNewView(releases: releases, showsAISetupLink: !AISetupIntro.isDue(seen: hasSeenAISetup))
                .safeAreaInset(edge: .bottom) {
                    Button(action: onContinue) {
                        Text("Continue")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .accentButton()
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(.bar)
                }
        }
    }
}
