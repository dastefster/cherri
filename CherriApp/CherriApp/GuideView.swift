// ===================================
// In-App Guide
// v0.0.19 BUILD 2026-12-21 21:02
// Basic documentation sheet: getting started, Cherri syntax basics, the Actions picker, Compile vs Export, automations, troubleshooting, and credits. Content lives in the guideSections array so it can be edited without touching layout code.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// GUIDE CONTENT MODEL
// ===================================

enum GuideBlock {
    case text(String)   // Supports **bold** and `code` markdown.
    case code(String)   // Monospaced, selectable.
    case tip(String)    // Highlighted note.
}

struct GuideSection: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let blocks: [GuideBlock]
}

// ===================================
// GUIDE CONTENT
// ===================================

let guideSections: [GuideSection] = [
    GuideSection(id: "start", title: "Getting started", symbol: "play.circle", blocks: [
        .text("Cherri Shortcuts turns code into a real Apple Shortcut. Your code is saved automatically, so closing the app never loses work."),
        .text("**1. Write.** Type Cherri code in the editor, or tap **Actions** to search the actions you know from Shortcuts. Fill in the form and the action is inserted at your cursor."),
        .text("**2. Compile.** Checks your code. Success shows the size of the shortcut. Errors appear under the editor."),
        .text("**3. Export.** Signs the shortcut and opens the share sheet. Choose the **Shortcuts** icon (swipe the row if you don't see it) then tap the blue **Add Shortcut** button in the Shortcuts app to add it to your library."),
        .text("**4. Clear.** Tap the red trash icon to instantly clear the editor. A safety alert ensures you don't accidentally erase your work."),
        .text("**Import.** Already have a shortcut? Tap **Import** to turn it back into code you can read and change. See *Importing a shortcut* below."),
        .code("alert(\"Hello from Cherri\")"),
    ]),
    GuideSection(id: "syntax", title: "Cherri basics", symbol: "chevron.left.forwardslash.chevron.right", blocks: [
        .text("**Comments** start with `//`."),
        .code("// this line is ignored"),
        .text("**Variables** start with `@`. To use one inside text, wrap it in braces."),
        .code("@name = \"Stefan\"\nalert(\"Hello {@name}\")"),
        .text("**Math** works on variables with `+=`, `-=`, `*=` and `/=`."),
        .code("@count = 0\n@count += 1"),
        .text("**Conditions** use `if` and `else`. Put a variable on the left side of the comparison."),
        .code("if @count > 2 {\n    show(\"Big\")\n} else {\n    show(\"Small\")\n}"),
        .text("**Repeating** runs a block several times, or once per item in a list."),
        .code("repeat i for 3 {\n    @count += 1\n}\n\n@items = [\"a\", \"b\", \"c\"]\nfor item in @items {\n    show(\"{item}\")\n}"),
        .text("**Constants** keep an action's result so you can use it later. They make smaller shortcuts than variables."),
        .code("const total = add(2, 3)\nshow(\"{total}\")"),
        .text("**Functions** let you reuse code."),
        .code("function add(number a, number b): number {\n    const s = @a + @b\n    output(\"{s}\")\n}"),
        .tip("The full language reference is linked at the bottom of this guide."),
    ]),
    GuideSection(id: "picker", title: "Using the Actions picker", symbol: "list.bullet.rectangle", blocks: [
        .text("Tap **Actions** to search or browse. Choose an action to open its form. Fill in what you need and leave the rest empty, because optional parameters can be skipped."),
        .text("**Swipe left** on an action and tap **Quick Add** to skip the form and drop the action into your code right away."),
        .text("**Swipe right** on an action to star it as a favorite. Favorites sit at the top of the list, and **Edit Favorites** lets you put them in your own order."),
        .text("The **i** button explains what each parameter accepts. Tapping an allowed value in the help inserts it at your cursor."),
        .text("The variable menu in a form lists the variables in your code, newest first, plus Cherri's built-ins, so you can drop one in without typing it."),
        .tip("Actions are inserted where your cursor is. Tap in the editor first to choose the spot."),
    ]),
    GuideSection(id: "export", title: "Compile vs. Export", symbol: "square.and.arrow.up", blocks: [
        .text("**Compile** runs entirely on your device and sends nothing anywhere."),
        .text("**Export** needs an internet connection. iOS only imports signed shortcuts, so your shortcut is sent to be signed, then returned to you. By default the signing server does it. If you set up Cherri Helper on your Mac, your Mac does it instead."),
        .text("In the share sheet, choose the **Shortcuts** icon (swipe the row if you don't see it). Shortcuts opens with an Add Shortcut screen. Tap the blue **Add Shortcut** button at the bottom."),
    ]),
    GuideSection(id: "import", title: "Importing a shortcut", symbol: "square.and.arrow.down", blocks: [
        .text("**Import** turns a shortcut you already have into Cherri code, so you can read it, change it and export it again. There are two ways to start."),
        .text("**From the app.** In the Shortcuts app, open a shortcut's share menu and tap **Copy iCloud Link**. Come back here, tap **Import**, tap **Paste**, then tap **Import** again."),
        .text("**From the share sheet.** In the Shortcuts app, tap **Share** on a shortcut and choose **Cherri Shortcuts** in the share sheet (swipe the row, or tap More, if you don't see it). Cherri Shortcuts opens and imports the shortcut by itself."),
        .text("If your editor already has code, the app asks before replacing it. An empty editor, or the untouched starter code, is replaced without asking."),
        .text("Automation triggers come across as `#trigger` lines. The Automation switch, Confirm Before Run and places aren't stored in the shortcut, so they aren't imported."),
        .text("Import needs an internet connection, because the app asks iCloud for the shortcut behind the link."),
        .tip("Shortcuts may ask you to **Create iCloud Link** first. Tap **Share** to continue. Anyone who has that link can view the shortcut."),
    ]),
    GuideSection(id: "style", title: "Name, color and icon", symbol: "paintpalette", blocks: [
        .text("Put these lines at the very top of your code to style the shortcut you export:"),
        .code("#define name My Shortcut\n#define color blue\n#define glyph hammer"),
        .text("**name** is what your shortcut is called when you import it. Without it, the shortcut is called Shortcut."),
        .text("**color** can be `red`, `darkorange`, `orange`, `yellow`, `green`, `teal`, `lightblue`, `blue`, `darkblue`, `violet`, `purple`, `pink`, `darkgray`, `gray` or `taupe`."),
        .text("**glyph** is the icon shown on the shortcut. `apple` and `hammer` are two examples."),
        .tip("All three lines are optional. Use only the ones you want."),
    ]),
    GuideSection(id: "automations", title: "Automations", symbol: "bolt.circle", blocks: [
        .text("An **automation** starts a shortcut by itself, like when your phone connects to CarPlay. In Cherri, write one with a `#trigger` line near the top, above your actions."),
        .code("#trigger bluetooth disconnect \"JBL Vibe Beam 2\"\n#trigger carplay connect\n#trigger lowPower on\n#trigger airplane both\n#trigger focus \"Driving\" enable\n\nalert(\"Hello\")"),
        .text("You can add as many triggers as you like. The shortcut runs when **any** of them happens."),
        .text("**Triggers Cherri can write:** `bluetooth`, `carplay`, `charging`, `wifi`, `battery`, `screenshot`, `lowPower`, `airplane` and `focus`. `stageManager` and `display` exist too, but only on a Mac."),
        .text("**Bluetooth** can name devices in quotes, separated by commas. Leave them off to choose in Shortcuts."),
        .text("**Focus** takes one mode in quotes, then `enable` (when it turns on), `disable` (when it turns off) or `both`. The modes are \"Do Not Disturb\", \"Personal\", \"Driving\", \"Study\", \"Reduce Interruptions\", \"Sleep\", \"Work\", \"Fitness\", \"Gaming\", \"Mindfulness\" and \"Reading\". The mode also has to be set up in Settings on your phone."),
        .text("**Values.** `bluetooth`, `carplay`, `charging` and `display` take `connect`, `disconnect` or `both`. `lowPower`, `airplane` and `stageManager` take `on`, `off` or `both`. `wifi` takes `joined`, `disconnected` or `both`. `screenshot` takes `photos`, `files` or `clipboard`, and `battery` takes a percentage."),
        .tip("Shortcuts adds every imported automation **switched off**, and no code can change that. Open the shortcut and turn each trigger on. The **Automation** and **Confirm Before Run** switches, and places for Arrive and Leave, are kept on your device, so Cherri can't set them."),
        .text("Other triggers, like Time of Day, Arrive, Leave, App and Focus modes you made yourself, aren't supported yet. When you import a shortcut that has one, it appears as a `//` comment so you can see it was there."),
    ]),
    GuideSection(id: "trouble", title: "Troubleshooting", symbol: "wrench.and.screwdriver", blocks: [
        .text("**Export spins forever after choosing Save to Files.** Force-quit Cherri Shortcuts and reopen it, then pick the **Shortcuts** icon instead."),
        .text("**Shortcuts shows an \"Unknown action\" with an Update Shortcuts button.** The action needs a newer iOS than the one you're running. Some Photos actions need iOS 27."),
        .text("**A third-party action shows an install prompt.** Install that app from the App Store, then add the shortcut again."),
        .text("**An action asks you to choose something when it runs** (a space, folder, list or album). That's expected. These choices are specific to your device, so the shortcut asks you at run time."),
        .text("**Import says iCloud couldn't find the shortcut.** The link may be old, or sharing may be off. Copy a fresh iCloud link and try again. A link you shared a moment ago can take a few seconds to appear, so the app waits and tries again before it gives up."),
        .text("**Import says some actions aren't supported yet.** The shortcut still imports. The actions Cherri Shortcuts doesn't know are kept in your code as `rawAction` lines. They may lose their settings or not work once compiled. Tap **Tell Support** to report them."),
        .text("**Export fails or can't reach the signing server.** Export needs the signing server to be online. If Signing is set to My Mac, check that Cherri Helper is running on your Mac, that both devices are on the same Wi-Fi, and that the Mac is signed in to iCloud. Compile always works, so you can still check your code."),
        .text("**My automation never runs.** Shortcuts adds imported automations switched off. Open the shortcut and turn each trigger on. Triggers that need a choice you haven't made yet, like a place, a time or an NFC tag, stay greyed out until you make it."),
        .text("**Export says nothing was built.** The code has no actions, or the AI wrote `MISSING` notes because Cherri can't do part of the request yet. The message lists what is missing."),
        .text("**Error messages are long.** The red line under the editor is the important one. Tap **Show details** for the rest, or **Copy full message** to send it to me."),
    ]),
    GuideSection(id: "about", title: "About", symbol: "info.circle", blocks: [
        .text("Cherri Shortcuts is made by Stefan Hottel (@dastefster) 🍒🔨"),
        .text("It's built on **Cherri**, the open source Shortcuts language created by electrikmilk."),
    ]),
]

