// ===================================
// What's New Release Notes
// v0.0.10 BUILD 2027-01-01 04:52
// The release notes shown on the What's New screen, and the rule for when it appears on its own: once, the first time the app opens after an update. To add a release, put one WhatsNewRelease at the top of `releases` (newest first). Nothing else needs to change.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// MODEL
// ===================================

// One line on the screen: a colored icon tile, a short title and a sentence or two.
struct WhatsNewItem: Identifiable {
    let symbol: String
    let color: Color
    let title: String
    let detail: String
    // Outline symbols fill in at the heavier default, so they can ask for thinner lines.
    var weight: Font.Weight = .semibold
    // Puts a link to the AI slideshow under the text.
    var opensAISetup = false

    var id: String { title }
}

// Everything new in one version. The version must match the app's marketing version (for example 1.1.1) to be shown as an update.
struct WhatsNewRelease: Identifiable {
    let version: String
    let items: [WhatsNewItem]

    var id: String { version }
}

// ===================================
// WHEN TO SHOW IT
// ===================================

enum WhatsNew {
    // The last version whose notes the person has been shown. A brand new install sets it when the Welcome screen ends, so nobody gets both screens back to back.
    static let lastSeenKey = "lastSeenWhatsNewVersion"

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    // The releases to show after an update: everything newer than the last version seen, up to the running one, so someone who skipped a version still sees it. With nothing recorded (the first launch after this screen was added) only the running version is shown, not the whole history.
    static func unseen(since lastSeen: String) -> [WhatsNewRelease] {
        let current = currentVersion

        if lastSeen.isEmpty {
            return releases.filter { $0.version == current }
        }

        return releases.filter {
            $0.version.compare(lastSeen, options: .numeric) == .orderedDescending
                && $0.version.compare(current, options: .numeric) != .orderedDescending
        }
    }

    // How many versions the Settings screen lists. Older entries can stay in `releases`; they just stop being shown, so adding a release is the only upkeep.
    static let historyLimit = 5

    static var history: [WhatsNewRelease] {
        Array(releases.prefix(historyLimit))
    }

    // ===================================
    // RELEASES
    // ===================================

