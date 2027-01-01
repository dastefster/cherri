// ===================================
// App Icon Picker
// v0.0.15 BUILD 2027-01-01 03:26
// Grid of the available app icons with a preview of each; tapping one switches the Home Screen icon.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// ICON OPTIONS
// ===================================

// One selectable icon. To add an icon: add its appiconset and a small preview imageset, list the set name in
// ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES, then add a row to `all`.
struct AppIconOption: Identifiable {
    let id: String       // asset catalog set name; "AppIcon" is the primary set
    let title: String
    let preview: String  // name of the small preview image set shown in the grid

    // iOS wants nil to go back to the primary icon.
    var alternateName: String? { id == "AppIcon" ? nil : id }

    static let all: [AppIconOption] = [
        // The primary icon is the official Cherri cherries (matches the macOS app). The preview set keeps its old "Default" name.
        AppIconOption(id: "AppIcon", title: "Classic", preview: "IconPreviewDefault"),
        AppIconOption(id: "AppIcon-Purple", title: "Purple", preview: "IconPreviewPurple"),
        AppIconOption(id: "AppIcon-Glass", title: "Glass", preview: "IconPreviewGlass"),
        AppIconOption(id: "AppIcon-Original", title: "Original", preview: "IconPreviewOriginal"),
        AppIconOption(id: "AppIcon-Minimal", title: "Minimal", preview: "IconPreviewMinimal"),
        AppIconOption(id: "AppIcon-Shortcuts", title: "Shortcuts", preview: "IconPreviewShortcuts"),
        AppIconOption(id: "AppIcon-CherryOnTop", title: "Cherry on Top", preview: "IconPreviewCherryOnTop"),
        // A thank-you to the friend who shares the Auto Message shortcut with Stefan; free so a tester without Premium can still pick it.
        AppIconOption(id: "AppIcon-AutoMessage", title: "AutoMessage", preview: "IconPreviewAutoMessage"),
    ]

    static func title(for iconID: String) -> String {
        all.first { $0.id == iconID }?.title ?? "Classic"
    }
}

// ===================================
// APP ICON VIEW
// ===================================

struct AppIconView: View {
    @Environment(\.accent) private var accent
    @State private var activeIcon: String = UIApplication.shared.alternateIconName ?? "AppIcon"
    // Blocks stacked requests: a second call while iOS is still showing its change alert can fail.
    @State private var changing = false
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @State private var showingPremium = false

    private let columns = [GridItem(.adaptive(minimum: 100, maximum: 130), spacing: 20)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(AppIconOption.all) { option in
                    iconCell(option)
                }
            }
            .padding()

            Text("Classic, Glass, Original, Minimal, Shortcuts and Cherry on Top can follow your iPhone's light and dark appearance. Touch and hold the Home Screen until the apps wiggle, tap **Edit** or the **paintbrush** in the top-left corner, then go to **Customize → Dark → Auto**. Purple and AutoMessage stay as chosen.")
                .font(.footnote)
                .foregroundStyle(Color.helperText)
                .padding(.horizontal)
                .padding(.bottom)
        }
        .navigationTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPremium) {
            PremiumSheet()
        }
        .onAppear { activeIcon = UIApplication.shared.alternateIconName ?? "AppIcon" }
    }

    // ===================================
    // ICON CELL
    // ===================================

    private func iconCell(_ option: AppIconOption) -> some View {
        let selected = activeIcon == option.id
        let locked = !isPremium && !PremiumFeatures.iconIsFree(option.id)
        return Button {
            select(option)
        } label: {
            VStack(spacing: 8) {
                Image(option.preview)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 100, height: 100)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(selected ? accent.link : Color.secondary.opacity(0.3), lineWidth: selected ? 3 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if locked {
                            PremiumBadge()
                                .padding(6)
                                .background(.ultraThinMaterial, in: Circle())
                                .padding(4)
                        }
                    }
                Text(option.title)
                    .font(.footnote)
                    .foregroundStyle(selected ? Color.primary : Color.helperText)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // ===================================
    // APP ICON SWITCH
    // ===================================

    @MainActor
    private func select(_ option: AppIconOption) {
        if !isPremium && !PremiumFeatures.iconIsFree(option.id) {
            showingPremium = true
            return
        }

        let app = UIApplication.shared
        let nameToSet = option.alternateName

        guard !changing, app.alternateIconName != nameToSet else {
            activeIcon = app.alternateIconName ?? "AppIcon"
            return
        }

        changing = true
        activeIcon = option.id
        app.setAlternateIconName(nameToSet) { error in
            DispatchQueue.main.async {
                // iOS sometimes reports a bogus invalidation error (POSIX 54) even though the swap worked, so the icon name iOS actually holds decides the result.
                let current = app.alternateIconName
                if let error = error, current != nameToSet {
                    print("[AppIcon] Switch to \(nameToSet ?? "primary") failed: \(error as NSError)")
                }
                activeIcon = current ?? "AppIcon"
                changing = false
            }
        }
    }
}
