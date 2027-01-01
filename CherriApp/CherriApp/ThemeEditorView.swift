// ===================================
// Theme Editor
// v0.0.1 BUILD 2027-01-01 03:49
// Makes or changes a custom editor theme: a live preview, a name, and a color for each kind of code, picked with Apple's color picker, a hex code, or out of a picture.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// THEME EDITOR
// ===================================

struct ThemeEditorView: View {
    let isNew: Bool
    let fontID: String
    let fontSize: Double
    let onSave: (CustomTheme) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var theme: CustomTheme
    @State private var codePart: CustomTheme.Part?
    @State private var code = ""
    @State private var picturePart: CustomTheme.Part?
    @State private var imageSource: ImageColorSource?

    init(theme: CustomTheme, isNew: Bool, fontID: String, fontSize: Double, onSave: @escaping (CustomTheme) -> Void) {
        self.isNew = isNew
        self.fontID = fontID
        self.fontSize = fontSize
        self.onSave = onSave
        _theme = State(initialValue: theme)
    }

    private var name: String { theme.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    CodePreview(style: EditorStyle(font: EditorSettings.uiFont(id: fontID, size: CGFloat(fontSize)), theme: theme.editorTheme))
                        .listRowInsets(EdgeInsets())
                }

                Section("Name") {
                    TextField("My Theme", text: $theme.name)
                        .submitLabel(.done)
                }

                Section {
                    ForEach(CustomTheme.Part.allCases) { part in
                        row(part)
                    }
                } header: {
                    Text("Colors")
                } footer: {
                    Text("Tap a code to type your own, or to take the color from a picture.")
                        .foregroundStyle(Color.helperText)
                }
            }
            .navigationTitle(isNew ? "New Theme" : "Edit Theme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        theme.name = name
                        onSave(theme)
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                }
            }
            .picksImageColor(from: $imageSource) { color in
                if let picturePart { theme[picturePart] = color }
            }
            .alert(codePart?.title ?? "", isPresented: Binding(get: { codePart != nil }, set: { if !$0 { codePart = nil } }), presenting: codePart) { part in
                TextField(HexCode.text(theme[part]), text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button("Use") {
                    if let color = HexCode.value(of: HexCode.characters(in: code)) { theme[part] = color }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("6 characters, 0–9 and A–F.")
            }
        }
        // A swipe down would throw away every color without asking.
        .interactiveDismissDisabled()
    }

    private func row(_ part: CustomTheme.Part) -> some View {
        HStack {
            Text(part.title)
            Spacer()
            Menu {
                Button("Type a Hex Code", systemImage: "number") {
                    code = ""
                    codePart = part
                }
                Button("From Photo Library", systemImage: "photo.on.rectangle") {
                    picturePart = part
                    imageSource = .photos
                }
                Button("From Files", systemImage: "folder") {
                    picturePart = part
                    imageSource = .files
                }
            } label: {
                Text(HexCode.text(theme[part]))
                    .font(.callout.monospaced())
            }
            ColorPicker(part.title, selection: Binding(get: { Color(uiColor: UIColor(hex: theme[part])) }, set: { theme[part] = UIColor($0).hexValue }), supportsOpacity: false)
                .labelsHidden()
        }
    }
}