    // Fixes always get the ladybug on red, because red means bug and green means good to go. Nothing else in the list is red.
    // Newest first. Keep titles short and details to a sentence or two, written for someone who has never read the code.
    static let releases: [WhatsNewRelease] = [
        WhatsNewRelease(version: "1.3.0", items: [
            WhatsNewItem(
                symbol: "chevron.left.forwardslash.chevron.right",
                color: .indigo,
                title: "A more powerful code editor",
                detail: "Above the keyboard: find and replace, and a wand that tidies up your code. Both are free. Premium adds line numbers, a Tab key, brackets that close themselves and much more, and you can try every setting before you buy."
            ),
            WhatsNewItem(
                symbol: "bubble.left.and.text.bubble.right.fill",
                color: .orange,
                title: "Claude",
                detail: "Ask Claude from your code and use the answer in the next action. Shortcuts that use Claude now import correctly too. Find it under Third-Party Apps in the action picker."
            ),
            WhatsNewItem(
                symbol: "swatchpalette.fill",
                color: .purple,
                title: "Your own themes",
                detail: "With Premium: make a theme from scratch, or import one made for VS Code, TextMate, Sublime Text or Xcode. Share yours with anyone who has the app."
            ),
            WhatsNewItem(
                symbol: "textformat",
                color: .blue,
                title: "Your own fonts",
                detail: "With Premium: add any TTF or OTF font file, or use fonts from a font app. Look under More Fonts in Appearance."
            ),
            WhatsNewItem(
                symbol: "paintbrush.pointed.fill",
                color: .pink,
                title: "Button and link colors",
                detail: "With Premium: six new colors to choose from, or any color you like. Type a hex code, or take the color right out of a picture."
            ),
            WhatsNewItem(
                symbol: "app.dashed",
                color: .teal,
                title: "New app icon",
                detail: "Cherry on Top, a dump truck full of cherries. It comes with Premium and has a light and a dark version."
            ),
            WhatsNewItem(
                symbol: "photo.stack.fill",
                color: .mint,
                title: "Make GIF",
                detail: "The number of loops and the size you set now make it into the shortcut."
            ),
            WhatsNewItem(
                symbol: "ladybug.slash",
                color: .red,
                title: "Fixes",
                detail: "Apostrophes and slashes in a shortcut's name, and comments in many places, no longer break your code. Compiling twice works when your code defines its own actions. Find filters keep a date and a variable apart."
            ),
        ]),
        // 1.1.2 was pulled before it went live, so its notes are in here too.
        WhatsNewRelease(version: "1.2.0", items: [
            WhatsNewItem(
                symbol: "sparkles",
                color: .purple,
                title: "Build shortcuts with AI",
                detail: "Say what you want and get a finished shortcut. Two new Shortcuts actions, Get Cherri AI Prompt and Make Shortcut from Cherri Code, go on either side of the AI action you like best. Results vary by model.",
                opensAISetup: true
            ),
            WhatsNewItem(
                symbol: "magnifyingglass",
                color: .orange,
                title: "Find actions",
                detail: "Search your contacts, calendar events, reminders, photos, notes, mail and messages, and filter files. The action picker builds the filter for you, with sorting and a limit."
            ),
            WhatsNewItem(
                symbol: "deskclock",
                color: .blue,
                title: "Automations",
                detail: "Start a shortcut at a time, at a place, or when a message, an email or a notification comes in, and much more. Open Automations at the top of the action picker."
            ),
            WhatsNewItem(
                symbol: "list.bullet.rectangle.fill",
                color: .indigo,
                title: "Action picker",
                detail: "Choose apps by name, pick values from menus, and choose from the variables already in your code. Favorites have their own screen."
            ),
            WhatsNewItem(
                symbol: "text.line.first.and.arrowtriangle.forward",
                color: .teal,
                title: "Shortcut Log",
                detail: "Log If writes a line only when a condition is met. Lines can have a title, device details, images and files, and you can share the log as text or JSON."
            ),
            WhatsNewItem(
                symbol: "flag.fill",
                color: .green,
                title: "Report an Issue",
                detail: "Send a report from an error message or from Settings. You see everything in it first, and your code is only included if you turn that on."
            ),
            WhatsNewItem(
                symbol: "square.and.arrow.up.fill",
                color: .blue,
                title: "Quicker Export",
                detail: "Export no longer asks first. To bring the question back, turn on Ask Before Exporting in Settings."
            ),
            WhatsNewItem(
                symbol: "moon.fill",
                color: .purple,
                title: "Focus",
                detail: "Set Focus now turns the Focus on. There is also a new Turn Focus Off action, and Study joins the list of Focus modes.",
                weight: .regular
            ),
            WhatsNewItem(
                symbol: "ellipsis.curlybraces",
                color: .gray,
                title: "Otherwise If",
                detail: "Write it as else if. Importing a shortcut that uses Otherwise If now keeps its condition.",
                weight: .regular
            ),
            WhatsNewItem(
                symbol: "ladybug.slash",
                color: .red,
                title: "Fixes",
                detail: "Calculations no longer lose a part, and += works with decimals, lists and action results. Imports keep more, including \"is between\", dates and Current Date, and blank actions no longer crash them.",
                weight: .regular
            )
        ]),
        WhatsNewRelease(version: "1.1.1", items: [
            WhatsNewItem(
                symbol: "sparkles",
                color: .purple,
                title: "Use Model",
                detail: "One action for Apple Intelligence. Pick Cloud, Cloud Pro, On-Device or ChatGPT right in the action picker, with the web search and follow-up switches."
            ),
            WhatsNewItem(
                symbol: "photo.fill",
                color: .pink,
                title: "Create Image",
                detail: "Style, photo and save options now match the Create Image action in Shortcuts: Any Style, Animation, Genmoji, Illustration, Sketch and ChatGPT."
            ),
            WhatsNewItem(
                symbol: "camera.viewfinder",
                color: .teal,
                title: "Open Visual Intelligence",
                detail: "A new action that opens the Visual Intelligence camera."
            ),
            WhatsNewItem(
                symbol: "paintpalette.fill",
                color: .indigo,
                title: "Icon picker",
                detail: "The glyph picker has a new look: dark glass tiles with a moving light, and columns that drift gently up and down. There is also a new free app icon, AutoMessage."
            ),
            WhatsNewItem(
                symbol: "square.and.arrow.down.fill",
                color: .blue,
                title: "Better imports",
                detail: "Summarize, Key Points and the other Apple Intelligence actions now import as the right action, and shortcuts with an empty List no longer fail to import. If a shortcut has actions Cherri Shortcuts does not support yet, a notice now names the apps they come from."
            ),
            WhatsNewItem(
                symbol: "text.cursor",
                color: .green,
                title: "Editor touch-ups",
                detail: "A paste button in the toolbar replaces your code with the clipboard, and your old code goes to Restore first. Copy as Actions now sits right next to Copy in the edit menu."
            ),
            WhatsNewItem(
                symbol: "square.and.pencil",
                color: .orange,
                title: "Edit actions",
                detail: "Edit in Cherri and Edit Shortcut in Cherri open more reliably, and explain what to do when no shortcut was chosen."
            ),
        ]),
        WhatsNewRelease(version: "1.1.0", items: [
            WhatsNewItem(
                symbol: "wand.and.stars",
                color: .indigo,
                title: "Cherri actions in Shortcuts",
                detail: "Log Step, Get Cherri Code, Edit in Cherri and Edit Shortcut in Cherri now live in the Shortcuts app. Pick any shortcut and open it as code."
            ),
            WhatsNewItem(
                symbol: "list.bullet.rectangle.fill",
                color: .teal,
                title: "Shortcut Log",
                detail: "See how far a shortcut got. Each line has a level, and the log has search, filters, swipe to Copy or Share, and a pause button. It stays on your device."
            ),
            WhatsNewItem(
                symbol: "square.grid.2x2.fill",
                color: .orange,
                title: "Glyph pictures",
                detail: "The name, color and icon picker shows each glyph's picture instead of just its name."
            ),
            WhatsNewItem(
                symbol: "square.and.arrow.down.fill",
                color: .blue,
                title: "Import fixes",
                detail: "Shortcuts with Choose from Menu, emoji text, or variables in dictionaries import more accurately."
            ),
        ]),
        WhatsNewRelease(version: "1.0.6", items: [
            WhatsNewItem(
                symbol: "doc.on.clipboard.fill",
                color: .blue,
                title: "Copy Actions",
                detail: "Import a shortcut from an iCloud link, pick the actions you want, and paste them straight into the Shortcuts app."
            ),
            WhatsNewItem(
                symbol: "doc.on.doc.fill",
                color: .teal,
                title: "Copy as Actions",
                detail: "Select lines of your own code in the editor and paste them into Shortcuts as real actions."
            ),
            WhatsNewItem(
                symbol: "arrow.triangle.branch",
                color: .purple,
                title: "Control Flow",
                detail: "The action picker has a new section: If / Otherwise, Repeat, Repeat with Each and Choose from Menu. Each has a form that writes the block for you, and loop variables show up in the variable menus while you're inside the loop."
            ),
            WhatsNewItem(
                symbol: "clock.arrow.circlepath",
                color: .orange,
                title: "Saved code and Recent",
                detail: "Your code is now stored in a file, and the last 10 downloaded shortcuts are kept in Recent. Restore sits next to the trash can and swaps instead of overwriting."
            ),
            WhatsNewItem(
                symbol: "app.dashed",
                color: .indigo,
                title: "Shortcuts app icon",
                detail: "A new Shortcuts app icon for Premium."
            ),
            WhatsNewItem(
                symbol: "iphone",
                color: .gray,
                title: "Works on iOS 26.0",
                detail: "The minimum iOS version is now 26.0. It was 26.2 by mistake."
            ),
        ]),
        WhatsNewRelease(version: "1.0.5", items: [
            WhatsNewItem(
                symbol: "desktopcomputer",
                color: .teal,
                title: "Sign on your own Mac",
                detail: "Export can now be signed by Cherri Helper, a free companion app for your Mac, instead of the server. Pair it once with a QR code and your shortcuts are signed on your own Mac over your local network. Find it under Settings, Signing, My Mac. If you don't set it up, Export works exactly as before."
            ),
            WhatsNewItem(
                symbol: "app.dashed",
                color: .purple,
                title: "A new default icon",
                detail: "The Cherri cherry is now the default app icon. Original, the previous default, is still available in the App Icon settings, along with a new alternate icon called Minimal."
            ),
            WhatsNewItem(
                symbol: "checkmark.shield.fill",
                color: .green,
                title: "Import crash fix",
                detail: "Importing certain shortcuts, typically very large ones, no longer crashes."
            ),
        ]),
        WhatsNewRelease(version: "1.0.4", items: [
            WhatsNewItem(
                symbol: "arrow.uturn.backward.circle.fill",
                color: .blue,
                title: "Undo and Redo",
                detail: "New Undo and Redo buttons in the code editor. You can also shake your phone to undo."
            ),
            WhatsNewItem(
                symbol: "star.fill",
                color: .orange,
                title: "Favorites",
                detail: "Swipe right on any action to favorite it, or long press an action and choose Favorite. Reorder your favorites anytime with Edit Favorites."
            ),
            WhatsNewItem(
                symbol: "plus.circle.fill",
                color: .green,
                title: "Quick Add",
                detail: "Swipe left on any action in the Actions view to drop its bare code into your editor, then fill in the parameters yourself."
            ),
            WhatsNewItem(
                symbol: "equal.square.fill",
                color: .indigo,
                title: "Variable actions",
                detail: "Support for Set Variable and Add to Variable, with full parameter support and your existing variables ready to pick."
            ),
            WhatsNewItem(
                symbol: "checkmark.circle.fill",
                color: .gray,
                title: "Fixes",
                detail: "Take Video and Play Later actions were mislabeled."
            ),
        ]),
    ]
}
