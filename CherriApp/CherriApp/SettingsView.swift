// ===================================
// Settings
// v0.0.36 BUILD 2027-01-01 06:29
// Grouped settings list with colored icon tiles: Editor (Appearance and the Premium editor settings), App Icon, Export (ask before exporting, and where to sign), Import (keep recent shortcuts), Shortcut Actions (the Shortcut Log), Your code (reset), Help (Guide, Documentation, Online Documentation, Report an Issue, Contact, Diagnostic Log), About (an About screen, What's New, compiler version, licenses, privacy policy, a Rate row that opens the App Store review page) and a debug-only Developer section (Reset First Run, Reset What's New, Copy Test Actions for the clipboard spike). App Icon opens a grid picker (see AppIconView).
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import Cherri

// ===================================
// SHARED SETTINGS VALUES
// ===================================

// The code the editor starts with, and what "Reset Editor" goes back to.
enum StarterCode {
    static let text = "alert(\"Hello from Cherri\")\n"
}

// The App Store listing, used by the Rate row. The numeric ID is in the listing's URL after /id; the row stays hidden if it is ever left empty.
enum AppStoreInfo {
    static let appID = "6823830776"

    static var reviewURL: URL? {
        guard !appID.isEmpty else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(appID)?action=write-review")
    }
}

enum ExportSettings {
    static let confirmKey = "confirmBeforeExport"
    static let tipKey = "showShareTip"
    static let tipSeenKey = "hasSeenShareTip"
}

// ===================================
// ICON TILE
// ===================================

// The small colored rounded square used beside each settings row.
struct SettingsIcon: View {
    let symbol: String
    let color: Color
    // Thin symbols like plus.forwardslash.minus need more weight than the settings rows use to stay legible on a colored tile.
    var weight: Font.Weight = .semibold
    var symbolColor: Color = .white
    // A wide symbol like the envelope needs to be smaller than the rest to keep a margin from the tile's edges.
    var size: CGFloat = 15

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: weight))
            .foregroundStyle(symbolColor)
            .frame(width: 29, height: 29)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

// A row label with its icon tile.
struct SettingsLabel: View {
    let title: String
    let symbol: String
    let color: Color
    var size: CGFloat = 15

    var body: some View {
        Label {
            Text(title)
        } icon: {
            SettingsIcon(symbol: symbol, color: color, size: size)
        }
    }
}

// ===================================
// SETTINGS VIEW
// ===================================

struct SettingsView: View {
    @Environment(\.accent) private var accent
    let onShowWelcome: () -> Void

    @AppStorage(ExportSettings.confirmKey) private var confirmBeforeExport = false
    @AppStorage(ExportSettings.tipKey) private var showShareTip = false
    @AppStorage(RecentShortcutsStore.enabledKey) private var keepRecent = true
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = true
    @AppStorage(WhatsNew.lastSeenKey) private var lastSeenWhatsNew = ""
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @AppStorage(LocalSigner.modeKey) private var signingMode = LocalSigner.serverMode
    @Environment(\.openURL) private var openURL
    @State private var confirmingReset = false
    // The report sheet opens from here, from the Help section.
    @State private var showingReport = false
    // Debug only in practice: Reset What's New opens the sheet from here, because a sheet presented from the main screen would sit behind Settings.
    @State private var previewingWhatsNew = false
    @AppStorage(AISetupIntro.seenKey) private var hasSeenAISetup = false
    @State private var previewingAISetup = false
    #if DEBUG
    @State private var spikeCopiedCount: Int?
    #endif
    
    // Only used to show the current icon name on the row; the picker screen does the switching.
    @State private var activeIcon: String = UIApplication.shared.alternateIconName ?? "AppIcon"

