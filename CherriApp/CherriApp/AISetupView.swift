// ===================================
// AI Setup
// v0.0.6 BUILD 2027-01-01 02:48
// Shows how to build the shortcut that turns a sentence into another shortcut: a slideshow that adds one action at a time and drops each variable into its slot, then what to know about the AI you pick. Opened from the Guide, Documentation and What's New, and shown once by itself in 1.2.0.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// SCREEN
// ===================================

struct AISetupView: View {
    var body: some View {
        List {
            Section {
                AISetupSlideshow()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section("Good to know") {
                note("dice", .purple, "**Results vary by model.** Stronger models write better code. If a shortcut comes out wrong, run it again, word it differently or try another model.")
                note("icloud", .blue, "**We recommend Cloud Pro.** Of the choices in Use Model, it wrote the best code in our tests. It needs iCloud+ with 200 GB or more. If you have a ChatGPT subscription, ChatGPT is a good second choice. Plain Cloud makes more mistakes.")
                note("square.grid.2x2", .orange, "**Other AI apps work too.** Use any action that takes text and gives back text, like Ask Claude, which also did very well. Put it where Use Model is.")
                note("hourglass", .gray, "**Every model has usage limits.** The prompt is long, so each shortcut you build counts for more than a normal question. On-Device can't be used, because the prompt is too long for it.")
                note("bolt.badge.clock", .green, "**Automations arrive switched off.** Shortcuts does that to every one. Open the new shortcut, turn on each trigger, and pick anything it asks for, like a place.")
            }

            Section("If something isn't right") {
                note("text.bubble", .yellow, "**A Comment at the top** of the new shortcut lists any step the AI had to leave out, and anything left for you to pick.")
                note("exclamationmark.triangle", .red, "**Cherri couldn't compile this code** means the AI made a mistake. Run it again. To see what it wrote, pass its answer to **Edit in Cherri** instead of Make Shortcut from Cherri Code.")
                note("questionmark.circle", .gray, "**Cherri didn't build a shortcut** means your request needs something Cherri can't write yet. The message says what.")
            }

            Section {
            } footer: {
                Text("You can find this again in the Guide. Your request and the prompt go to the AI you pick, under its own privacy rules. The finished shortcut is signed the same way Export does it.")
                    .foregroundStyle(Color.helperText)
            }
        }
        // The slideshow is tall, so it starts right under the title to keep its buttons on screen.
        .contentMargins(.top, 4, for: .scrollContent)
        .navigationTitle("Build with AI")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func note(_ symbol: String, _ color: Color, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(color)
        }
    }
}

// ===================================
// SHOWN ONCE
// ===================================

// Shown by itself one time, and only in this version: after What's New for an update, after the Welcome screen for a new install.
enum AISetupIntro {
    static let seenKey = "hasSeenAISetupIntro"
    static let version = "1.2.0"

    static func isDue(seen: Bool, running: String = WhatsNew.currentVersion) -> Bool {
        !seen && running == version
    }
}

struct AISetupSheet: View {
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            AISetupView()
                .navigationSubtitle("Turn a sentence into a shortcut")
                // At the top, because a button pinned to the bottom would cover the slideshow's own.
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: onDone)
                    }
                }
        }
    }
}

// ===================================
// SLIDES
// ===================================

// One slide per action, then one that runs the finished shortcut.
private enum AISlide: Int, CaseIterable {
    case ask, prompt, model, make, open, run

    var title: String {
        switch self {
        case .ask: "Ask for Input"
        case .prompt: "Get Cherri AI Prompt"
        case .model: "Your AI action"
        case .make: "Make Shortcut from Cherri Code"
        case .open: "Open File"
        case .run: "Run it"
        }
    }

    var caption: LocalizedStringKey {
        switch self {
        case .ask: "Start a new shortcut and add **Ask for Input**. This is where you'll say what you want."
        case .prompt: "Put **Provided Input** in Request. This action adds everything the AI needs to know about Cherri."
        case .model: "Put **Get Cherri AI Prompt** in the big text box, with nothing else. This one is Apple's **Use Model**. Another AI app's action works too."
        case .make: "Put the AI's **Response** in Code. This builds the shortcut and signs it."
        case .open: "Tap **Default App** and pick **Shortcuts**. This one is easy to miss."
        case .run: "Say what you want and wait for the AI. Shortcuts opens with your new shortcut, ready to add."
        }
    }

    // How long the slide stays up after its variable lands, so there is time to read the caption.
    var readingTime: Duration { self == .ask ? .seconds(4) : .seconds(5.5) }
}

// ===================================
// SLIDESHOW
// ===================================

