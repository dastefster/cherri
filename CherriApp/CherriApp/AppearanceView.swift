// ===================================
// Appearance Settings
// v0.0.17 BUILD 2027-01-01 05:51
// Live code preview, light and dark theme pickers (they follow the system appearance), font picker, font size stepper, and the button and link color.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UniformTypeIdentifiers
import UIKit

// ===================================
// APPEARANCE VIEW
// ===================================

struct AppearanceView: View {
    @AppStorage(EditorSettings.fontKey) private var fontID = EditorSettings.systemFontID
    @AppStorage(EditorSettings.sizeKey) private var fontSize = EditorSettings.defaultSize
    @AppStorage(EditorSettings.lightKey) private var lightID = EditorSettings.defaultLightThemeID
    @AppStorage(EditorSettings.darkKey) private var darkID = EditorSettings.defaultDarkThemeID
    @AppStorage(AccentSettings.key) private var accentID = AccentChoice.standard.id
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingFontPicker = false
    @State private var showingPremium = false
    @State private var imageSource: ImageColorSource?
    @State private var showingGingerella = false
    @State private var imageColor: UInt32?

    private var style: EditorStyle {
        EditorSettings.style(fontID: fontID, size: fontSize, lightID: lightID, darkID: darkID, dark: colorScheme == .dark, premium: isPremium)
    }

    // Goes by what the editor will really show, so a custom theme that was deleted reads as Default.
    private func themeName(_ id: String) -> String { EditorTheme.theme(id: id).name }

    var body: some View {
        List {
            Section {
                CodePreview(style: style)
                    .listRowInsets(EdgeInsets())
            }

            // Light and dark each get their own theme because the editor follows the phone's appearance. Any theme can go in either slot (Dracula is a dark theme that ships as the light-mode default).
            Section {
                NavigationLink {
                    ThemeListView(title: "Light Mode Theme", selection: $lightID, fontID: fontID, fontSize: fontSize)
                } label: {
                    LabeledContent("Light Mode", value: themeName(lightID))
                }

                NavigationLink {
                    ThemeListView(title: "Dark Mode Theme", selection: $darkID, fontID: fontID, fontSize: fontSize)
                } label: {
                    LabeledContent("Dark Mode", value: themeName(darkID))
                }
            } header: {
                Text("Editor Theme")
            } footer: {
                Text("Your iPhone's light or dark appearance decides which theme the editor uses.")
                    .foregroundStyle(Color.helperText)
            }

            Section {
                Button {
                    showingFontPicker = true
                } label: {
                    HStack {
                        Text("Font")
                            .foregroundStyle(Color.primary)
                        Spacer()
                        Text(EditorSettings.fontDisplayName(id: fontID))
                            .foregroundStyle(Color.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(uiColor: .tertiaryLabel))
                    }
                }

                NavigationLink {
                    MoreFontsView(fontID: $fontID)
                } label: {
                    HStack {
                        Text("More Fonts")
                        Spacer()
                        if !isPremium { PremiumBadge() }
                    }
                }

                if fontID != EditorSettings.systemFontID {
                    Button("Use Default Font (SF Mono)") {
                        fontID = EditorSettings.systemFontID
                    }
                }

                HStack {
                    Text("Font Size")
                    Spacer()
                    Text("\(Int(fontSize))")
                        .foregroundStyle(.secondary)
                    Stepper("", value: $fontSize, in: EditorSettings.sizeRange, step: 1)
                        .labelsHidden()
                }
            }

            AccentSection(selection: $accentID, onUnlock: { showingPremium = true }, imageSource: $imageSource, imageColor: $imageColor, onGingerella: { showingGingerella = true })

            Section {
                Button("Reset to Defaults", role: .destructive) {
                    fontID = EditorSettings.systemFontID
                    fontSize = EditorSettings.defaultSize
                    lightID = EditorSettings.defaultLightThemeID
                    darkID = EditorSettings.defaultDarkThemeID
                    accentID = AccentChoice.standard.id
                }
            }
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .picksImageColor(from: $imageSource) { imageColor = $0 }
        .gingerella(isShowing: $showingGingerella)
        .sheet(isPresented: $showingPremium) {
            PremiumSheet()
        }
        .sheet(isPresented: $showingFontPicker) {
            FontPicker(
                onPick: { name in
                    fontID = name
                    showingFontPicker = false
                },
                onCancel: { showingFontPicker = false }
            )
            .ignoresSafeArea()
        }
    }
}

// ===================================
// CODE PREVIEW
// ===================================

// A read-only copy of the editor that shows a sample script in the chosen theme and font.
struct CodePreview: UIViewRepresentable {
    let style: EditorStyle

