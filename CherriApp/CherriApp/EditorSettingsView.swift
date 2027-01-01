// ===================================
// Editor Settings Screens
// v0.0.2 BUILD 2027-01-01 04:52
// Indentation, Invisible Characters, Lines, Page Guide, Editing, Search, Formatting and Scrolling. Each has a live editor on top to try the setting in. Without Premium everything can be tried there, but nothing is saved.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// THE LIST IN SETTINGS
// ===================================

struct EditorSettingsRows: View {
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false

    var body: some View {
        row("Indentation", "arrow.right.to.line", .green) { IndentationSettings() }
        row("Invisible Characters", "paragraphsign", .orange) { InvisiblesSettings() }
        row("Lines", "line.3.horizontal", .purple) { LineSettings() }
        row("Page Guide", "sidebar.right", .pink) { PageGuideSettings() }
        row("Editing", "character.cursor.ibeam", .blue) { EditingSettings() }
        row("Search", "magnifyingglass", .green) { SearchSettings() }
        row("Formatting", "wand.and.sparkles", .orange) { FormattingSettings() }
        row("Scrolling", "arrow.up.and.down.and.arrow.left.and.right", .blue) { ScrollingSettings() }
    }

    private func row(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder destination: @escaping () -> some View) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                SettingsLabel(title: title, symbol: symbol, color: color)
                Spacer()
                if !isPremium { PremiumBadge() }
            }
        }
    }
}

// ===================================
// SCREEN
// ===================================

// What every one of these screens shares: the editor to try things in, the Premium row, and where the settings go.
private struct EditorOptionsScreen<Rows: View>: View {
    let title: String
    var sample = Sample.code
    @ViewBuilder let rows: (Binding<EditorOptions>) -> Rows

    @AppStorage(EditorOptions.key) private var saved = ""
    @AppStorage(EditorSettings.fontKey) private var fontID = EditorSettings.systemFontID
    @AppStorage(EditorSettings.sizeKey) private var fontSize = EditorSettings.defaultSize
    @AppStorage(EditorSettings.lightKey) private var lightID = EditorSettings.defaultLightThemeID
    @AppStorage(EditorSettings.darkKey) private var darkID = EditorSettings.defaultDarkThemeID
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @Environment(\.colorScheme) private var colorScheme
    // Without Premium, changes live here and are gone when the screen closes.
    @State private var draft = EditorOptions()
    @State private var showingPremium = false
    @State private var isLarge = false
    @State private var text: String?
    @State private var controller = EditorController()

    private var options: Binding<EditorOptions> {
        Binding(
            get: { isPremium ? EditorOptions(saved: saved) : draft },
            set: { if isPremium { saved = $0.saved } else { draft = $0 } }
        )
    }

    private var style: EditorStyle {
        var style = EditorSettings.style(fontID: fontID, size: fontSize, lightID: lightID, darkID: darkID, dark: colorScheme == .dark, premium: isPremium)
        style.options = options.wrappedValue
        style.showsTabKey = true
        return style
    }

    var body: some View {
        VStack(spacing: 0) {
            CodeEditor(text: Binding(get: { text ?? sample }, set: { text = $0 }), controller: controller, style: style)
                .frame(height: isLarge ? 400 : 200)
                .overlay(alignment: .topTrailing) {
                    Button {
                        withAnimation(.snappy) { isLarge.toggle() }
                    } label: {
                        Image(systemName: isLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.primary)
                            .frame(width: 30, height: 30)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .accessibilityLabel(isLarge ? "Smaller Preview" : "Larger Preview")
                }
                .padding(.horizontal)
                .padding(.vertical, 10)

            List {
                if !isPremium {
                    Section {
                        Button {
                            showingPremium = true
                        } label: {
                            Label("Unlock Premium to use these settings", systemImage: "crown.fill")
                                .foregroundStyle(PremiumStore.gold)
                        }
                    } footer: {
                        Text("You can try them in the preview first.")
                            .foregroundStyle(Color.helperText)
                    }
                }

                rows(options)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPremium) {
            PremiumSheet()
        }
    }
}

private enum Sample {
    static let code = """
    // Try the settings in here
    @name = "Stefan"

    if @name == "Stefan" {
    \talert("This line is long enough to run past the edge of the screen", "Hello")
    }

    repeat i for 3 {
        show("Number {i}")
    }
    """

    static let untidy = """
    // Tap the wand above the keyboard
    @name = ask("What's your name?","Text")



    if @name == "Stefan" {
    alert("Hello {@name}","Hi")   
    } else {
          show("Who are you?")
    }
    """
}

// A section with one line of explanation under it.
private struct Option<Content: View>: View {
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        Section {
            content
        } footer: {
            if let note {
                Text(note).foregroundStyle(Color.helperText)
            }
        }
    }
}

private struct ValueStepper<Value: Strideable>: View {
    let title: String
    let shown: String
    @Binding var value: Value
    let range: ClosedRange<Value>
    let step: Value.Stride

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(shown)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Stepper(title, value: $value, in: range, step: step)
                .labelsHidden()
                .accessibilityValue(shown)
        }
    }
}

// ===================================
// INDENTATION
// ===================================

private struct IndentationSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Indentation") { $options in
            Option(note: "Soft tabs are spaces. They look the same wherever you paste your code.") {
                Toggle("Soft Tabs", isOn: $options.usesSpaces)
                ValueStepper(title: "Tab Width", shown: "\(options.tabWidth)", value: $options.tabWidth, range: EditorOptions.tabWidths, step: 1)
            }

            Option(note: "The Tab key is above the keyboard. Hold it to move a line back out.") {
                Picker("Tab Key", selection: $options.tabKey) {
                    Text("Inserts Tab").tag(EditorOptions.TabKey.insertsTab)
                    Text("Indents Line").tag(EditorOptions.TabKey.indentsLine)
                }
            }

            Option(note: "New lines start where the last one did, and one step further in after a {.") {
                Toggle("Indent New Lines", isOn: $options.indentsNewLines)
            }
        }
    }
}

