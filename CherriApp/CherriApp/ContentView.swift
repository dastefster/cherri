// ===================================
// Cherri App Main Screen
// v0.0.70 BUILD 2027-01-01 04:15
// Type Cherri code (saved between launches), insert actions and values at the cursor from the picker, compile it with the embedded compiler, or export it: sign via the custom signing server and open the share sheet to import into Shortcuts. Import pulls an existing shortcut in from an iCloud link (pasted, or shared to the app from the Shortcuts app) in the Import sheet, which also asks whether to turn it back into Cherri code or copy some of its actions (Copy Actions opens the action list, ActionGrabberView). The title bar shows the shortcut's icon, color and name (read from the code's '#define' lines); tapping it opens the editor for all three. Clearing the editor first saves the code to disk, and a restore button next to the trash can swaps it back in, even after the app is closed. A paste button beside it replaces the code with the text on the clipboard the same way (the old code goes to the restore slot first); its icon is purple only while the clipboard holds text. Restoring over typed code keeps that code as the new cleared copy, so a second tap swaps back. The Edit in Cherri Shortcuts action leaves code for the editor (PendingEdit), which loads through the same replace question as an import, after first closing anything open on top of the editor (Settings, the Guide, the Actions picker, the Import sheet), so the question can't end up hidden behind another screen. An import that contains actions Cherri Shortcuts doesn't support yet shows a notice naming the apps they come from (ThirdPartyActions), with an Open Actions button when they come from the Actions app and a Tell Support button that opens the report sheet with the action list filled in. After an update the What's New screen opens once as a sheet (WhatsNewReleases decides what and when); a hand-off from a Shortcuts action closes it first like any other screen, and a brand new install skips it because the Welcome screen just ran. The Report this error button opens the in-app report sheet (ReportSheet).
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit
import Cherri

// ===================================
// MAIN VIEW
// ===================================

struct ContentView: View {
    @Environment(\.accent) private var accent
    // The editor's code lives in a file in the app's private storage (see EditorStorage), so closing the app never loses work. These two read and write it, so the rest of this screen reads the same as before.
    @ObservedObject private var sourceStore = EditorSourceStore.shared
    private var source: String {
        get { sourceStore.text }
        nonmutating set { sourceStore.text = newValue }
    }
    // The code from the last Clear, kept on disk so Restore still works after the app closes. It is dropped as soon as new code is typed, so it can never be offered against work that came after it.
    private var clearedBackup: String {
        get { sourceStore.clearedBackup }
        nonmutating set { sourceStore.clearedBackup = newValue }
    }
    // Empty until something happens: the app and compiler versions already live in Settings > About, so a fresh launch shows no status line at all.
    @State private var status = ""
    @State private var failed = false
    @State private var showDetails = false
    @State private var copied = false
    @State private var working = false
    // True for the whole of a compile. working, which drives the spinner and the dimmed buttons, only turns on if a compile runs longer than a moment.
    @State private var compiling = false
    @State private var exportFile: ExportFile?
    @State private var showingActions = false
    @State private var editor = EditorController()
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showingWelcome = false
    @AppStorage(WhatsNew.lastSeenKey) private var lastSeenWhatsNew = ""
    @State private var showingWhatsNew = false
    @State private var whatsNewReleases: [WhatsNewRelease] = []
    @AppStorage(AISetupIntro.seenKey) private var hasSeenAISetup = false
    @State private var showingAISetup = false
    // Set when a hand-off closes What's New or the AI setup, so closing them doesn't bring up the next one on top of it.
    @State private var closedForHandOff = false
    @State private var showingGuide = false
    @State private var showingSettings = false
    @State private var showingClearConfirm = false
    @State private var showingRestoreConfirm = false
    // Whether the clipboard holds text right now. Asking this never triggers iOS's "Allow Paste" prompt; reading the text itself does.
    @State private var clipboardHasText = false
    @State private var showingImport = false
    @State private var showingStyle = false
    @State private var showingReport = false
    // An import waits here while the replace-your-code question is on screen.
    @State private var pendingImport: ShortcutImporter.Imported?
    @State private var showingImportReplaceConfirm = false
    // A link the Share extension handed over; the Import sheet downloads it as soon as it opens.
    @State private var sharedLink: String?
    // The shortcut whose actions the person chose to copy, and whether that screen is up.
    @State private var grabSource: ShortcutImporter.Fetched?
    @State private var showingGrabber = false
    @State private var unsupportedImport: ShortcutImporter.Imported?
    @State private var showingUnsupportedNotice = false
    @State private var showingUnsupportedReport = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(ExportSettings.confirmKey) private var confirmBeforeExport = false
    // Read through AppStorage (not LocalSigner.usesMac) so the screen updates the moment the signing mode changes in Settings.
    @AppStorage(LocalSigner.modeKey) private var signingMode = LocalSigner.serverMode
    @State private var confirmingExport = false
    @AppStorage(ExportSettings.tipKey) private var showShareTip = false
    // The tip always shows once, on the very first export, even with the Show Export Tip setting off.
    @AppStorage(ExportSettings.tipSeenKey) private var hasSeenShareTip = false
    // The signed file waits here while the tip is on screen, then moves to exportFile to open the share sheet.
    @State private var pendingExport: ExportFile?
    @State private var showingShareTip = false
    @AppStorage(EditorSettings.fontKey) private var fontID = EditorSettings.systemFontID
    @AppStorage(EditorSettings.sizeKey) private var fontSize = EditorSettings.defaultSize
    @AppStorage(EditorSettings.lightKey) private var lightThemeID = EditorSettings.defaultLightThemeID
    @AppStorage(EditorSettings.darkKey) private var darkThemeID = EditorSettings.defaultDarkThemeID
    @AppStorage(PremiumStore.unlockedKey) private var isPremium = false
    @AppStorage(EditorOptions.key) private var savedOptions = ""
    // Only watched, so editing a custom theme recolors the editor.
    @AppStorage(CustomThemes.key) private var savedThemes = ""
    @AppStorage(FontLibrary.arrivalKey) private var fontArrivals = 0
    @Environment(\.colorScheme) private var colorScheme

