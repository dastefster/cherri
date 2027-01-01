// ===================================
// Accent Colors
// v0.0.10 BUILD 2027-01-01 06:01
// The color of action buttons, links and highlights: the choices, which one is in use, how the whole app gets it, the row of swatches in Appearance, and Apple's color picker and a hex box for any other color. Separate from the code editor themes.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit

// ===================================
// CHOICES
// ===================================

// One color needs two shades. A button is a filled shape with a label on top, and a link is thin text on the page, so a yellow that works as a button is unreadable as a link on white.
struct AccentChoice: Identifiable, Equatable {
    struct Shade: Equatable {
        let light: UInt32
        let dark: UInt32

        var uiColor: UIColor {
            let (light, dark) = (light, dark)
            return UIColor { traits in
                UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
            }
        }
    }

    let id: String
    let title: String
    let button: Shade
    let text: Shade
    // White is too faint on the brightest buttons, so those get a black label.
    var blackLabel = false

    // Buttons and other filled shapes.
    var fill: Color { Color(uiColor: button.uiColor) }
    // Links, icons, checkmarks and selection outlines.
    var link: Color { Color(uiColor: text.uiColor) }
    // Whatever sits on top of a filled shape.
    var label: Color { blackLabel ? .black : .white }

    // No red: in this app red means an error or something that deletes.
    static let all: [AccentChoice] = [
        AccentChoice(id: "cherri", title: "Cherri Purple", button: Shade(light: 0x8E3B8F, dark: 0xA24CA3), text: Shade(light: 0x8E3B8F, dark: 0xC27FC3)),
        AccentChoice(id: "blue", title: "Blue", button: Shade(light: 0x007AFF, dark: 0x0A84FF), text: Shade(light: 0x0066D6, dark: 0x4DA3FF)),
        AccentChoice(id: "green", title: "Green", button: Shade(light: 0x62BA46, dark: 0x62BA46), text: Shade(light: 0x2F7D1A, dark: 0x73CC57), blackLabel: true),
        AccentChoice(id: "yellow", title: "Yellow", button: Shade(light: 0xFFC600, dark: 0xFFC600), text: Shade(light: 0x856300, dark: 0xFFCF2E), blackLabel: true),
        AccentChoice(id: "orange", title: "Orange", button: Shade(light: 0xF7821B, dark: 0xF7821B), text: Shade(light: 0xAD5200, dark: 0xFF9A3D), blackLabel: true),
        AccentChoice(id: "pink", title: "Pink", button: Shade(light: 0xF74F9E, dark: 0xF74F9E), text: Shade(light: 0xC4246E, dark: 0xFF77B5)),
        AccentChoice(id: "graphite", title: "Graphite", button: Shade(light: 0x737378, dark: 0x8C8C8C), text: Shade(light: 0x636368, dark: 0xB4B4BA)),
    ]

    static let standard = all[0]
    static let customID = "custom"
    // An Easter egg: the color of Gingerella's fur, picked from a photo of her. Typing her code shows her name instead of "Custom".
    static let gingerella: UInt32 = 0xCE834B

    // Any color at all. The button keeps the picked color unless it would vanish into the page (black in dark mode, white in light mode). The link shade moves toward black or white until it can be read.
    static func custom(_ hex: UInt32) -> AccentChoice {
        let button = Shade(
            light: AccentContrast.adjusted(hex, on: 0xFFFFFF, atLeast: 1.3, toward: 0x000000),
            dark: AccentContrast.adjusted(hex, on: 0x1C1C1E, atLeast: 1.5, toward: 0xFFFFFF)
        )
        // Measured on the gray behind the cards in light mode and the lighter cards of a sheet in dark mode. Those are the hardest places a link sits, so it's readable everywhere else too.
        let text = Shade(
            light: AccentContrast.adjusted(hex, on: 0xF2F2F7, atLeast: 4.5, toward: 0x000000),
            dark: AccentContrast.adjusted(hex, on: 0x2C2C2E, atLeast: 4.5, toward: 0xFFFFFF)
        )
        // White unless it's too faint in either mode. The ready-made colors above follow the same rule.
        let whiteWorks = [button.light, button.dark].allSatisfy { AccentContrast.ratio(0xFFFFFF, $0) >= 3 }

        return AccentChoice(id: customID, title: hex == gingerella ? "Gingerella Orange" : "Custom", button: button, text: text, blackLabel: !whiteWorks)
    }
}