    private static let minimumHeight: CGFloat = 210

    private static let sample = """
    // Greet the user
    @name = "Stefan"
    const total = add(2, 3)

    if @name == "Stefan" {
        alert("Hello {@name}", "Total: {total}")
    }

    repeat i for 3 {
        show("Number {i}")
    }
    """

    func makeUIView(context: Context) -> UITextView {
        let textView = FramedTextView()
        textView.isEditable = false
        textView.isSelectable = false
        textView.isScrollEnabled = false
        // The list row clips its contents to the system's rounded card shape (about 26pt, continuous). Matching it here lets a theme's border follow the same curve instead of being cut off at the corners.
        textView.layer.cornerRadius = 26
        textView.layer.cornerCurve = .continuous
        textView.baseInset = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        textView.text = Self.sample
        textView.hidesFrame = style.theme.id == EditorSettings.defaultThemeID

        CherriHighlighter.style(textView, with: style)
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        (uiView as? FramedTextView)?.hidesFrame = style.theme.id == EditorSettings.defaultThemeID
        CherriHighlighter.style(uiView, with: style)
    }

    // A text view with scrolling off reports the width of its longest line as its natural width, which made the row wider than the screen and clipped both edges at larger font sizes. Take the row's real width instead so long lines wrap, and grow the height to fit them.
    // This only measures. It must never restyle the view: SwiftUI can measure with an older copy of this struct (iOS flips light and dark to take app-switcher snapshots), and restyling there paints stale theme colors over the current ones.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 360
        let inset = uiView.textContainerInset
        let padding = uiView.textContainer.lineFragmentPadding * 2
        let available = max(1, width - inset.left - inset.right - padding)
        let measured = (Self.sample as NSString).boundingRect(
            with: CGSize(width: available, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: style.font],
            context: nil
        )
        let height = ceil(measured.height) + inset.top + inset.bottom
        return CGSize(width: width, height: max(Self.minimumHeight, height))
    }
}

// ===================================
// THEME PICKER
// ===================================

private struct SharedThemeFile: Identifiable {
    let url: URL
    var id: URL { url }
}

struct ThemeListView: View {
    let title: String
    @Binding var selection: String
    let fontID: String
    let fontSize: Double

    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @State private var showingPremium = false
    // A locked theme can be previewed without being selected, so the paywall isn't the first look at it.
    @State private var previewID: String?
    @AppStorage(CustomThemes.key) private var savedThemes = ""
    @State private var editing: CustomTheme?
    @State private var importing = false
    @State private var importFailed = false
    @State private var sharing: SharedThemeFile?

    private var customThemes: [CustomTheme] { CustomThemes.decode(savedThemes) }

    private func isLocked(_ id: String) -> Bool {
        !isPremium && !PremiumFeatures.themeIsFree(id)
    }

    // Shows the highlighted theme whatever appearance the phone is in, so the other mode's theme can be judged without flipping the system setting.
    private var previewStyle: EditorStyle {
        EditorStyle(
            font: EditorSettings.uiFont(id: fontID, size: CGFloat(fontSize)),
            theme: EditorTheme.theme(id: previewID ?? selection)
        )
    }