// ===================================
// INVISIBLE CHARACTERS
// ===================================

private struct InvisiblesSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Invisible Characters") { $options in
            Option {
                Toggle("Show Tabs", isOn: $options.showsTabs)
                Toggle("Show Spaces", isOn: $options.showsSpaces)
                Toggle("Show Line Breaks", isOn: $options.showsLineBreaks)
            }

            Option(note: "They look like normal spaces and often sneak in with code copied from a website.") {
                Toggle("Show Non-Breaking Spaces", isOn: $options.showsNonBreakingSpaces)
            }
        }
    }
}

// ===================================
// LINES
// ===================================

private struct LineSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Lines") { $options in
            Option {
                ValueStepper(title: "Line Height", shown: "\(options.lineHeight)%", value: $options.lineHeight, range: EditorOptions.lineHeights, step: 10)
                ValueStepper(title: "Letter Spacing", shown: options.letterSpacing.formatted(.number.precision(.fractionLength(1))), value: $options.letterSpacing, range: EditorOptions.letterSpacings, step: 0.5)
            }

            Option(note: "Turn this off to scroll sideways instead.") {
                Toggle("Wrap Lines", isOn: $options.wrapsLines)
            }

            Option {
                Toggle("Show Line Numbers", isOn: $options.showsLineNumbers)
                Toggle("Highlight Selected Line", isOn: $options.highlightsLine)
            }

            if options.wrapsLines {
                Option(note: "Wraps lines at the page guide, even on a wider screen.") {
                    Toggle("Constrain Width", isOn: $options.limitsWidth)
                    if options.limitsWidth { GuideColumnStepper(options: $options) }
                }
            }
        }
    }
}

private struct GuideColumnStepper: View {
    @Binding var options: EditorOptions

    var body: some View {
        ValueStepper(title: "Characters", shown: "\(options.guideColumn)", value: $options.guideColumn, range: EditorOptions.guideColumns, step: 5)
    }
}

// ===================================
// PAGE GUIDE
// ===================================

private struct PageGuideSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Page Guide") { $options in
            Option(note: "A line down the editor that shows when your code is getting long. If you don't see it, lower the number.") {
                Toggle("Show Page Guide", isOn: $options.showsPageGuide)
                if options.showsPageGuide { GuideColumnStepper(options: $options) }
            }
        }
    }
}

// ===================================
// EDITING
// ===================================

private struct EditingSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Editing") { $options in
            Option(note: "These are made for normal writing, so they can change your code.") {
                Toggle("Autocorrect", isOn: $options.autocorrects)
                Toggle("Autocapitalize", isOn: $options.autocapitalizes)
            }

            Option(note: "Typing ( also adds the ). Select something first to put it in brackets or quotes.") {
                Toggle("Close Brackets and Quotes", isOn: $options.closesPairs)
            }

            Option(note: "Deleting the ( also deletes the ) right after it.") {
                Toggle("Delete Both Together", isOn: $options.deletesPairs)
            }

            Option(note: "Shows the line and column above the keyboard, the same way error messages count them.") {
                Toggle("Show Cursor Position", isOn: $options.showsCursorPosition)
            }
        }
    }
}

// ===================================
// SEARCH
// ===================================

private struct SearchSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Search") { $options in
            Option(note: "After the last result, the search starts over at the first one.") {
                Toggle("Loop Search Results", isOn: $options.loopsSearch)
            }

            if options.loopsSearch {
                Option(note: "How you can tell it started over.") {
                    Toggle("Show Overlay When Looping", isOn: $options.showsLoopOverlay)
                    Toggle("Haptic Feedback When Looping", isOn: $options.playsLoopHaptic)
                }
            }
        }
    }
}

// ===================================
// FORMATTING
// ===================================

private struct FormattingSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Formatting", sample: Sample.untidy) { $options in
            Option(note: "What the wand above the keyboard tidies up. It never changes what your shortcut does, and you can undo it.") {
                Toggle("Fix Indentation", isOn: $options.formatsIndent)
                Toggle("Space After Commas", isOn: $options.formatsCommas)
                Toggle("Remove Spaces at Line Ends", isOn: $options.trimsLineEnds)
                Toggle("One Blank Line at Most", isOn: $options.limitsBlankLines)
            }
        }
    }
}

// ===================================
// SCROLLING
// ===================================

private struct ScrollingSettings: View {
    var body: some View {
        EditorOptionsScreen(title: "Scrolling") { $options in
            Option(note: "Extra room past the end of your code, as a share of the editor's size. Sideways only works with Wrap Lines off.") {
                ValueStepper(title: "Vertical Overscroll", shown: options.verticalOverscroll.formatted(.percent), value: $options.verticalOverscroll, range: EditorOptions.overscrolls, step: 0.25)
                ValueStepper(title: "Horizontal Overscroll", shown: options.horizontalOverscroll.formatted(.percent), value: $options.horizontalOverscroll, range: EditorOptions.overscrolls, step: 0.25)
            }

            Option(note: "Keeps the code from drifting sideways while you scroll up and down.") {
                Toggle("Lock Scroll Direction", isOn: $options.locksScrollDirection)
            }

            Option(note: "The rubber band effect at the edges.") {
                Toggle("Bounce Horizontally", isOn: $options.bouncesHorizontally)
                Toggle("Bounce Vertically", isOn: $options.bouncesVertically)
            }
        }
    }
}