    // ===================================
    // BODY
    // ===================================

    // The welcome screen replaces the whole view on first launch. Presenting it as a cover from onAppear flashed the editor for a frame first.
    var body: some View {
        Group {
            if hasSeenWelcome {
                mainView
                    // A link shared from the Shortcuts app is waiting in the shared App Group. Each of these can be the first to see it, and takePendingLink clears it, so it only imports once.
                    .onOpenURL { url in
                        if url.scheme == SharedImport.scheme { importSharedLink() }
                    }
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active {
                            importSharedLink()
                            importPendingEdit()
                        }
                    }
                    .onAppear {
                        // First, so a hand-off that arrives with the launch can close it again through returnToEditor.
                        checkWhatsNew()
                        if !showingWhatsNew { checkAISetup() }
                        importSharedLink()
                        importPendingEdit()
                    }
                    // The Edit in Cherri action can finish after the app is already active, and nothing else would tell it to look.
                    .onReceive(NotificationCenter.default.publisher(for: PendingEdit.savedNotification)) { _ in
                        importPendingEdit()
                    }
                    .sheet(isPresented: $showingWhatsNew, onDismiss: {
                        if !takeHandOff() { checkAISetup() }
                    }) {
                        WhatsNewSheet(releases: whatsNewReleases) { showingWhatsNew = false }
                    }
                    .sheet(isPresented: $showingAISetup, onDismiss: {
                        // Cut short by a hand-off, it comes back on the next launch.
                        if !takeHandOff() { hasSeenAISetup = true }
                    }) {
                        AISetupSheet { showingAISetup = false }
                    }
            } else {
                // A fresh install has just read everything, so the current version counts as already seen.
                WelcomeView {
                    lastSeenWhatsNew = WhatsNew.currentVersion
                    hasSeenWelcome = true
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: hasSeenWelcome)
    }

    // ===================================
    // MAIN VIEW
    // ===================================

    private var mainView: some View {
        NavigationStack {
            mainContent
                .navigationTitle("Cherri Shortcuts")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // Replaces the plain title with the shortcut's own icon and name, like the Shortcuts editor. The navigationTitle above stays so pushed screens keep a sensible back label.
                    ToolbarItem(placement: .principal) {
                        Button {
                            editor.textView?.resignFirstResponder()
                            showingStyle = true
                        } label: {
                            ShortcutHeaderLabel(style: ShortcutStyleEditor.parse(source))
                        }
                        .buttonStyle(.plain)
                    }
                    // Two icons on each side. With one on the left and three on the right the title no longer fits centered, so iOS pushes it to the left edge.
                    ToolbarItem(placement: .topBarLeading) {
                        HStack(spacing: 16) {
                            Button(action: {
                                editor.textView?.resignFirstResponder()
                                showingSettings = true
                            }) {
                                Image(systemName: "gearshape")
                            }
                            // VoiceOver would read the symbol names, "Gear Shape" and "Question Mark In A Circle".
                            .accessibilityLabel("Settings")

                            Button(action: {
                                editor.textView?.resignFirstResponder()
                                showingGuide = true
                            }) {
                                Image(systemName: "questionmark.circle")
                            }
                            .accessibilityLabel("Guide")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 16) {
                            // Left of the trash so the trash never moves when this appears. Counterclockwise, not the undo arrow, so it isn't mistaken for the undo bar above the keyboard.
                            if !clearedBackup.isEmpty {
                                Button(action: {
                                    editor.textView?.resignFirstResponder()
                                    restoreClearedCode()
                                }) {
                                    Image(systemName: "arrow.counterclockwise")
                                }
                                .accessibilityLabel("Restore cleared code")
                            }

                            // Our own button instead of Apple's PasteButton, whose look can't be styled (it dimmed and grew a box after a paste). Reading the clipboard on tap can show iOS's "Allow Paste" prompt; that's the price of controlling the look. Right of Restore so the trash never moves.
                            Button(action: pasteFromClipboard) {
                                Image(systemName: "doc.on.clipboard")
                                    .foregroundStyle(clipboardHasText ? accent.link : Color.secondary)
                            }
                            .disabled(!clipboardHasText)
                            .accessibilityLabel("Replace code with clipboard")
                            .onAppear { refreshClipboardState() }
                            .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in refreshClipboardState() }
                            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refreshClipboardState() }

                            Button(action: {
                                editor.textView?.resignFirstResponder()
                                showingClearConfirm = true
                            }) {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }
                // Pushed, not a sheet: a sheet and a fullScreenCover on the same view conflict and the sheet never opened.
                .navigationDestination(isPresented: $showingGuide) {
                    GuideView(onShowWelcome: { showingWelcome = true })
                }
                .navigationDestination(isPresented: $showingSettings) {
                    SettingsView(onShowWelcome: { showingWelcome = true })
                }
        }
        .fullScreenCover(isPresented: $showingWelcome) {
            WelcomeView { showingWelcome = false }
        }
    }

    // ===================================
    // MAIN CONTENT
    // ===================================

    private var editorStyle: EditorStyle {
        _ = (savedThemes, fontArrivals)
        return EditorSettings.style(fontID: fontID, size: fontSize, lightID: lightThemeID, darkID: darkThemeID, dark: colorScheme == .dark, premium: isPremium, savedOptions: savedOptions)
    }

    private var mainContent: some View {
        VStack(spacing: 12) {
            CodeEditor(text: $sourceStore.text, controller: editor, style: editorStyle, onCopyAsActions: copyAsActions)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                // Only Compile takes the accent color. The other three are neutral so nothing but the primary action competes for attention.
                Button(action: {
                    // Drop the keyboard first so the first tap opens the picker instead of fighting the text view for focus.
                    editor.textView?.resignFirstResponder()
                    showingActions = true
                }) {
                    Text("Actions")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.primary)

                Button(action: compile) {
                    Text("Compile")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                }
                .accentButton()

                Button(action: {
                    if confirmBeforeExport { confirmingExport = true } else { exportToShortcuts() }
                }) {
                    Text("Export")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.primary)

                Button(action: {
                    editor.textView?.resignFirstResponder()
                    showingImport = true
                }) {
                    Text("Import")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
            }
            .disabled(working)
            .allowsHitTesting(!compiling)
            .sheet(isPresented: $showingImport, onDismiss: { sharedLink = nil }) {
                // The id restarts the sheet if a different link is shared while it is open.
                ImportView(initialLink: sharedLink, onImported: handleImported, onCopyActions: handleCopyActions)
                    .id(sharedLink ?? "")
            }
            .sheet(isPresented: $showingGrabber) {
                if let grabSource {
                    ActionGrabberView(fetched: grabSource)
                }
            }
            .sheet(isPresented: $showingReport) {
                ReportSheet(context: ReportContext(error: status))
            }
            .sheet(isPresented: $showingUnsupportedReport) {
                ReportSheet(context: unsupportedReportContext)
            }
            .sheet(isPresented: $showingStyle) {
                ShortcutStyleSheet(style: ShortcutStyleEditor.parse(source), onApply: applyStyle)
            }
            .sheet(isPresented: $showingActions) {
                ActionPickerView(
                    source: source,
                    codeAbove: editor.codeAboveInsertion,
                    onInsert: { editor.insertStatement($0) },
                    onInsertValue: { editor.insertInline($0) },
                    onInsertTrigger: { line in
                        editor.insertTrigger(line)
                        status = "Added \(line) to the top of your code."
                    },
                    onStyle: applyStyle
                )
            }

            // Only for the signing server: with My Mac the person set that route up on purpose and the shortcut never leaves their own machines, so the line is just noise. It stays for the server because it is the one on-screen notice that Export sends the shortcut off the device.
            if signingMode != LocalSigner.macMode {
                Text("Export sends your shortcut to \(LocalSigner.destination) to be signed.")
                    .font(.caption)
                    .foregroundStyle(Color.helperText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            statusArea
        }
        .padding()
        // The buttons and the empty space around the editor are not a scroll view, so a swipe down there needs its own handler. Drags that start inside the editor are skipped: the editor has its own swipe, and dragging a selection handle straight down looks the same as a swipe, which dropped the keyboard and wiped the selection.
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .global)
                .onEnded { value in
                    if let textView = editor.textView, textView.window != nil {
                        let editorFrame = textView.convert(textView.bounds, to: nil)
                        if editorFrame.contains(value.startLocation) { return }
                    }

                    if value.translation.height > 60 && abs(value.translation.width) < value.translation.height {
                        editor.textView?.resignFirstResponder()
                    }
                }
        )
        .sheet(item: $exportFile) { file in
            ShareSheet(url: file.url)
        }
        .alert("Export Shortcut?", isPresented: $confirmingExport) {
            Button("Export") { exportToShortcuts() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your shortcut will be sent to \(LocalSigner.destination) to be signed. You can turn this prompt off in Settings.")
        }
        .alert("Add It to Shortcuts", isPresented: $showingShareTip) {
            Button("Continue") {
                let file = pendingExport
                pendingExport = nil
                // Presenting a sheet in the same moment an alert is dismissing can be dropped, so give the alert a beat to leave.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { exportFile = file }
            }
        } message: {
            Text("Your shortcut is signed. On the next screen, tap Shortcuts in the row of apps (swipe the row if you don't see it), then tap Add Shortcut.")
        }
        .alert("Replace Your Code?", isPresented: $showingImportReplaceConfirm) {
            Button("Replace", role: .destructive) {
                if let imported = pendingImport { applyImport(imported) }
                pendingImport = nil
            }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            Text("Importing \"\(pendingImport?.name ?? "this shortcut")\" will replace everything in the editor.")
        }
        .alert(unsupportedNotice.title, isPresented: $showingUnsupportedNotice) {
            if unsupportedNotice.offersOpenActions {
                Button("Open Actions") { openActionsApp() }
            }
            Button("Tell Support") {
                // A sheet presented in the same moment the alert closes can be dropped, which would leave this button doing nothing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showingUnsupportedReport = true }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(unsupportedNotice.message)
        }
        .alert("Restore Cleared Code?", isPresented: $showingRestoreConfirm) {
            Button("Restore") { swapInClearedCode() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This swaps the code in the editor with the code you last cleared. What's in the editor now is kept, so tapping restore again swaps back.")
        }
        .alert("Clear Editor?", isPresented: $showingClearConfirm) {
            Button("Clear", role: .destructive) {
                // Saved before the editor is emptied, and only when there is something to save, so clearing an already empty editor never wipes the backup.
                if !source.isEmpty { clearedBackup = source }
                source = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the editor. The code is kept, and the restore button next to the trash can brings it back. Only your most recent clear is kept.")
        }
    }

    // ===================================
    // STATUS AREA
    // ===================================

    // The compiler prints warnings (with long doc blocks) before the real error, so the useful line is the last "Error:" line.
    private var headline: String {
        let lines = status.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let errorLine = lines.last(where: { $0.hasPrefix("Error:") }) ?? lines.last ?? status

        // Errors that print the action's doc block put the "(line:col)" after the block, on the last line, so without this the headline loses where the problem is.
        let location = #"\(\d+:\d+\)$"#
        if errorLine.range(of: location, options: .regularExpression) == nil,
           let last = lines.last,
           let found = last.range(of: location, options: .regularExpression) {
            return "\(errorLine) \(last[found])"
        }
        return errorLine
    }

    private var hasDetails: Bool {
        status.contains("\n")
    }

    // Every control here is at least 44pt tall: the strip sits tight between the editor and the keyboard, and the old footnote-sized text links were hard to hit.
    private var copyButton: some View {
        Button(copied ? "Copied" : "Copy full message") {
            UIPasteboard.general.string = status
            copied = true
        }
        .font(.subheadline)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var detailsButton: some View {
        Button {
            showDetails.toggle()
        } label: {
            HStack(spacing: 4) {
                Text(showDetails ? "Hide details" : "Show details")
                Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
            }
        }
        .font(.subheadline)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // Opens the in-app report sheet with the full error text, so what gets reported is the whole message and not just the headline.
    private var reportButton: some View {
        Button { showingReport = true } label: {
            Label("Report this error", systemImage: "flag.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent.link)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(accent.link.opacity(0.15)))
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var statusArea: some View {
        if failed {
            VStack(alignment: .leading, spacing: 8) {
                Text(headline)
                    // System red is too pale on white for small text (about 3.6:1), so errors use the darker Cherri red, which also keeps red meaning one thing in the app.
                    .font(.system(.footnote, design: .monospaced).weight(.medium))
                    .foregroundStyle(Color("CherriRed"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)

                // One row when it fits; on narrow phones or big text sizes Details drops under Copy, so nothing clips.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        copyButton
                        if hasDetails { detailsButton }
                        Spacer(minLength: 8)
                        reportButton
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            copyButton
                            Spacer(minLength: 8)
                            reportButton
                        }
                        if hasDetails { detailsButton }
                    }
                }
                // Neutral so the red error line stays the only red thing here and these still read as buttons.
                .tint(.primary)

                if showDetails {
                    FittingScrollView(maxHeight: 140) {
                        Text(status)
                            .font(.system(.footnote, design: .monospaced).weight(.medium))
                            .foregroundStyle(Color("CherriRed").opacity(0.85))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
            }
        } else if !status.isEmpty {
            // The spinner shows for the whole compile, sign or import, so a quick failure still reads as "it tried" and a 4 to 5 second sign doesn't look frozen.
            HStack(alignment: .top, spacing: 8) {
                if working {
                    ProgressView()
                        .controlSize(.small)
                }
                FittingScrollView(maxHeight: 140) {
                    Text(status)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(Color.helperText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
        }
    }

    // ===================================
    // COMPILE
    // ===================================

    // The compiler is a Go library that can take a moment on big files, so it runs off the main thread.
    private func compile() {
        let code = source.trimmingCharacters(in: .whitespacesAndNewlines)
        compiling = true
        let started = Date()
        DiagnosticLog.log("compile", "Started (\(code.split(separator: "\n", omittingEmptySubsequences: false).count) lines)")

        // Most compiles take a few milliseconds. Switching the banner to "Compiling…" and dimming the buttons for that long, then switching everything back, made the Compile button jump and the purple controls flicker, so the busy look only appears if the compile is still running after a quarter second.
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard compiling else { return }
            working = true
            failed = false
            showDetails = false
            copied = false
            status = "Compiling…"
        }

        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> (text: String, failed: Bool) in
                var error: NSError?
                if let data = CherriCompile(code, "Shortcut", &error) {
                    return ("Compiled OK: \(data.count) bytes of Shortcut plist.", false)
                }
                return (error?.localizedDescription ?? "Unknown error", true)
            }.value

            let seconds = Date().timeIntervalSince(started).formatted(.number.precision(.fractionLength(2)))
            if outcome.failed {
                DiagnosticLog.log("compile", "Failed in \(seconds) s: \(outcome.text)", level: .error)
            } else {
                DiagnosticLog.log("compile", "\(outcome.text) (\(seconds) s)", level: .success)
            }

            showDetails = false
            copied = false
            status = outcome.text
            failed = outcome.failed
            working = false
            compiling = false
        }
    }

    // ===================================
    // COPY AS ACTIONS
    // ===================================

    // Turns the selected lines into real Shortcuts actions on the clipboard. The compile runs off the main thread like Compile does, and the clipboard write comes back on it.
    private func copyAsActions(_ range: NSRange) {
        let code = source
        working = true
        failed = false
        showDetails = false
        copied = false
        status = "Copying actions…"

        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> Result<SelectionActions, SelectionError> in
                do {
                    let result = try SelectionExtractor.extract(source: code, selection: range) { chunk in
                        var error: NSError?
                        guard let data = CherriCompile(chunk, "Shortcut", &error) else {
                            throw CompileFailure(text: error?.localizedDescription ?? "Unknown error")
                        }

                        return data
                    }

                    return .success(result)
                } catch let error as SelectionError {
                    return .failure(error)
                } catch {
                    return .failure(.compile(error.localizedDescription))
                }
            }.value

            working = false

            switch outcome {
            case .failure(let error):
                DiagnosticLog.log("actions", "Copy as actions failed: \(error.message)", level: .error)
                status = error.message
                failed = true
            case .success(let result):
                guard let count = ActionClipboard.copy(result.actions) else {
                    status = "Couldn't put those actions on the clipboard."
                    failed = true
                    return
                }

                DiagnosticLog.log("actions", "Copied \(count) action\(count == 1 ? "" : "s") to the clipboard", level: .success)
                var message = "Copied \(count) action\(count == 1 ? "" : "s")."
                if !result.included.isEmpty {
                    // Said out loud, because the paste will contain lines the person didn't select.
                    message += " Included from above because your selection uses them: " + result.included.joined(separator: "; ") + "."
                }
                message += " In Shortcuts, tap an action's icon, then Paste Above or Below."
                status = message
            }
        }
    }

    // ===================================
    // IMPORT
    // ===================================

    // The person chose Copy Actions in the Import sheet. The list of actions opens once that sheet has left, since a sheet presented while another is still leaving can be dropped.
    private func handleCopyActions(_ fetched: ShortcutImporter.Fetched) {
        showingImport = false
        grabSource = fetched
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingGrabber = true }
    }

    // Empty or untouched starter code is safe to overwrite; anything else gets a question first, since the editor has no undo for a swap.
    private func handleImported(_ imported: ShortcutImporter.Imported) {
        showingImport = false

        let current = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if current.isEmpty || current == StarterCode.text.trimmingCharacters(in: .whitespacesAndNewlines) {
            applyImport(imported)
            return
        }

        pendingImport = imported
        // Presenting an alert while the sheet is still leaving can drop it, so give the sheet a beat to go.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showingImportReplaceConfirm = true }
    }

    // A shortcut shared from the Shortcuts app opens the same Import sheet as a pasted link, with the link filled in and the download already running. The sheet owns everything from there: retries while iCloud publishes the link, errors, and the choice of code or copy actions.
    private func importSharedLink() {
        guard let link = SharedImport.takePendingLink() else { return }
        sharedLink = link

        // Already open: the sheet's id changes with the link, so it restarts on the new one by itself.
        guard !showingImport else { return }

        // From Settings, the Guide or another sheet a sheet presented from here is hidden behind that screen, so come back to the editor first.
        returnToEditor { showingImport = true }
    }

    // Code that the Edit in Cherri action left for the editor goes through the same replace question as an import, so typed work is never swapped out without asking.
    private func importPendingEdit() {
        guard let code = PendingEdit.take() else { return }
        let imported = ShortcutImporter.Imported(
            name: Self.shortcutName(from: code),
            code: code,
            unsupportedActions: ShortcutImporter.rawActionIdentifiers(in: code),
            link: ""
        )
        returnToEditor { handleImported(imported) }
    }

    // ===================================
    // WHAT'S NEW
    // ===================================

    // Opens the What's New sheet once per update. The version is recorded right away, so a version with no notes (or a sheet swiped away) never comes back on the next launch.
    private func checkWhatsNew() {
        let current = WhatsNew.currentVersion
        guard !current.isEmpty, lastSeenWhatsNew != current else { return }

        let unseen = WhatsNew.unseen(since: lastSeenWhatsNew)
        lastSeenWhatsNew = current

        guard !unseen.isEmpty else { return }
        whatsNewReleases = unseen
        showingWhatsNew = true
    }

    // The AI slideshow, once, in the version that introduced it.
    private func checkAISetup() {
        guard AISetupIntro.isDue(seen: hasSeenAISetup) else { return }
        showingAISetup = true
    }

    private func takeHandOff() -> Bool {
        defer { closedForHandOff = false }
        return closedForHandOff
    }

    // ===================================
    // RETURN TO EDITOR
    // ===================================

    // True while anything is open on top of the editor.
    private var isAwayFromEditor: Bool {
        showingSettings || showingGuide || showingActions || showingStyle
            || showingImport || showingGrabber || showingWelcome || showingWhatsNew || showingAISetup || exportFile != nil
    }

    // A hand-off from a Shortcuts action can arrive while the person is in Settings, the Guide or a sheet. The replace question belongs to the editor, and an alert whose screen is covered never shows, so everything on top is closed first and the work waits for it to leave.
    private func returnToEditor(then work: @escaping () -> Void) {
        guard isAwayFromEditor else {
            work()
            return
        }

        editor.textView?.resignFirstResponder()
        closedForHandOff = showingWhatsNew || showingAISetup
        showingSettings = false
        showingGuide = false
        showingActions = false
        showingStyle = false
        showingImport = false
        showingGrabber = false
        showingWelcome = false
        showingWhatsNew = false
        showingAISetup = false
        exportFile = nil

        // Pushed screens and sheets take about half a second to leave, and an alert presented while they are leaving can be dropped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { work() }
    }

    private func applyImport(_ imported: ShortcutImporter.Imported) {
        source = imported.code
        failed = false
        showDetails = false
        copied = false
        let lines = imported.code.split(separator: "\n", omittingEmptySubsequences: false).count
        status = "Imported \"\(imported.name)\" (\(lines) lines). Tap Compile to check it."
        DiagnosticLog.log("import", "Imported as code: \(lines) lines", level: .success)

        guard !imported.unsupportedActions.isEmpty else { return }
        let count = imported.unsupportedActions.count
        DiagnosticLog.log("import", "\(count) unsupported action\(count == 1 ? "" : "s") kept as rawAction: \(imported.unsupportedActions.joined(separator: ", "))", level: .warning)
        status += " \(count) unsupported action\(count == 1 ? "" : "s") kept as rawAction."
        unsupportedImport = imported
        // The import sheet or the replace alert may still be leaving, and an alert presented over them can be dropped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingUnsupportedNotice = true }
    }

    // ===================================
    // UNSUPPORTED ACTIONS NOTICE
    // ===================================

    // What the report sheet starts with: the identifiers and the shortcut's link. The link is empty for code from Edit in Cherri, and the sheet shows both before anything is sent. The shortcut's name is left out on purpose.
    private var unsupportedReportContext: ReportContext {
        let identifiers = unsupportedImport?.unsupportedActions.joined(separator: ", ") ?? ""
        return ReportContext(
            error: "Unsupported actions on import: \(identifiers)",
            link: unsupportedImport?.link ?? ""
        )
    }

    private var unsupportedNotice: UnsupportedActionNotice {
        UnsupportedActionNotice.make(
            shortcutName: unsupportedImport?.name ?? "",
            identifiers: unsupportedImport?.unsupportedActions ?? []
        )
    }

    // iOS reports back when nothing on this phone can open the link, which is the only sign the app isn't installed. Then the App Store page opens instead.
    private func openActionsApp() {
        UIApplication.shared.open(UnsupportedActionNotice.actionsURL) { opened in
            guard !opened else { return }
            UIApplication.shared.open(UnsupportedActionNotice.actionsStoreURL)
        }
    }

    // ===================================
    // STYLE
    // ===================================

    // An empty editor restores straight away. Code that's there gets a question first, since it's about to be swapped out.
    private func restoreClearedCode() {
        if source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            swapInClearedCode()
        } else {
            showingRestoreConfirm = true
        }
    }

    private func refreshClipboardState() {
        clipboardHasText = UIPasteboard.general.hasStrings
    }

    // The read happens here, on the tap, so iOS can ask "Allow Paste" at the moment the user expects it.
    private func pasteFromClipboard() {
        guard let pasted = UIPasteboard.general.string else {
            refreshClipboardState()
            return
        }
        replaceWithClipboard(pasted)
    }

    // Same safety net as Clear: the code being replaced is saved to the restore slot first, so one tap on Restore brings it back. Text that isn't code isn't judged here; the compile error says so.
    private func replaceWithClipboard(_ pasted: String) {
        // Nothing to paste: leave the editor alone rather than wipe it for no reason.
        guard !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        editor.textView?.resignFirstResponder()
        // Only when there is something to save, so replacing an empty editor never wipes the backup.
        if !source.isEmpty { clearedBackup = source }
        source = pasted
        // Written now, like Restore, so a quit right after can't lose the pasted code.
        sourceStore.flush()
    }

    // A swap, not an overwrite: whatever was in the editor becomes the cleared copy, so nothing is ever lost and a second tap undoes the first.
    private func swapInClearedCode() {
        let restored = clearedBackup
        let replaced = source
        guard !restored.isEmpty else { return }
        source = restored
        // The restored code is written before the cleared copy changes, so a quit in between can't lose either one.
        sourceStore.flush()
        clearedBackup = replaced
    }

    // Writes the chosen name, color and icon back into the code's '#define' lines. The editor picks up the changed source on its own.
    private func applyStyle(_ style: ShortcutStyle) {
        source = ShortcutStyleEditor.apply(style, to: source)
    }

    // ===================================
    // EXPORT TO SHORTCUTS
    // ===================================

    // Reads "#define name My Shortcut" from the source so the exported shortcut and its signing request carry the user's chosen name; falls back to "Shortcut".
    private static func shortcutName(from code: String) -> String {
        let fallback = "Shortcut"
        guard let regex = try? NSRegularExpression(pattern: #"^[ \t]*#define[ \t]+name[ \t]+(.+?)[ \t]*$"#, options: [.anchorsMatchLines]),
              let match = regex.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)),
              let range = Range(match.range(at: 1), in: code) else { return fallback }
        // File-name-hostile characters would break the temp file path.
        let cleaned = String(code[range])
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? fallback : String(cleaned.prefix(80))
    }

    // Compile, sign with the custom signing server, write a .shortcut file, then show the share sheet where "Shortcuts" imports it.
    private func exportToShortcuts() {
        let code = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = Self.shortcutName(from: code)
        working = true
        failed = false
        showDetails = false
        copied = false
        status = "Compiling…"
        let started = Date()
        DiagnosticLog.log("export", "Started (\(code.split(separator: "\n", omittingEmptySubsequences: false).count) lines)")

        Task {
            // Where it got to, so a failure is logged under the right heading. Signing logs its own failures.
            var stage = "compile"
            do {
                let plist = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                    var error: NSError?
                    guard let data = CherriCompile(code, "Shortcut", &error) else {
                        throw error ?? NSError(domain: "CherriApp", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unknown error"])
                    }
                    if EmptyShortcutCheck.actionCount(inPlist: data) == 0 {
                        throw NSError(domain: "CherriApp", code: 2, userInfo: [NSLocalizedDescriptionKey: EmptyShortcutCheck.message(for: code)])
                    }
                    return data
                }.value

                DiagnosticLog.log("compile", "OK for export: \(plist.count) bytes", level: .success)
                stage = "sign"
                status = "Signing your shortcut…"
                let signed = try await ShortcutSigner.sign(plist: plist, name: name, compilerVersion: CherriCompilerVersion(), onRetry: { status = $0 })

                let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).shortcut")
                stage = "file"
                try signed.write(to: url, options: .atomic)
                DiagnosticLog.log("export", "Done in \(Date().timeIntervalSince(started).formatted(.number.precision(.fractionLength(1)))) s, \(signed.count) bytes, share sheet next", level: .success)

                status = "Signed OK: \(signed.count) bytes. Tap Shortcuts in the share sheet to import."
                if EmptyShortcutCheck.triggerCount(inPlist: plist) > 0 {
                    status += "\n" + EmptyShortcutCheck.triggerNotice
                }
                let file = ExportFile(url: url)
                if showShareTip || !hasSeenShareTip {
                    hasSeenShareTip = true
                    pendingExport = file
                    showingShareTip = true
                } else {
                    exportFile = file
                }
            } catch {
                switch stage {
                case "compile": DiagnosticLog.log("compile", "Failed during export: \(error.localizedDescription)", level: .error)
                case "file": DiagnosticLog.log("export", "Couldn't save the signed file: \(error.localizedDescription)", level: .error)
                default: break
                }
                status = error.localizedDescription
                failed = true
            }
            working = false
        }
    }
}

// ===================================
// FITTING SCROLL VIEW
// ===================================

// A plain ScrollView takes all the height it is offered, so a one-line status still held back a 140pt blank band that the editor could have used. This one is only as tall as its content, up to maxHeight, and scrolls past that.
private struct FittingScrollView<Content: View>: View {
    let maxHeight: CGFloat
    let content: Content
    @State private var contentHeight: CGFloat = 0

    init(maxHeight: CGFloat, @ViewBuilder content: () -> Content) {
        self.maxHeight = maxHeight
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .frame(height: min(contentHeight, maxHeight))
    }
}

// ===================================
// PREVIEW
// ===================================

#Preview {
    ContentView()
}