    var body: some View {
        List {
            Section {
                CodePreview(style: previewStyle)
                    .listRowInsets(EdgeInsets())
            }

            if let id = previewID, isLocked(id) {
                Section {
                    Button {
                        showingPremium = true
                    } label: {
                        Label("Unlock Premium to use \(EditorTheme.theme(id: id).name)", systemImage: "crown.fill")
                            .foregroundStyle(PremiumStore.gold)
                    }
                }
            }

            customSection

            Section {
                ForEach(EditorTheme.all) { theme in
                    Button {
                        if isLocked(theme.id) {
                            previewID = theme.id
                        } else {
                            selection = theme.id
                            previewID = nil
                        }
                    } label: {
                        HStack(spacing: 14) {
                            swatch(theme)
                            Text(theme.name)
                                .foregroundStyle(Color.primary)
                            if isLocked(theme.id) {
                                PremiumBadge()
                            }
                            Spacer()
                            if theme.id == selection {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            } else if theme.id == previewID {
                                Image(systemName: "eye")
                                    .foregroundStyle(Color.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPremium) {
            PremiumSheet()
        }
        .sheet(item: $editing) { theme in
            ThemeEditorView(theme: theme, isNew: !customThemes.contains { $0.id == theme.id }, fontID: fontID, fontSize: fontSize, onSave: save)
        }
        .sheet(item: $sharing) { file in
            ShareSheet(url: file.url)
        }
        // Theme files come in types iOS has never heard of, so any file can be picked and the reader decides.
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
            guard case .success(let file) = result else { return }
            read(file)
        }
        .alert("Couldn't Read That Theme", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("It works with theme files for VS Code (.json), TextMate and Sublime Text (.tmTheme), and Xcode (.xccolortheme), plus themes shared from Cherri Shortcuts.")
        }
    }

    // ===================================
    // CUSTOM THEMES
    // ===================================

    private var customSection: some View {
        Section {
            ForEach(customThemes) { theme in
                Button {
                    unlocked {
                        selection = theme.id
                        previewID = nil
                    }
                } label: {
                    HStack(spacing: 14) {
                        swatch(theme.editorTheme)
                        Text(theme.name)
                            .foregroundStyle(Color.primary)
                        Spacer()
                        if theme.id == selection {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { delete(theme) }
                    Button("Edit", systemImage: "pencil") { unlocked { editing = theme } }
                        .tint(.blue)
                }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { unlocked { editing = theme } }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        unlocked { editing = CustomTheme(name: CustomThemes.freeName(theme.name, in: customThemes), colors: theme.colors) }
                    }
                    Button("Share", systemImage: "square.and.arrow.up") { share(theme) }
                    Button("Delete", systemImage: "trash", role: .destructive) { delete(theme) }
                }
            }

            Button {
                // Starts as a copy of the theme in use, so nobody begins with a blank page.
                unlocked { editing = CustomTheme(copying: EditorTheme.theme(id: selection), name: CustomThemes.freeName("My Theme", in: customThemes)) }
            } label: {
                premiumLabel("New Theme", symbol: "plus")
            }
            Button {
                unlocked { importing = true }
            } label: {
                premiumLabel("Import Theme", symbol: "square.and.arrow.down")
            }
        } header: {
            Text("Custom")
        } footer: {
            Text("Import works with VS Code, TextMate, Sublime Text and Xcode themes. Hold one of yours to edit or share it.")
                .foregroundStyle(Color.helperText)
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

    private func save(_ theme: CustomTheme) {
        var themes = customThemes
        if let index = themes.firstIndex(where: { $0.id == theme.id }) {
            themes[index] = theme
        } else {
            themes.append(theme)
            selection = theme.id
        }
        savedThemes = CustomThemes.encode(themes)
        previewID = nil
    }

    private func delete(_ theme: CustomTheme) {
        savedThemes = CustomThemes.encode(customThemes.filter { $0.id != theme.id })
        if selection == theme.id { selection = EditorSettings.defaultThemeID }
    }

    private func read(_ file: URL) {
        let isGranted = file.startAccessingSecurityScopedResource()
        defer { if isGranted { file.stopAccessingSecurityScopedResource() } }

        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= ThemeFile.sizeLimit, let data = try? Data(contentsOf: file), var theme = ThemeFile.read(data, fileName: file.lastPathComponent) else {
            importFailed = true
            return
        }
        theme.name = CustomThemes.freeName(theme.name, in: customThemes)
        save(theme)
    }

    private func share(_ theme: CustomTheme) {
        let name = theme.name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let url = URL.temporaryDirectory.appending(path: name + ".json")
        guard (try? ThemeFile.data(for: theme).write(to: url)) != nil else { return }
        sharing = SharedThemeFile(url: url)
    }

    // A tiny sample of the theme: its background with a few of its colors on top.
    private func swatch(_ theme: EditorTheme) -> some View {
        HStack(spacing: 3) {
            Circle().fill(Color(uiColor: theme.keyword)).frame(width: 7, height: 7)
            Circle().fill(Color(uiColor: theme.string)).frame(width: 7, height: 7)
            Circle().fill(Color(uiColor: theme.action)).frame(width: 7, height: 7)
        }
        .frame(width: 48, height: 30)
        .background(Color(uiColor: theme.background), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
    }
}

// ===================================
// FONT PICKER
// ===================================

// Apple's own font picker, limited to monospaced fonts. It has search, Recents, and a My Fonts tab for fonts installed on the phone.
struct FontPicker: UIViewControllerRepresentable {
    var monospacedOnly = true
    let onPick: (String) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIFontPickerViewController {
        let configuration = UIFontPickerViewController.Configuration()
        if monospacedOnly { configuration.filteredTraits = [.traitMonoSpace] }
        configuration.includeFaces = false

        let picker = UIFontPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIFontPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIFontPickerViewControllerDelegate {
        let onPick: (String) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
            if let name = viewController.selectedFontDescriptor?.postscriptName {
                onPick(name)
            } else {
                onCancel()
            }
        }

        func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) {
            onCancel()
        }
    }
}

