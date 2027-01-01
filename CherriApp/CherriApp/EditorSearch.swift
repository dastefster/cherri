// ===================================
// Editor Search
// v0.0.2 BUILD 2027-01-01 04:15
// Find and replace in the code, with Apple's own search bar. The searching itself is done here, because the text view's built-in version finds nothing in an editor set up like ours. Adds what the Search settings offer: starting over at the other end, the symbol that shows it, and the tap you feel. Replacing goes through the editor's own undo history.
// dev by @dastefster 🍒🔨
// ===================================

import UIKit

// ===================================
// SESSION
// ===================================

final class CodeFindSession: UIFindSession {
    private weak var textView: FramedTextView?
    private weak var interaction: UIFindInteraction?
    private let history: EditHistory
    private let options: () -> EditorOptions

    private var matches: [NSRange] = []
    private var current = NSNotFound

    init(textView: FramedTextView, interaction: UIFindInteraction?, history: EditHistory, options: @escaping () -> EditorOptions) {
        self.textView = textView
        self.interaction = interaction
        self.history = history
        self.options = options
        super.init()
    }

    override var resultCount: Int { matches.count }
    override var highlightedResultIndex: Int { current }
    override var supportsReplacement: Bool { textView?.isEditable == true }
    override var allowsReplacementForCurrentlyHighlightedResult: Bool { matches.indices.contains(current) }

    // ===================================
    // SEARCHING
    // ===================================

    override func performSearch(query: String, options: UITextSearchOptions?) {
        guard let textView else { return }
        search(query, options: options, from: textView.selectedRange.location)
    }

    private func search(_ query: String, options: UITextSearchOptions?, from location: Int) {
        guard let textView else { return }

        matches = Self.matches(of: query, in: textView.text, options: options)
        current = matches.isEmpty ? NSNotFound : matches.firstIndex { $0.location >= location } ?? 0
        show()
    }

    override func invalidateFoundResults() {
        matches = []
        current = NSNotFound
        show()
    }

    private func show() {
        guard let textView else { return }

        let highlighted = matches.indices.contains(current) ? matches[current] : nil
        textView.showFound(matches, current: highlighted)
        if let highlighted { textView.scrollRangeToVisible(highlighted) }
        interaction?.updateResultCount()
    }

    // Leaves the cursor at the result someone stopped at.
    func finish() {
        guard let textView else { return }
        if matches.indices.contains(current) { textView.selectedRange = matches[current] }
        textView.showFound([], current: nil)
    }

    // ===================================
    // STARTING OVER
    // ===================================

    override func highlightNextResult(in direction: UITextStorageDirection) {
        guard !matches.isEmpty else { return }

        let isForward = direction == .forward
        let startsOver = current == (isForward ? matches.count - 1 : 0)
        guard !startsOver || options().loopsSearch else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }

        current = startsOver ? (isForward ? 0 : matches.count - 1) : current + (isForward ? 1 : -1)
        show()

        guard startsOver, matches.count > 1 else { return }
        if options().playsLoopHaptic { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        if options().showsLoopOverlay { showOverlay(isForward: isForward) }
    }

    private func showOverlay(isForward: Bool) {
        guard let textView, let host = textView.superview else { return }

        let symbol = UIImageView(image: UIImage(systemName: isForward ? "arrow.trianglehead.clockwise" : "arrow.trianglehead.counterclockwise"))
        symbol.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 34, weight: .semibold)
        symbol.tintColor = .label
        symbol.contentMode = .center

        let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        card.frame = CGRect(x: 0, y: 0, width: 96, height: 96)
        card.center = CGPoint(x: textView.frame.midX, y: textView.frame.midY)
        card.layer.cornerRadius = 22
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.isUserInteractionEnabled = false
        symbol.frame = card.contentView.bounds
        card.contentView.addSubview(symbol)
        host.addSubview(card)

        UIView.animate(withDuration: 0.3, delay: 0.5) {
            card.alpha = 0
        } completion: { _ in
            card.removeFromSuperview()
        }
        UIAccessibility.post(notification: .announcement, argument: isForward ? "Started over at the top" : "Started over at the bottom")
    }

    // ===================================
    // REPLACING
    // ===================================

    override func performSingleReplacement(query searchQuery: String, replacementString: String, options: UITextSearchOptions?) {
        guard let textView, matches.indices.contains(current) else { return }

        let range = matches[current]
        let after = range.location + replacementString.utf16.count
        history.replaceBlock(range, with: replacementString, keeping: NSRange(location: after, length: 0), in: textView)
        // On to the next one, past what was just put in.
        search(searchQuery, options: options, from: after)
    }

    override func replaceAll(searchQuery: String, replacementString: String, options: UITextSearchOptions?) {
        guard let textView else { return }

        let all = Self.matches(of: searchQuery, in: textView.text, options: options)
        guard let first = all.first, let last = all.last else { return }

        // One step to undo, covering everything from the first match to the last.
        let whole = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        let text = NSMutableString(string: (textView.text as NSString).substring(with: whole))
        for match in all.reversed() {
            text.replaceCharacters(in: NSRange(location: match.location - whole.location, length: match.length), with: replacementString)
        }
        history.replaceBlock(whole, with: text as String, in: textView)
        search(searchQuery, options: options, from: first.location)
    }

    static func matches(of query: String, in text: String, options: UITextSearchOptions?) -> [NSRange] {
        guard !query.isEmpty else { return [] }

        var pattern = NSRegularExpression.escapedPattern(for: query)
        switch options?.wordMatchMethod ?? .contains {
        case .startsWith: pattern = #"\b"# + pattern
        case .fullWord: pattern = #"\b"# + pattern + #"\b"#
        default: break
        }
        let ignoresCase = options?.stringCompareOptions.contains(.caseInsensitive) ?? true
        guard let regex = try? NSRegularExpression(pattern: pattern, options: ignoresCase ? .caseInsensitive : []) else { return [] }
        return regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map(\.range)
    }
}