// ===================================
// CONTRAST
// ===================================

// The standard WCAG contrast math: 1 is invisible, 21 is black on white, and 4.5 is the usual minimum for text.
enum AccentContrast {
    static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let (high, low) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (high + 0.05) / (low + 0.05)
    }

    // Mixes in a little more of the other color at a time, so the result stays as close to the picked color as it can.
    static func adjusted(_ hex: UInt32, on page: UInt32, atLeast minimum: Double, toward end: UInt32) -> UInt32 {
        for step in 0...50 {
            let mixed = mix(hex, end, Double(step) / 50)
            if ratio(mixed, page) >= minimum { return mixed }
        }
        return end
    }

    private static func channels(_ hex: UInt32) -> [Double] {
        [16, 8, 0].map { Double((hex >> UInt32($0)) & 0xFF) / 255 }
    }

    private static func luminance(_ hex: UInt32) -> Double {
        let linear = channels(hex).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
        zip(channels(a), channels(b)).reduce(0) { result, pair in
            result << 8 | UInt32(((pair.0 + (pair.1 - pair.0) * amount) * 255).rounded())
        }
    }
}

// ===================================
// HEX CODES
// ===================================

enum HexCode {
    static func text(_ hex: UInt32) -> String {
        String(format: "#%06X", hex)
    }

    // The code in whatever was typed or pasted, without the #. "ff8800", "#FF8800", "0xFF8800" and "color: #ff8800;" all come out as FF8800. Letters past F are left in, so the screen can say what's wrong with them instead of quietly turning GG8800 into 8800.
    static func characters(in typed: String) -> String {
        // A code standing on its own. The last one wins, so pasting after a finished code replaces it. Two extra digits are transparency, which a button color doesn't have.
        let code = /(?:^|[^0-9A-Za-z]|0[xX])([0-9A-Fa-f]{6})(?:[0-9A-Fa-f]{2})?(?![0-9A-Za-z])/
        if let match = typed.matches(of: code).last {
            return match.output.1.uppercased()
        }

        let characters = typed.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.uppercased()
        // Two codes stuck together is a paste onto a finished one. Anything shorter is someone typing past the end.
        return String(characters.count >= 12 ? characters.suffix(6) : characters.prefix(6))
    }

    static func hasBadLetter(_ characters: String) -> Bool {
        characters.contains { !$0.isHexDigit }
    }

    static func value(of characters: String) -> UInt32? {
        characters.count == 6 ? UInt32(characters, radix: 16) : nil
    }
}

// The codes someone has entered, newest first, kept as one line of text like "FF8800,00C2A8".
enum RecentHexCodes {
    static let key = "accentRecentCodes"
    static let limit = 20

    static func list(from saved: String) -> [UInt32] {
        saved.split(separator: ",").compactMap { UInt32($0, radix: 16) }
    }

    // A code that's already in the list moves to the top instead of showing up twice.
    static func adding(_ hex: UInt32, to saved: String) -> String {
        let others = list(from: saved).filter { $0 != hex }
        return ([hex] + others).prefix(limit).map { String(format: "%06X", $0) }.joined(separator: ",")
    }

    static func removing(_ hex: UInt32, from saved: String) -> String {
        list(from: saved).filter { $0 != hex }.map { String(format: "%06X", $0) }.joined(separator: ",")
    }
}

// ===================================
// SETTING
// ===================================