struct AISetupSlideshow: View {
    @Environment(\.accent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @State private var slide = AISlide.ask
    // Each slide has two halves: its action appears with an empty slot, then the variable drops into it.
    @State private var isFilled = false
    @State private var isPlaying = true

    private struct Run: Equatable {
        let slide: AISlide
        let isPlaying: Bool
    }

    var body: some View {
        VStack(spacing: 12) {
            AIStage(slide: slide, isFilled: isFilled)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("Step \(slide.rawValue + 1) of \(AISlide.allCases.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.helperText)
                Text(slide.title)
                    .font(.title3.bold())
                // The longest caption holds the height, so the buttons under it never move.
                ZStack(alignment: .top) {
                    ForEach(AISlide.allCases, id: \.self) { other in
                        Text(other.caption)
                            .opacity(other == slide ? 1 : 0)
                            .accessibilityHidden(other != slide)
                    }
                }
                .font(.subheadline)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .accessibilityElement(children: .combine)

            controls
        }
        .padding(.bottom, 4)
        .task(id: Run(slide: slide, isPlaying: isPlaying)) { await play() }
    }

    // ===================================
    // PLAYBACK
    // ===================================

    private func play() async {
        if !isFilled {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.1))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { isFilled = true }
        }

        // Nothing moves on by itself for someone who asked for less motion or is listening to it.
        guard isPlaying, !reduceMotion, !voiceOver else { return }
        try? await Task.sleep(for: slide.readingTime)
        guard !Task.isCancelled else { return }
        if let next = AISlide(rawValue: slide.rawValue + 1) {
            show(next)
        } else {
            isPlaying = false
        }
    }

    private func show(_ next: AISlide) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) {
            slide = next
            isFilled = false
        }
    }

    // Choosing a slide by hand stops the slideshow from moving on.
    private func choose(_ next: AISlide?) {
        guard let next, next != slide else { return }
        isPlaying = false
        show(next)
    }

    // ===================================
    // CONTROLS
    // ===================================

    private var controls: some View {
        HStack(spacing: 20) {
            roundButton("chevron.left", label: "Back", isDisabled: slide == .ask) {
                choose(AISlide(rawValue: slide.rawValue - 1))
            }

            HStack(spacing: 8) {
                ForEach(AISlide.allCases, id: \.self) { other in
                    Capsule()
                        .fill(other == slide ? accent.link : Color.primary.opacity(0.2))
                        .frame(width: other == slide ? 20 : 8, height: 8)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                        .onTapGesture { choose(other) }
                }
            }
            .accessibilityHidden(true)

            if slide == .run && !isPlaying {
                roundButton("arrow.counterclockwise", label: "Play again") {
                    isPlaying = true
                    show(.ask)
                }
            } else {
                roundButton("chevron.right", label: "Next", isDisabled: slide == .run) {
                    choose(AISlide(rawValue: slide.rawValue + 1))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .trailing) {
            if !reduceMotion && !voiceOver && !(slide == .run && !isPlaying) {
                Button {
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.helperText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(isPlaying ? "Pause" : "Play")
            }
        }
        // Inside a list row, plain buttons keep one tap from pressing all of them.
        .buttonStyle(.plain)
    }

    private func roundButton(_ symbol: String, label: String, isDisabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(accent.link)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color(UIColor.secondarySystemGroupedBackground)))
                .contentShape(Circle())
        }
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.35 : 1)
        .accessibilityLabel(label)
    }
}

// ===================================
// STAGE
// ===================================

// The shortcut as it is built, drawn like the Shortcuts editor. On the last slide it steps back behind a run of it.
private struct AIStage: View {
    @Environment(\.accent) private var accent
    let slide: AISlide
    let isFilled: Bool

    @Namespace private var tokens

    var body: some View {
        stack(shown: slide, filled: isFilled)
            .opacity(slide == .run ? 0.25 : 1)
            .blur(radius: slide == .run ? 3 : 0)
            .scaleEffect(slide == .run ? 0.96 : 1)
            .overlay {
                if slide == .run {
                    AIRunDemo(isDone: isFilled)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            // Sized for the finished shortcut from the start, so nothing under it jumps as actions come in.
            .background(alignment: .top) {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            // The picture has a fixed size of its own. The captions under it are what grows with the text size.
            .dynamicTypeSize(.large)
    }

    private func stack(shown: AISlide, filled: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(AISlide.allCases.filter { $0 != .run }, id: \.self) { step in
                let isShown = step.rawValue <= shown.rawValue
                let isCurrent = step == shown

                if step != .ask {
                    connector(into: step, showsToken: isCurrent && !filled)
                        .opacity(isShown ? 1 : 0)
                }
                card(step, filled: isShown && (!isCurrent || filled))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(accent.link, lineWidth: isCurrent ? 2 : 0)
                    }
                    .opacity(isShown ? 1 : 0)
                    .offset(y: isShown ? 0 : 24)
            }
        }
        .padding(12)
    }

    // The line between two actions. The variable waits on it, the way Shortcuts shows it when you pick one.
    private func connector(into step: AISlide, showsToken: Bool) -> some View {
        Rectangle()
            .fill(Color.primary.opacity(0.18))
            .frame(width: 1.5, height: 24)
            .frame(maxWidth: .infinity)
            .overlay {
                if showsToken, let token = AIToken.into(step) {
                    AITokenView(token: token)
                        .fixedSize()
                        .matchedGeometryEffect(id: step, in: tokens)
                }
            }
    }

    // ===================================
    // CARDS
    // ===================================

    private func card(_ step: AISlide, filled: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch step {
            case .ask:
                HStack(spacing: 7) {
                    AIIcon.ask
                    Text("Ask for")
                    AIPill(text: "Text")
                    Text("with")
                    AIPill(text: filled ? "What should I build?" : "Prompt", isEmpty: !filled)
                }
            case .prompt:
                HStack(spacing: 7) {
                    AIIcon.cherri
                    Text("Get Cherri AI prompt for")
                }
                slot(.prompt, empty: "Request", filled: filled)
            case .model:
                HStack(spacing: 7) {
                    AIIcon.model
                    Text("Use")
                    AIPill(text: "Cloud Pro")
                        .fixedSize()
                    Text("model")
                }
                Divider()
                slot(.model, empty: "Request", filled: filled)
                    .padding(.bottom, 8)
            case .make:
                HStack(spacing: 7) {
                    AIIcon.cherri
                    Text("Make a shortcut from")
                }
                slot(.make, empty: "Code", filled: filled)
            case .open:
                HStack(spacing: 7) {
                    AIIcon.open
                    Text("Open")
                    AITokenView(token: .shortcutFile)
                }
                HStack(spacing: 7) {
                    Text("in")
                    if filled {
                        AITokenView(token: .shortcutsApp)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    } else {
                        AIPill(text: "Default App", isEmpty: true)
                            .transition(.opacity)
                    }
                }
            case .run:
                EmptyView()
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(UIColor.secondarySystemGroupedBackground)))
    }

