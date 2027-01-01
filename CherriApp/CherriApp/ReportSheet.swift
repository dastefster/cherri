// ===================================
// Report Sheet
// v0.0.7 BUILD 2027-01-01 00:34
// The screen behind "Report this error" and the log's "Report an Issue": a note box, an optional email and shortcut link, an Include my code switch that starts off, and a preview of exactly what would be sent. Send saves the report on the phone and sends it to the signing server (ReportUploader), and the sheet then shows the report's ID, or says it will send later when the phone is offline or the server is down; Send by email instead opens the share sheet with the same text. Nothing leaves the phone unless the person taps one of the two.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// CONTEXT
// ===================================

// What the screen that opened the sheet already knows. The error is the full compiler message, not just the headline.
struct ReportContext {
    var error: String?
    var note: String = ""
    var link: String = ""
}

// ===================================
// REPORT SHEET
// ===================================

struct ReportSheet: View {
    @Environment(\.accent) private var accent
    @Environment(\.dismiss) private var dismiss

    let context: ReportContext

    @State private var note: String
    @State private var email = ""
    @State private var link: String
    @State private var includeCode = false
    @FocusState private var focused: Field?
    @State private var snapshot: ReportSnapshot?
    @State private var phase = Phase.editing
    @State private var saveFailed = false

    // Where the sheet is in the life of one report. Only editing shows the form; everything after it is a result screen.
    private enum Phase {
        case editing
        case sending
        case sent(String)
        case queued(PendingReport, String)
        case failed(String)
    }

    init(context: ReportContext) {
        self.context = context
        _note = State(initialValue: context.note)
        _link = State(initialValue: context.link)
    }

    // Built from what is on screen right now, and the only place a report's contents are assembled. The code is read from the editor only while the switch is on.
    private var payload: ReportPayload? {
        guard let snapshot else { return nil }
        return ReportBuilder.payload(
            snapshot: snapshot,
            error: context.error,
            note: note,
            email: email,
            link: link,
            code: includeCode ? EditorSourceStore.shared.text : nil
        )
    }

    // The three boxes at the top, so the keyboard can be put away on purpose.
    private enum Field { case note, email, link }