enum AccentSettings {
    static let key = "accentColorID"
    // Kept apart from the choice, so a custom color is still there after trying one of the others.
    static let customKey = "accentCustomColor"
    static let firstCustom = 0x5E5CE6

    // The color to use. Without Premium it's always Cherri Purple, whatever was picked before, so a refund can't leave a paid color behind.
    static func choice(id: String, custom: Int, premium: Bool) -> AccentChoice {
        guard premium || PremiumFeatures.accentIsFree(id) else { return .standard }
        if id == AccentChoice.customID { return .custom(UInt32(clamping: custom)) }
        return AccentChoice.all.first { $0.id == id } ?? .standard
    }

    // The Share extension is a separate program that can't read the app's settings, so the two button shades are left where it can. Keep the keys identical to ShareViewController.swift.
    static func shareWithExtension(_ choice: AccentChoice) {
        guard let defaults = UserDefaults(suiteName: SharedImport.groupID) else { return }
        defaults.set(Int(choice.button.light), forKey: "accentButtonLight")
        defaults.set(Int(choice.button.dark), forKey: "accentButtonDark")
        defaults.set(choice.blackLabel, forKey: "accentBlackLabel")
    }

    // Everything iOS draws for the app takes its color from the window: alerts, menus, toolbars and plain text buttons.
    static func paintWindows(_ choice: AccentChoice) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.tintColor = choice.text.uiColor
            }
        }
    }
}

// ===================================
// HANDING IT TO THE APP
// ===================================

extension EnvironmentValues {
    @Entry var accent: AccentChoice = .standard
}

// Goes on the main screen once. Every screen and sheet under it reads the color from the environment, so a change shows up everywhere at once.
private struct AccentRoot: ViewModifier {
    @AppStorage(AccentSettings.key) private var accentID = AccentChoice.standard.id
    @AppStorage(AccentSettings.customKey) private var customColor = AccentSettings.firstCustom
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false

    func body(content: Content) -> some View {
        let choice = AccentSettings.choice(id: accentID, custom: customColor, premium: isPremium)

        content
            .environment(\.accent, choice)
            .onChange(of: choice, initial: true) { _, choice in
                AccentSettings.paintWindows(choice)
                AccentSettings.shareWithExtension(choice)
            }
    }
}

// The filled button: Compile, Get Started, Continue, Send Report.
private struct AccentButton: ViewModifier {
    @Environment(\.accent) private var accent
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .tint(accent.fill)
            .foregroundStyle(isEnabled ? AnyShapeStyle(accent.label) : AnyShapeStyle(.tertiary))
    }
}

extension View {
    func accentRoot() -> some View { modifier(AccentRoot()) }
    func accentButton() -> some View { modifier(AccentButton()) }
}

// ===================================
// APPLE'S COLOR PICKER
// ===================================

// The system screen with the grid, the spectrum and the sliders. Presented with UIKit instead of inside a SwiftUI sheet, because its eyedropper has to hide the whole screen to pick a color from what's behind it.
@MainActor
final class AccentPicker: NSObject, UIColorPickerViewControllerDelegate {
    static let shared = AccentPicker()

    private var onPick: (UInt32) -> Void = { _ in }
    private weak var openPicker: UIColorPickerViewController?

    func present(startingAt hex: UInt32, onPick: @escaping (UInt32) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        // A quick second tap must not stack another one.
        guard let top, !(top is UIColorPickerViewController) else { return }

        self.onPick = onPick

        let picker = UIColorPickerViewController()
        picker.title = "Buttons and Links"
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(hex: hex)
        picker.delegate = self
        openPicker = picker
        top.present(picker, animated: true)
    }

    func close(then finish: @escaping () -> Void) {
        guard let openPicker else { return finish() }
        openPicker.dismiss(animated: true, completion: finish)
    }

    // While a finger is still dragging, every step would recolor the whole app, so only the color it stops on counts.
    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        guard !continuously else { return }

        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        guard color.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return }

        // The picker can return colors outside the normal range on a wide-color screen.
        onPick([red, green, blue].reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) })
    }
}