    // An action's empty field, or the variable that landed in it.
    @ViewBuilder
    private func slot(_ step: AISlide, empty: String, filled: Bool) -> some View {
        ZStack(alignment: .leading) {
            AIPill(text: empty, isEmpty: true)
                .opacity(filled ? 0 : 1)
            if filled, let token = AIToken.into(step) {
                AITokenView(token: token)
                    .fixedSize()
                    .matchedGeometryEffect(id: step, in: tokens)
            }
        }
    }
}

// ===================================
// VARIABLES AND FIELDS
// ===================================

private enum AIToken {
    case input, prompt, response, shortcutFile, shortcutsApp

    var name: String {
        switch self {
        case .input: "Provided Input"
        case .prompt: "Get Cherri AI Prompt"
        case .response: "Response"
        case .shortcutFile: "Make Shortcut from Cherri Code"
        case .shortcutsApp: "Shortcuts"
        }
    }

    @ViewBuilder var icon: some View {
        switch self {
        case .input: AIIcon.ask
        case .prompt, .shortcutFile: AIIcon.cherri
        case .response: AIIcon.model
        case .shortcutsApp: AIIcon.shortcuts
        }
    }

    // Which variable each action takes from the one before it. Shortcuts fills in the last one by itself.
    static func into(_ slide: AISlide) -> AIToken? {
        switch slide {
        case .prompt: .input
        case .model: .prompt
        case .make: .response
        case .ask, .open, .run: nil
        }
    }
}

private struct AITokenView: View {
    let token: AIToken

    var body: some View {
        HStack(spacing: 5) {
            token.icon
                .scaleEffect(0.75)
                .frame(width: 16, height: 16)
            Text(token.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.blue)
        }
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        // Two layers, so the connector's line doesn't show through.
        .background(Capsule().fill(Color.blue.opacity(0.14)))
        .background(Capsule().fill(Color(UIColor.secondarySystemGroupedBackground)))
    }
}

private struct AIPill: View {
    let text: String
    var isEmpty = false

    var body: some View {
        Text(text)
            .foregroundStyle(.blue.opacity(isEmpty ? 0.5 : 1))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.blue.opacity(isEmpty ? 0.07 : 0.14)))
    }
}

private enum AIIcon {
    static var ask: some View { tile("plus.bubble.fill", .cyan) }
    static var model: some View {
        picture("AppleIntelligence")
            // A white icon, so on a white card it needs an edge.
            .overlay(RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(.black.opacity(0.12), lineWidth: 0.5))
    }

    static var open: some View { tile("arrow.up.right", .blue) }
    static var shortcuts: some View { picture("AppleApp-com-apple-shortcuts") }
    static var cherri: some View { picture("IconPreviewShortcuts") }

    private static func picture(_ name: String) -> some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(width: 22, height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
    }

    private static func tile(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(color.gradient))
    }
}

// ===================================
// RUNNING IT
// ===================================

// The question the finished shortcut asks, and then the new shortcut it leads to.
private struct AIRunDemo: View {
    let isDone: Bool

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("What should I build?")
                    .font(.headline)
                Text("Tell me how many events I have today")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.07)))
            }
            .padding(16)
            .background(panel)

            Image(systemName: "arrow.down")
                .font(.headline)
                .foregroundStyle(Color.helperText)
                .opacity(isDone ? 1 : 0)

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.title3.weight(.semibold))
                    Text("Events Today")
                        .font(.headline)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.red.gradient))

                Text("Add Shortcut")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(.blue))
            }
            .padding(16)
            .background(panel)
            .opacity(isDone ? 1 : 0)
            .offset(y: isDone ? 0 : 30)
        }
        .padding(.horizontal, 24)
    }

    private var panel: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color(UIColor.secondarySystemGroupedBackground))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
    }
}
