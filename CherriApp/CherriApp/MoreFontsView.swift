// ===================================
// More Fonts
// v0.0.2 BUILD 2027-01-01 05:28
// Premium fonts for the editor: font files added from Files, and every font on the phone instead of only the ones made for code.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UniformTypeIdentifiers

// ===================================
// MORE FONTS
// ===================================

struct MoreFontsView: View {
    @Binding var fontID: String

    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @State private var entries = FontLibrary.entries
    @State private var showingPremium = false
    @State private var importing = false
    @State private var showingPicker = false
    @State private var problem: String?

    var body: some View {
        List {
            Section {
                ForEach(entries) { entry in
                    Button {
                        unlocked { fontID = entry.id }
                    } label: {
                        HStack {
                            Text(entry.title)
                                .font(.custom(entry.id, size: 17))
                                .foregroundStyle(Color.primary)
                            Spacer()
                            if fontID == entry.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
                .onDelete(perform: delete)

                Button {
                    unlocked { importing = true }
                } label: {
                    premiumLabel("Add Font File", symbol: "plus")
                }
            } header: {
                Text("Your Fonts")
            } footer: {
                Text("Download a TTF or OTF font, save it to Files, and add it here. If it came in a ZIP, tap the ZIP in Files to open it first.")
                    .foregroundStyle(Color.helperText)
            }

            Section {
                Button {
                    unlocked { showingPicker = true }
                } label: {
                    premiumLabel("Choose from All Fonts", symbol: "textformat")
                }
            } footer: {
                Text("Every font on your iPhone, including ones installed by font apps. Most of them aren't made for code, so your columns may not line up.")
                    .foregroundStyle(Color.helperText)
            }
        }
        .navigationTitle("More Fonts")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPremium) {
            PremiumSheet()
        }
        .sheet(isPresented: $showingPicker) {
            FontPicker(
                monospacedOnly: false,
                onPick: { name in
                    fontID = name
                    showingPicker = false
                },
                onCancel: { showingPicker = false }
            )
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.font], allowsMultipleSelection: true) { result in
            guard case .success(let files) = result else { return }
            add(files)
        }
        .alert("Couldn't Add That Font", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func premiumLabel(_ title: String, symbol: String) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            if !isPremium { PremiumBadge() }
        }
    }

    private func unlocked(_ action: () -> Void) {
        if isPremium { action() } else { showingPremium = true }
    }

    private func add(_ files: [URL]) {
        var first: String?
        for file in files {
            do {
                let added = try FontLibrary.add(file)
                first = first ?? added.first?.id
            } catch {
                problem = error.localizedDescription
            }
        }
        entries = FontLibrary.entries
        if let first { fontID = first }
    }

    private func delete(at offsets: IndexSet) {
        for entry in offsets.map({ entries[$0] }) {
            FontLibrary.remove(entry)
        }
        entries = FontLibrary.entries
        // A file can hold more styles than the one that was swiped away.
        if UIFont(name: fontID, size: 12) == nil { fontID = EditorSettings.systemFontID }
    }
}