    var body: some View {
        List {
            Section {
                NavigationLink {
                    PremiumView()
                } label: {
                    LabeledContent {
                        Text(isPremium ? "Unlocked" : "")
                    } label: {
                        SettingsLabel(title: "Cherri Premium", symbol: "crown.fill", color: PremiumStore.gold)
                    }
                }
            }

            Section("Editor") {
                NavigationLink {
                    AppearanceView()
                } label: {
                    SettingsLabel(title: "Appearance", symbol: "textformat.size", color: .indigo)
                }
                EditorSettingsRows()
            }
            
            Section {
                NavigationLink {
                    AppIconView()
                } label: {
                    LabeledContent {
                        Text(AppIconOption.title(for: activeIcon))
                    } label: {
                        SettingsLabel(title: "App Icon", symbol: "app.dashed", color: .purple)
                    }
                }
            }

            Section {
                Toggle(isOn: $confirmBeforeExport) {
                    SettingsLabel(title: "Ask Before Exporting", symbol: "paperplane.fill", color: .blue)
                }

                Toggle(isOn: $showShareTip) {
                    SettingsLabel(title: "Show Export Tip", symbol: "lightbulb.fill", color: .orange)
                }

                NavigationLink {
                    LocalSignerView()
                } label: {
                    LabeledContent {
                        Text(signingMode == LocalSigner.macMode ? "My Mac" : "Cherri Server")
                    } label: {
                        SettingsLabel(title: "Signing", symbol: "signature", color: .teal)
                    }
                }
            } header: {
                Text("Export")
            } footer: {
                Text("Export sends your shortcut to \(LocalSigner.destination) to be signed. Compile stays on your device. The export tip reminds you to tap Shortcuts in the share sheet.")
                    .foregroundStyle(Color.helperText)
            }

            Section {
                Toggle(isOn: $keepRecent) {
                    SettingsLabel(title: "Keep Recent Shortcuts", symbol: "clock.arrow.circlepath", color: .orange)
                }
            } header: {
                Text("Import")
            } footer: {
                Text("Keeps the last 10 shortcuts you downloaded on this device, so you can use one again without downloading it twice. They aren't backed up or sent anywhere. Turning this off deletes them.")
                    .foregroundStyle(Color.helperText)
            }

            Section {
                NavigationLink {
                    IntentLogView()
                } label: {
                    SettingsLabel(title: "Shortcut Log", symbol: "list.bullet.rectangle.fill", color: .teal)
                }
            } header: {
                Text("Shortcut Actions")
            } footer: {
                Text("Lines written by the Log Step and Log If actions in your shortcuts. Stored only on this device.")
                    .foregroundStyle(Color.helperText)
            }

            Section("Your Code") {
                Button(role: .destructive, action: { confirmingReset = true }) {
                    SettingsLabel(title: "Reset Editor to Starter Code", symbol: "arrow.counterclockwise", color: .red)
                }
            }

            Section("Help") {
                NavigationLink {
                    GuideView(onShowWelcome: onShowWelcome)
                } label: {
                    SettingsLabel(title: "Guide", symbol: "book.fill", color: .teal)
                }
                NavigationLink {
                    DocumentationView()
                } label: {
                    SettingsLabel(title: "Documentation", symbol: "text.book.closed.fill", color: .gray)
                }
                // Buttons rather than Links, so the title keeps the normal text color instead of turning link blue.
                Button(action: { openURL(URL(string: "https://cherri-shortcuts.pages.dev")!) }) {
                    SettingsLabel(title: "Online Documentation", symbol: "network", color: .gray)
                }
                Button { showingReport = true } label: {
                    SettingsLabel(title: "Report an Issue", symbol: "flag.fill", color: .green)
                }
                Button(action: { openURL(Feedback.mailURL) }) {
                    SettingsLabel(title: "Contact", symbol: "envelope.fill", color: .blue, size: 13)
                }
                // The app's own record of what Compile, Export, signing and Import did. Read-only, and it never leaves the device unless a report is sent.
                NavigationLink {
                    DiagnosticLogView()
                } label: {
                    SettingsLabel(title: "Diagnostic Log", symbol: "waveform.path.ecg", color: .pink)
                }
            }

            Section("About") {
                NavigationLink {
                    AboutView()
                } label: {
                    SettingsLabel(title: "About", symbol: "info.circle.fill", color: .gray)
                }
                NavigationLink {
                    WhatsNewView(releases: WhatsNew.history)
                } label: {
                    SettingsLabel(title: "What's New", symbol: "sparkles", color: .orange)
                }
                // Opens the review sheet in the App Store app. Hidden if AppStoreInfo.appID is ever left empty.
                // The yellow is a touch deeper than the system yellow so the white star stands out.
                if let reviewURL = AppStoreInfo.reviewURL {
                    Link(destination: reviewURL) {
                        SettingsLabel(title: "Rate on the App Store", symbol: "star.fill", color: Color(red: 0.96, green: 0.74, blue: 0.0))
                    }
                    .tint(accent.link)
                }
                Link(destination: URL(string: "https://cherrilang.org")!) {
                    SettingsLabel(title: "Cherri Language", symbol: "globe", color: .blue)
                }
                .tint(accent.link)
                Link(destination: URL(string: "https://dastefster.github.io/cherricuts/privacy.html")!) {
                    SettingsLabel(title: "Privacy Policy", symbol: "hand.raised.fill", color: .blue)
                }
                .tint(accent.link)
                NavigationLink {
                    LicensesView()
                } label: {
                    SettingsLabel(title: "Licenses", symbol: "doc.text.fill", color: .gray)
                }
            }

            #if DEBUG
            Section("Developer") {
                Button(role: .destructive, action: {
                    hasSeenAISetup = false
                    hasSeenWelcome = false
                }) {
                    SettingsLabel(title: "Reset First Run", symbol: "wrench.and.screwdriver.fill", color: .gray)
                }
                // Forgets which version's notes were shown and opens the sheet right away, the way it opens after an update, with the AI setup after it.
                Button(role: .destructive, action: {
                    lastSeenWhatsNew = ""
                    hasSeenAISetup = false
                    previewingWhatsNew = true
                }) {
                    SettingsLabel(title: "Reset What's New", symbol: "sparkles", color: .gray)
                }
                // Clipboard spike: writes 3 linked actions so we can paste them into Shortcuts and see what survives.
                Button(action: { spikeCopiedCount = ClipboardSpike.copyTestActions() }) {
                    SettingsLabel(
                        title: spikeCopiedCount.map { "Copied \($0) actions" } ?? "Copy Test Actions",
                        symbol: "doc.on.clipboard.fill",
                        color: .orange
                    )
                }
            }
            #endif
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { activeIcon = UIApplication.shared.alternateIconName ?? "AppIcon" }
        .sheet(isPresented: $showingReport) {
            ReportSheet(context: ReportContext())
        }
        .sheet(isPresented: $previewingWhatsNew, onDismiss: {
            previewingAISetup = AISetupIntro.isDue(seen: hasSeenAISetup)
        }) {
            WhatsNewSheet(releases: WhatsNew.unseen(since: "")) { previewingWhatsNew = false }
        }
        .sheet(isPresented: $previewingAISetup, onDismiss: { hasSeenAISetup = true }) {
            AISetupSheet { previewingAISetup = false }
        }
        // Closing it counts as seen, exactly like the real thing, so the next launch stays quiet.
        .onChange(of: previewingWhatsNew) { _, showing in
            if !showing { lastSeenWhatsNew = WhatsNew.currentVersion }
        }
        .onChange(of: keepRecent) { _, isOn in
            if !isOn { RecentShortcutsStore.deleteEverything() }
        }
        .confirmationDialog("Reset the editor?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Reset Editor", role: .destructive) {
                EditorSourceStore.shared.text = StarterCode.text
                EditorSourceStore.shared.flush()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces everything in the editor with the starter code. It can't be undone.")
        }
    }
}

// ===================================
// SHARED TEXT COLOR
// ===================================

extension Color {
    // The system's secondary gray is about 3.5:1 on white, too faint for text people have to read. 60% of the text color is about 5.7:1 in light mode and still soft in dark mode. Used for helper text, captions and footers app-wide.
    static let helperText = Color.primary.opacity(0.6)
}

// ===================================
// LICENSES VIEW
// ===================================

struct LicensesView: View {
    @Environment(\.accent) private var accent
    var body: some View {
        List {
            Section("Cherri Shortcuts") {
                Text("Copyright © 2026–2027 Stefan Hottel. Cherri Shortcuts is open source, under the GNU General Public License, version 2. You can read, change and share its code under that license.")
                Link("Source code of Cherri Shortcuts", destination: URL(string: "https://github.com/dastefster/cherri/tree/report-sheet-public")!)
                .tint(accent.link)
            }

            Section {
                Text("Cherri Shortcuts includes the Cherri compiler, created by the Cherri developers (electrikmilk and contributors) and licensed under the GNU General Public License, version 2. Cherri Shortcuts uses a modified build that adds extra actions, and the source for it is available below.")
                Link("Cherri (original)", destination: URL(string: "https://github.com/electrikmilk/cherri")!)
                .tint(accent.link)
                Link("Cherri build used by Cherri Shortcuts", destination: URL(string: "https://github.com/dastefster/cherri/tree/scriptable-run-script")!)
                .tint(accent.link)
                Link("GNU GPL version 2", destination: URL(string: "https://www.gnu.org/licenses/old-licenses/gpl-2.0.html")!)
                .tint(accent.link)
            } header: {
                Text("Cherri")
            } footer: {
                Text("This program comes with ABSOLUTELY NO WARRANTY, to the extent permitted by law.")
                    .foregroundStyle(Color.helperText)
            }

            Section {
                NavigationLink("Open-Source Libraries") { ThirdPartyLicensesView() }
            } footer: {
                Text("Other open-source code that comes with the compiler.")
                    .foregroundStyle(Color.helperText)
            }

            Section("Independent app") {
                Text("Cherri Shortcuts is an independent app. It is not made or maintained by the Cherri developers, and neither is its signing server or Cherri Helper.")
            }

            Section("Signing") {
                Text("Shortcuts are signed by a custom signing server run by the app's developer, or, if you choose My Mac in the Signing settings, by Cherri Helper on your own Mac. Neither is run or maintained by the Cherri developers.")
            }

            Section {
                Text("Shortcuts is a trademark of Apple Inc. Cherri Shortcuts is an independent app and is not affiliated with or endorsed by Apple.")
            }
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}
