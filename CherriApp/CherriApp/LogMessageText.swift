// ===================================
// Log Message Text
// v0.0.2 BUILD 2026-12-02 17:40
// The message text inside a log card: monospaced, selectable, wrapped by character so long identifiers and paths never get a hyphen added, any link in it can be tapped, and it can be cut off after a number of lines.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit

// ===================================
// TEXT VIEW
// ===================================

// SwiftUI's Text hyphenates a word that is too long for the line and has no switch to turn that off. A log line is often code, a path or a URL, so a hyphen inside it would be wrong; UITextView can wrap by character instead.
struct LogMessageText: UIViewRepresentable {
    let text: String
    // Lines to show before cutting off. Nil shows everything.
    let lineLimit: Int?
    // How many lines the whole text takes at the width it is given, so the card knows whether to offer "Show all".
    @Binding var lineCount: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    // Remembers the last count handed to the card, so it is only updated when it changes.
    final class Coordinator {
        var reported = -1
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.lineBreakMode = .byCharWrapping
        view.dataDetectorTypes = [.link]
        view.adjustsFontForContentSizeCategory = true
        // Without this the text view asks for its full single-line width and pushes the card wider than the screen.
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let base = UIFont.monospacedSystemFont(
            ofSize: UIFont.preferredFont(forTextStyle: .callout).pointSize,
            weight: .regular
        )
        view.font = UIFontMetrics(forTextStyle: .callout).scaledFont(for: base)
        view.textColor = .label
        if view.text != text {
            view.text = text
        }
    }

    // A text view in a list row has to report its wrapped height for the width the row gives it.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = min(proposal.width ?? 10_000, 10_000)
        let probe = CGSize(width: width, height: .greatestFiniteMagnitude)

        // Measure the whole text first: that is the line count the card needs, whether or not it ends up cut off.
        uiView.textContainer.maximumNumberOfLines = 0
        let fullHeight = uiView.sizeThatFits(probe).height
        let lineHeight = max(uiView.font?.lineHeight ?? 1, 1)
        let lines = Int((fullHeight / lineHeight).rounded())
        report(lines, in: context)

        guard let lineLimit, lines > lineLimit else {
            return CGSize(width: width, height: fullHeight)
        }

        uiView.textContainer.maximumNumberOfLines = lineLimit
        return CGSize(width: width, height: uiView.sizeThatFits(probe).height)
    }

    // Layout must not change state directly, so the new count is handed over on the next turn of the run loop.
    private func report(_ lines: Int, in context: Context) {
        guard context.coordinator.reported != lines else { return }
        context.coordinator.reported = lines
        let binding = $lineCount
        DispatchQueue.main.async {
            binding.wrappedValue = lines
        }
    }
}