// ===================================
// PICKER
// ===================================

// A sample and a row of swatches, for the Appearance screen. Like the themes, a locked color can be tried on the sample before the paywall comes up.
struct AccentSection: View {
    @Binding var selection: String
    // The screen opens the paywall. A sheet put on a list section is copied onto every row, and then none of them open.
    let onUnlock: () -> Void
    // The screen also opens the pictures, for the same reason, and the color picked from one comes back through here.
    @Binding var imageSource: ImageColorSource?
    @Binding var imageColor: UInt32?
    let onGingerella: () -> Void

    @AppStorage(AccentSettings.customKey) private var customColor = AccentSettings.firstCustom
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @State private var previewID: String?
    // A custom color picked without Premium. Only saved once it's unlocked.
    @State private var previewCustom: UInt32?
    @AppStorage(RecentHexCodes.key) private var recentCodes = ""
    @State private var hexText = ""
    // A finished code that hasn't gone into the history yet. It waits until they're done typing, so correcting one digit doesn't save both.
    @State private var enteredHex: UInt32?
    @FocusState private var editingHex: Bool
    @Environment(\.colorScheme) private var colorScheme

    private func isLocked(_ choice: AccentChoice) -> Bool {
        !isPremium && !PremiumFeatures.accentIsFree(choice.id)
    }

    private var active: AccentChoice {
        AccentSettings.choice(id: selection, custom: customColor, premium: isPremium)
    }

    private var options: [AccentChoice] {
        AccentChoice.all + [.custom(previewCustom ?? UInt32(clamping: customColor))]
    }

    private var shown: AccentChoice {
        options.first { $0.id == previewID } ?? active
    }

    private func choose(_ choice: AccentChoice) {
        if isLocked(choice) {
            previewID = choice.id
        } else {
            selection = choice.id
            previewID = nil
        }

        guard choice.id == AccentChoice.customID else { return }

        AccentPicker.shared.present(startingAt: previewCustom ?? UInt32(clamping: customColor)) { hex in
            use(hex)
            // Apple's screen covers this one, so it has to close before she can be seen.
            if hex == AccentChoice.gingerella { AccentPicker.shared.close(then: onGingerella) }
        }
    }

    // A color from the picker or the hex box. Without Premium it only shows on the sample.
    private func use(_ hex: UInt32) {
        if isPremium {
            customColor = Int(hex)
            selection = AccentChoice.customID
            previewID = nil
        } else {
            previewCustom = hex
            previewID = AccentChoice.customID
        }
    }

    // The code of the color on the sample. A custom one shows exactly what was picked, even where the app had to shift it to keep it visible.
    private var shownHex: String {
        if shown.id == AccentChoice.customID {
            return HexCode.text(previewCustom ?? UInt32(clamping: customColor))
        }
        return HexCode.text(colorScheme == .dark ? shown.button.dark : shown.button.light)
    }

    private var hexHasBadLetter: Bool {
        editingHex && HexCode.hasBadLetter(HexCode.characters(in: hexText))
    }

    // How far along a half-typed code is, or what's wrong with it. Shown in the row itself, because the keyboard covers the text under the section.
    private var hexNote: String? {
        if hexHasBadLetter { return "Only 0–9 and A–F" }

        let count = HexCode.characters(in: hexText).count
        return editingHex && (1..<6).contains(count) ? "\(count) of 6" : nil
    }

    private func saveEnteredHex() {
        guard let hex = enteredHex else { return }
        recentCodes = RecentHexCodes.adding(hex, to: recentCodes)
        enteredHex = nil
    }