    var body: some View {
        let current = payload

        NavigationStack {
            Group {
                switch phase {
                case .editing:
                    form(current)
                case .sending:
                    sendingView
                case .sent(let id):
                    sentView(id)
                case .queued(let report, let reason):
                    queuedView(report, reason)
                case .failed(let reason):
                    failedView(reason, current)
                }
            }
            .navigationTitle("Report an Issue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEditing ? "Cancel" : "Done") { dismiss() }
                }
            }
        }
        // While the form is open, only Cancel closes it. A swipe down is too easy to do by accident, and with the keyboard's own drag so close by it would throw away what was typed.
        .interactiveDismissDisabled(isEditing)
        .onAppear {
            if snapshot == nil { snapshot = ReportBuilder.snapshot() }
        }
        .alert("Couldn't Save the Report", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your phone wouldn't let the app save it. Try Send by email instead.")
        }
    }

    // ===================================
    // FORM
    // ===================================

    private func form(_ current: ReportPayload?) -> some View {
        Form {
            Section {
                TextField("What were you trying to do?", text: $note, axis: .vertical)
                    .focused($focused, equals: .note)
                    .lineLimit(4...10)
                    .onChange(of: note) {
                        if note.count > ReportBuilder.maxNoteCharacters {
                            note = String(note.prefix(ReportBuilder.maxNoteCharacters))
                        }
                    }
            } header: {
                Text("What happened")
            }

            Section {
                TextField("you@example.com", text: $email)
                    .focused($focused, equals: .email)
                    .submitLabel(.done)
                    .onSubmit { focused = nil }
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Your email")
            } footer: {
                Text(emailFooter)
                    .foregroundStyle(emailIsInvalid ? Color.red : Color.helperText)
            }

            Section {
                TextField("https://www.icloud.com/shortcuts/…", text: $link)
                    .focused($focused, equals: .link)
                    .submitLabel(.done)
                    .onSubmit { focused = nil }
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Shortcut link")
            } footer: {
                Text(linkFooter)
                    .foregroundStyle(linkIsInvalid ? Color.red : Color.helperText)
            }

            Section {
                Toggle("Include my code", isOn: $includeCode)
            } footer: {
                Text("Sends what's in the editor, and the code any shortcut action handed to the app (it shows on the log's lines), so the problem can be reproduced. Off means your code is never sent.")
                    .foregroundStyle(Color.helperText)
            }

            Section {
                if let current {
                    summary(current)
                    // The keyboard goes away before the preview opens. Left up, it stays over the bottom of this screen on the way back and hides the Send bar.
                    NavigationLink("Show full report") {
                        ReportPreviewView(text: ReportBuilder.text(for: current))
                    }
                    .simultaneousGesture(TapGesture().onEnded { focused = nil })
                }
            } header: {
                Text("What gets sent")
            } footer: {
                Text("A report is sent only when you tap Send. Your shortcuts are never part of it unless Include my code is on.")
                    .foregroundStyle(Color.helperText)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { sendBar(current) }
    }

    // The same facts the full report opens with, so the person can see at a glance what is going along.
    @ViewBuilder
    private func summary(_ current: ReportPayload) -> some View {
        if let error = current.error {
            VStack(alignment: .leading, spacing: 4) {
                Text("Error").font(.subheadline).foregroundStyle(Color.helperText)
                Text(error.split(separator: "\n").first.map(String.init) ?? error)
                    .font(.subheadline)
                    .lineLimit(3)
            }
        }
        LabeledContent("App", value: "\(current.app) · iOS \(current.ios)")
        LabeledContent("Device", value: current.device)
        LabeledContent("Signing", value: current.signing)
        LabeledContent("Log", value: "\(snapshot?.logEntries ?? 0) entries")
        LabeledContent("Code", value: current.code.map { "\($0.split(separator: "\n", omittingEmptySubsequences: false).count) lines" } ?? "Not included")
    }

    private var isEditing: Bool {
        if case .editing = phase { return true }
        return false
    }

    // ===================================
    // FOOTERS
    // ===================================

    private var emailIsInvalid: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && ReportBuilder.validEmail(email) == nil
    }

    private var emailFooter: String {
        emailIsInvalid ? "That doesn't look like an email address, so it won't be sent." : "Optional. Only used to answer this report."
    }

    private var linkIsInvalid: Bool {
        !link.trimmingCharacters(in: .whitespaces).isEmpty && ReportBuilder.validLink(link) == nil
    }

    private var linkFooter: String {
        linkIsInvalid ? "Only iCloud shortcut links can be sent, so this one won't be." : "Optional. For a problem with importing a shortcut."
    }

    // ===================================
    // SEND
    // ===================================

    private func sendBar(_ current: ReportPayload?) -> some View {
        VStack(spacing: 10) {
            Button(action: send) {
                Text("Send Report")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .accentButton()
            .controlSize(.large)
            .disabled(current == nil)

            if let current {
                ShareLink(item: ReportBuilder.text(for: current), subject: Text("Cherri Shortcuts report")) {
                    Text("Send by email instead")
                        .font(.subheadline)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // The uploader saves the report to the phone before it tries to send, so whatever happens next the report is not lost.
    private func send() {
        guard let current = payload else { return }
        phase = .sending
        Task {
            switch await ReportUploader.shared.submit(current) {
            case .sent(let id): phase = .sent(id)
            case .queued(let report, let reason): phase = .queued(report, reason)
            case .rejected(let reason): phase = .failed(reason)
            case .notSaved:
                phase = .editing
                saveFailed = true
            }
        }
    }

    // ===================================
    // RESULT SCREENS
    // ===================================

    private var sendingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("Sending…")
                .font(.title3.weight(.semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sentView(_ id: String) -> some View {
        resultView(symbol: "checkmark.circle.fill", color: .green, title: "Report sent") {
            if !id.isEmpty {
                Text("Report ID")
                    .font(.footnote)
                    .foregroundStyle(Color.helperText)
                Text(id)
                    .font(.system(.title3, design: .monospaced).weight(.semibold))
                    .textSelection(.enabled)
            }
            Text("Thanks for helping make Cherri Shortcuts better. If you write in about this, mention the ID.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.helperText)
        }
    }

    // Offline or the server is down. The report is safe on the phone and goes out on its own, so this only offers a manual nudge.
    private func queuedView(_ report: PendingReport, _ reason: String) -> some View {
        resultView(symbol: "tray.and.arrow.up.fill", color: accent.link, title: "Saved on this phone") {
            Text(reason == "offline"
                 ? "You're offline right now. The report will be sent as soon as you're back online."
                 : "The server couldn't be reached right now. The report will be sent automatically, next time you open the app or your connection comes back.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.helperText)
            Button("Try Again") {
                phase = .sending
                Task {
                    switch await ReportUploader.shared.retry(report) {
                    case .sent(let id): phase = .sent(id)
                    case .queued(let report, let reason): phase = .queued(report, reason)
                    case .rejected(let reason): phase = .failed(reason)
                    case .notSaved: phase = .queued(report, reason)
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    // The server saw the report and refused it, so it was dropped instead of retried. Email is the way around.
    private func failedView(_ reason: String, _ current: ReportPayload?) -> some View {
        resultView(symbol: "exclamationmark.triangle.fill", color: .orange, title: "Couldn't send the report") {
            Text(reason)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.helperText)
            if let current {
                ShareLink(item: ReportBuilder.text(for: current), subject: Text("Cherri Shortcuts report")) {
                    Text("Send by email instead")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }

    private func resultView<Content: View>(symbol: String, color: Color, title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 56))
                .foregroundStyle(color)
            Text(title)
                .font(.title2.weight(.semibold))
            content()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// ===================================
// FULL REPORT
// ===================================

// The exact text of the report, so "what gets sent" is something the person can read in full rather than take on trust.
struct ReportPreviewView: View {
    let text: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Full Report")
        .navigationBarTitleDisplayMode(.inline)
    }
}