// ===================================
// GUIDE VIEW
// ===================================

struct GuideView: View {
    let onShowWelcome: () -> Void
    // Own expand/collapse state: DisclosureGroup rows did not respond to taps inside this List.
    @State private var expanded: Set<String> = ["start"]

    var body: some View {
        Group {
            List {
                ForEach(guideSections) { section in
                    sectionRow(section)
                }

                Section {
                    Link(destination: URL(string: "https://cherrilang.org/language/")!) {
                        Label("Cherri language reference", systemImage: "book")
                    }
                    Link(destination: URL(string: "https://github.com/electrikmilk/cherri")!) {
                        Label("Cherri on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Button(action: onShowWelcome) {
                        Label("Show welcome screen", systemImage: "hand.wave")
                    }
                }
            }
            .navigationTitle("Guide")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // ===================================
    // SECTION ROW
    // ===================================

    private func sectionRow(_ section: GuideSection) -> some View {
        let isOpen = expanded.contains(section.id)
        return VStack(alignment: .leading, spacing: 12) {
            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isOpen { expanded.remove(section.id) } else { expanded.insert(section.id) }
                }
            }) {
                HStack {
                    Label(section.title, systemImage: section.symbol)
                        .font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                        GuideBlockView(block: block)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// ===================================
// BLOCK RENDERING
// ===================================

// Shared by the Guide and the Documentation pages.
struct GuideBlockView: View {
    let block: GuideBlock

    var body: some View {
        switch block {
        case .text(let string):
            Text(LocalizedStringKey(string))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        case .code(let string):
            Text(string)
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
        case .tip(let string):
            Label(string, systemImage: "lightbulb")
                .font(.footnote)
                .foregroundStyle(Color.helperText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

