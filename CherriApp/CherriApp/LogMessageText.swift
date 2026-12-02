// ===================================
// Log Message Text
// v0.0.1 BUILD 2026-12-02 17:05
// The message text inside a log card: monospaced, selectable, wrapped by character so long identifiers and paths never get a hyphen added, and any link in it can be tapped.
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
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitted.height)
    }
}