    var body: some View {
        Section {
            sample
                .onChange(of: isPremium) { _, unlocked in
                    // The color they were looking at is the one they just paid for.
                    if unlocked, let previewID {
                        if let previewCustom { customColor = Int(previewCustom) }
                        selection = previewID
                    }
                    previewID = nil
                    previewCustom = nil
                }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            swatches
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            hexRow
            if !recentCodes.isEmpty { recentRow }
            imageRow

            if isLocked(shown) {
                Button(action: onUnlock) {
                    Label(shown.id == AccentChoice.customID ? "Unlock Premium to use any color" : "Unlock Premium to use \(shown.title)", systemImage: "crown.fill")
                        .foregroundStyle(PremiumStore.gold)
                }
            }
        } header: {
            Text("Buttons and Links")
        } footer: {
            Text("The color of action buttons, links and highlights. It doesn't change the code editor.")
                .foregroundStyle(Color.helperText)
        }
    }

    // Looks like the real thing but isn't a button, so a tap can't be mistaken for compiling something.
    private var sample: some View {
        HStack(spacing: 16) {
            Text("Compile")
                .fixedSize()
                .foregroundStyle(shown.label)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Capsule().fill(shown.fill))
            Text("Link text")
                .fixedSize()
                .foregroundStyle(shown.link)
            Spacer(minLength: 0)
            Text(shown.title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color.helperText)
        }
        .accessibilityHidden(true)
    }

    private var hexRow: some View {
        HStack {
            Text("Hex Code")
            if let hexNote {
                Text(hexNote)
                    .font(.footnote)
                    .foregroundStyle(hexHasBadLetter ? Color("CherriRed") : Color.helperText)
            }
            Spacer()
            // Empty while it's being edited, with the current code as the placeholder, so a paste never lands on the end of the old one.
            TextField(shownHex, text: $hexText)
                .font(.body.monospaced())
                .foregroundStyle(hexHasBadLetter ? Color("CherriRed") : Color.primary)
                .multilineTextAlignment(.trailing)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($editingHex)
                .accessibilityLabel("Hex Code")
        }
        .contentShape(Rectangle())
        .onTapGesture { editingHex = true }
        .onAppear { hexText = shownHex }
        .onChange(of: shownHex) { _, hex in
            if !editingHex { hexText = hex }
        }
        .onChange(of: editingHex) { _, editing in
            // Leaving with half a code puts the real one back.
            hexText = editing ? "" : shownHex
            if !editing { saveEnteredHex() }
        }
        .onDisappear { saveEnteredHex() }
        .onChange(of: hexHasBadLetter) { _, isBad in
            guard isBad else { return }

            UINotificationFeedbackGenerator().notificationOccurred(.error)
            AccessibilityNotification.Announcement("Hex codes only use 0 to 9 and A to F").post()
        }
        .onChange(of: hexText) { before, typed in
            guard editingHex else { return }

            let characters = HexCode.characters(in: typed)
            let tidy = characters.isEmpty ? "" : "#" + characters
            if tidy == before {
                // Putting back the text that was there before the keystroke looks like no change to SwiftUI, and the extra character would stay on screen, so that one has to wait a moment.
                Task {
                    if hexText == typed { hexText = tidy }
                }
            } else if tidy != typed {
                // Everything else is fixed right away. Waiting here could drop the next letter of someone typing fast.
                hexText = tidy
            }
            let previous = enteredHex
            enteredHex = HexCode.value(of: characters)
            if let enteredHex { use(enteredHex) }
            if enteredHex == AccentChoice.gingerella && previous != enteredHex {
                // The keyboard would cover half of her.
                editingHex = false
                onGingerella()
            }
        }
    }

    // Apple's eyedropper only reads the screen, so a logo saved in Photos or Files gets a way in of its own.
    private var imageRow: some View {
        Menu {
            Button("Photo Library", systemImage: "photo.on.rectangle") { imageSource = .photos }
            Button("Files", systemImage: "folder") { imageSource = .files }
        } label: {
            Label("Color from an Image", systemImage: "eyedropper")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .onChange(of: imageColor) { _, picked in
            guard let picked else { return }
            use(picked)
            recentCodes = RecentHexCodes.adding(picked, to: recentCodes)
            imageColor = nil
        }
    }

    // The last codes entered, newest first, one tap each. Holding one shows its code and the ways to clean up.
    private var recentRow: some View {
        let recent = RecentHexCodes.list(from: recentCodes)

        return HStack(spacing: 12) {
            Text("Recent")

            ScrollViewReader { scroller in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(recent, id: \.self) { hex in
                            // A menu with a tap action, not a button with a context menu: in a list, a context menu belongs to the whole row, so holding any dot opened the first one's menu.
                            Menu {
                                Section(HexCode.text(hex)) {
                                    Button("Remove", systemImage: "minus.circle", role: .destructive) { remove(hex) }
                                    Button("Clear Recent Colors", systemImage: "trash", role: .destructive) {
                                        withAnimation { recentCodes = "" }
                                    }
                                }
                            } label: {
                                recentDot(hex)
                            } primaryAction: {
                                editingHex = false
                                use(hex)
                                withAnimation {
                                    recentCodes = RecentHexCodes.adding(hex, to: recentCodes)
                                    scroller.scrollTo(hex, anchor: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                            .menuOrder(.fixed)
                            .accessibilityLabel("Recent color \(HexCode.text(hex))")
                            .accessibilityAddTraits(isShown(hex) ? .isSelected : [])
                            .accessibilityAction(named: "Remove") { remove(hex) }
                        }
                    }
                }
                // A new code goes in at the front, so the row goes back there to show it.
                .onChange(of: recent.first) { _, newest in
                    guard let newest else { return }
                    withAnimation { scroller.scrollTo(newest, anchor: .leading) }
                }
            }
        }
        // The dots run to the card's edge, which shows there's more to swipe to.
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 0))
    }

    private func isShown(_ hex: UInt32) -> Bool {
        shown.id == AccentChoice.customID && HexCode.text(hex) == shownHex
    }

    private func remove(_ hex: UInt32) {
        withAnimation { recentCodes = RecentHexCodes.removing(hex, from: recentCodes) }
    }

    private func recentDot(_ hex: UInt32) -> some View {
        Circle()
            .fill(Color(uiColor: UIColor(hex: hex)))
            // Keeps white and black visible on the card.
            .overlay(Circle().strokeBorder(Color(.systemGray), lineWidth: 0.5))
            .frame(width: 28, height: 28)
            .overlay {
                if isShown(hex) {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(AccentContrast.ratio(0xFFFFFF, hex) >= 3 ? .white : .black)
                }
            }
            .frame(width: 42, height: 44)
            .contentShape(Rectangle())
    }

    private var swatches: some View {
        HStack(spacing: 0) {
            ForEach(options) { choice in
                Button {
                    choose(choice)
                } label: {
                    swatch(choice)
                }
                // Inside a list row, plain buttons keep one tap from pressing all of them.
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title)
                .accessibilityValue(isLocked(choice) ? "Premium" : "")
                .accessibilityAddTraits(choice.id == active.id ? .isSelected : [])
            }
        }
    }

    private static let rainbow = AngularGradient(
        colors: [.red, .purple, .blue, .cyan, .green, .yellow, .orange, .red],
        center: .center
    )

    private func swatch(_ choice: AccentChoice) -> some View {
        let isCustom = choice.id == AccentChoice.customID

        return Circle()
            .fill(isCustom ? AnyShapeStyle(Self.rainbow) : AnyShapeStyle(choice.fill))
            .frame(width: 28, height: 28)
            .overlay {
                // Once a custom color is in use, it sits in the middle of the rainbow, like the color wells in Apple's apps.
                if isCustom && choice.id == shown.id {
                    Circle().fill(choice.fill).padding(4)
                }
            }
            .overlay {
                if choice.id == active.id {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(choice.label)
                } else if isLocked(choice) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isCustom && choice.id != shown.id ? .white : choice.label)
                }
            }
            .overlay {
                Circle()
                    .strokeBorder(choice.link, lineWidth: 2)
                    .padding(-5)
                    .opacity(choice.id == shown.id ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
    }
}
