// ===================================
// Code Text View
// v0.0.3 BUILD 2027-01-01 04:15
// The text view behind the editor and its previews: the theme's frame, shake to undo, and everything the Premium editor settings draw or change around the text (line numbers, the current line, invisible characters, the page guide, line height, wrapping and scrolling).
// dev by @dastefster 🍒🔨
// ===================================

import UIKit

// ===================================
// LAYOUT
// ===================================

// The empty line at the very end isn't laid out like the others, so it needs the line height set here.
private final class CodeLayoutManager: NSLayoutManager {
    var extraHeight: CGFloat = 0

    override func setExtraLineFragmentRect(_ fragmentRect: CGRect, usedRect: CGRect, textContainer container: NSTextContainer) {
        var (fragment, used) = (fragmentRect, usedRect)
        fragment.size.height += extraHeight
        used.size.height += extraHeight
        super.setExtraLineFragmentRect(fragment, usedRect: used, textContainer: container)
    }
}

// ===================================
// TEXT VIEW
// ===================================

// A text view whose frame follows the light or dark appearance by itself. A layer's border color is a plain CGColor that never re-resolves,
// and the editor only restyles when the theme, font or size changes, so flipping appearance with the same theme would leave a stale frame.
final class FramedTextView: UITextView, NSLayoutManagerDelegate, NSTextStorageDelegate {
    private let codeStorage = NSTextStorage()
    private let codeLayout = CodeLayoutManager()
    private let marks = MarksView()
    private let gutter = GutterView()

    fileprivate private(set) var options = EditorOptions()
    fileprivate private(set) var codeFont = UIFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    fileprivate private(set) var theme = EditorTheme.standard

    // The space around the text before line numbers take their share.
    var baseInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8) {
        didSet { updateMetrics() }
    }

    init() {
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        codeStorage.addLayoutManager(codeLayout)
        codeLayout.addTextContainer(container)
        super.init(frame: .zero, textContainer: container)

        codeLayout.delegate = self
        codeStorage.delegate = self
        marks.owner = self
        gutter.owner = self
        insertSubview(marks, at: 0)
        addSubview(gutter)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    // ===================================
    // UNDO AND SHAKE
    // ===================================

    // The code editor keeps its own undo history (EditHistory), so the system's undo, which merges typing by rules we can't set, stays off.
    // The read-only theme preview never edits, so nothing is lost there.
    override var undoManager: UndoManager? { nil }

    // With no undo manager the system's shake-to-undo has nothing to act on, so the editor hooks the shake itself.
    var onShake: (() -> Void)?

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        // The Settings > Accessibility > Touch > Shake to Undo switch has to keep working, since the system only honored it for its own prompt.
        if motion == .motionShake, UIAccessibility.isShakeToUndoEnabled, let onShake {
            onShake()
        } else {
            super.motionEnded(motion, with: event)
        }
    }

    // ===================================
    // FRAME
    // ===================================

    var frameColor: UIColor? {
        didSet { updateFrame() }
    }

    // The Appearance preview shows the Default theme without its frame: the card already stands out on that gray screen.
    var hidesFrame = false {
        didSet { updateFrame() }
    }

    private func updateFrame() {
        let resolved = hidesFrame ? nil : frameColor?.resolvedColor(with: traitCollection)
        let visible = (resolved?.cgColor.alpha ?? 0) > 0
        layer.borderWidth = visible ? 2 : 0
        layer.borderColor = visible ? resolved?.cgColor : nil
    }

    private var watchesAppearance = false

    // Registered once the view has a window, because the trait registration API replaces traitCollectionDidChange and the frame also needs one refresh once the real traits are known.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateFrame()

        guard !watchesAppearance else { return }
        watchesAppearance = true
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitUserInterfaceLevel.self]) { (view: FramedTextView, _) in
            view.updateFrame()
            view.redrawMarks()
        }
    }

    // ===================================
    // OPTIONS
    // ===================================

    func adopt(_ style: EditorStyle) {
        options = style.options
        codeFont = style.font
        theme = style.theme

        bounces = true
        alwaysBounceVertical = options.bouncesVertically
        bouncesVertically = options.bouncesVertically
        bouncesHorizontally = options.bouncesHorizontally
        isDirectionalLockEnabled = options.locksScrollDirection

        codeLayout.extraHeight = extraLineHeight
        codeLayout.invalidateLayout(forCharacterRange: NSRange(location: 0, length: codeStorage.length), actualCharacterRange: nil)
        updateMetrics()
        setNeedsLayout()
    }

    fileprivate var extraLineHeight: CGFloat {
        (codeFont.lineHeight * CGFloat(options.lineHeight - 100) / 100).rounded()
    }

    // How wide one character is. In a font where they differ, a zero is the usual stand-in.
    fileprivate var columnWidth: CGFloat {
        ("0" as NSString).size(withAttributes: [.font: codeFont]).width + CGFloat(options.letterSpacing)
    }

    fileprivate var numberFont: UIFont {
        .monospacedDigitSystemFont(ofSize: max(9, (codeFont.pointSize * 0.78).rounded()), weight: .regular)
    }

    fileprivate var gutterWidth: CGFloat {
        guard options.showsLineNumbers else { return 0 }
        let digits = max(2, String(lineStarts.count).count)
        let digit = ("0" as NSString).size(withAttributes: [.font: numberFont]).width
        return (CGFloat(digits) * digit + 16).rounded()
    }

    private func updateMetrics() {
        var inset = baseInset
        inset.left += gutterWidth
        if textContainerInset != inset { textContainerInset = inset }

        let wantsOwnWidth = !options.wrapsLines || options.limitsWidth
        if textContainer.widthTracksTextView == wantsOwnWidth { textContainer.widthTracksTextView = !wantsOwnWidth }
        updateContainerWidth()
        redrawMarks()
    }

    private func updateContainerWidth() {
        guard !textContainer.widthTracksTextView, bounds.width > 0 else { return }

        let available = bounds.width - textContainerInset.left - textContainerInset.right
        let width: CGFloat
        if !options.wrapsLines {
            width = 20_000
        } else {
            width = min(available, CGFloat(options.guideColumn) * columnWidth + textContainer.lineFragmentPadding * 2 + 1)
        }
        if abs(textContainer.size.width - width) > 0.5 {
            textContainer.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        }
    }

    // ===================================
    // SCROLLING
    // ===================================

    // With wrapping off, the text view would offer the whole made-up width of its container. The longest line is what there is to scroll to.
    override var contentSize: CGSize {
        get { super.contentSize }
        set {
            guard !options.wrapsLines else {
                super.contentSize = CGSize(width: min(newValue.width, max(bounds.width, 1)), height: newValue.height)
                return
            }
            let text = codeLayout.usedRect(for: textContainer).width
            super.contentSize = CGSize(width: max(bounds.width, text + textContainerInset.left + textContainerInset.right), height: newValue.height)
        }
    }

    override func scrollRangeToVisible(_ range: NSRange) {
        super.scrollRangeToVisible(range)
        guard !options.wrapsLines, let end = position(from: beginningOfDocument, offset: NSMaxRange(range)) else { return }
        showColumn(of: caretRect(for: end))
    }

    private func showColumn(of caret: CGRect) {
        guard caret.minX.isFinite, caret.maxX.isFinite else { return }
        let margin = columnWidth * 3
        let left = contentOffset.x + gutterWidth
        let right = contentOffset.x + bounds.width
        var x = contentOffset.x
        if caret.minX - margin < left { x = max(0, caret.minX - margin - gutterWidth) }
        if caret.maxX + margin > right { x = caret.maxX + margin - bounds.width }
        if abs(x - contentOffset.x) > 0.5 { contentOffset.x = max(0, x) }
    }

    // Called when the cursor moves, so a long unwrapped line follows it.
    func cursorMoved() {
        redrawMarks()
        guard !options.wrapsLines, selectedRange.length == 0 else { return }
        // Waits for the layout, because the line that was just typed on isn't any longer until then.
        followsCursor = true
        setNeedsLayout()
    }

    private var followsCursor = false

    override func layoutSubviews() {
        updateContainerWidth()
        super.layoutSubviews()

        let bottom = options.verticalOverscroll * bounds.height
        let right = options.wrapsLines ? 0 : options.horizontalOverscroll * bounds.width
        if abs(contentInset.bottom - bottom) > 0.5 || abs(contentInset.right - right) > 0.5 {
            contentInset.bottom = bottom
            contentInset.right = right
        }
        if !options.wrapsLines {
            let width = codeLayout.usedRect(for: textContainer).width + textContainerInset.left + textContainerInset.right
            if abs(contentSize.width - max(bounds.width, width)) > 0.5 { contentSize = contentSize }
        }
        showSystemText(options.wrapsLines)
        if followsCursor {
            followsCursor = false
            if let end = selectedTextRange?.end { showColumn(of: caretRect(for: end)) }
        }

        // Both stay put while the text scrolls under them, and redraw for whatever is on screen.
        marks.frame = bounds
        gutter.frame = CGRect(x: bounds.minX, y: bounds.minY, width: gutterWidth, height: bounds.height)
        gutter.isHidden = !options.showsLineNumbers
        redrawMarks()
    }

    // The system draws text only as wide as the screen, so the rest of a long unwrapped line would be blank. With wrapping off its drawing is hidden and MarksView draws the text instead.
    private func showSystemText(_ isShown: Bool) {
        for holder in subviews where holder !== marks && holder !== gutter && holder.frame.minX == 0 && holder.frame.width >= bounds.width - 1 {
            for canvas in holder.subviews where canvas.isHidden == isShown {
                canvas.isHidden = !isShown
            }
        }
    }

    private func drawText() {
        let area = bounds.offsetBy(dx: -textContainerInset.left, dy: -textContainerInset.top)
        let glyphs = codeLayout.glyphRange(forBoundingRect: CGRect(x: 0, y: area.minY, width: max(area.maxX, 1), height: area.height), in: textContainer)
        codeLayout.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: textContainerInset.left, y: textContainerInset.top))
    }

    fileprivate func redrawMarks() {
        marks.setNeedsDisplay()
        gutter.setNeedsDisplay()
    }

    // ===================================
    // SEARCH RESULTS
    // ===================================

    private var found: [NSRange] = []
    private var currentFound: NSRange?

    func showFound(_ ranges: [NSRange], current: NSRange?) {
        found = ranges
        currentFound = current
        redrawMarks()
    }

    private func drawFound() {
        guard !found.isEmpty else { return }

        let area = bounds.offsetBy(dx: -textContainerInset.left, dy: -textContainerInset.top)
        let onScreen = codeLayout.characterRange(forGlyphRange: codeLayout.glyphRange(forBoundingRect: area, in: textContainer), actualGlyphRange: nil)
        for range in found where NSMaxRange(range) <= codeStorage.length && NSIntersectionRange(range, onScreen).length > 0 {
            let color: UIColor = range == currentFound ? .systemOrange.withAlphaComponent(0.65) : .systemYellow.withAlphaComponent(0.28)
            let glyphs = codeLayout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            codeLayout.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer) { rect, _ in
                color.setFill()
                UIBezierPath(roundedRect: rect.offsetBy(dx: self.textContainerInset.left, dy: self.textContainerInset.top).insetBy(dx: -1, dy: 0), cornerRadius: 3).fill()
            }
        }
    }

    // ===================================
    // CURSOR
    // ===================================

    // The system makes the cursor as tall as the line, which looks stretched with a large line height.
    override func caretRect(for position: UITextPosition) -> CGRect {
        var rect = super.caretRect(for: position)
        let height = codeFont.lineHeight
        if options.lineHeight > 100, rect.height > height {
            rect.origin.y += (rect.height - height) / 2
            rect.size.height = height
        }
        return rect
    }

    // ===================================
    // LINES
    // ===================================

    // Where every line starts, kept until the text changes.
    private var cachedLineStarts: [Int]?

    var lineStarts: [Int] {
        if let cachedLineStarts { return cachedLineStarts }

        var starts = [0]
        let text = codeStorage.string as NSString
        var search = NSRange(location: 0, length: text.length)
        while true {
            let found = text.range(of: "\n", options: .literal, range: search)
            guard found.location != NSNotFound else { break }
            starts.append(NSMaxRange(found))
            search = NSRange(location: NSMaxRange(found), length: text.length - NSMaxRange(found))
        }
        cachedLineStarts = starts
        return starts
    }

    // Counted from 0.
    func line(at location: Int) -> Int {
        let starts = lineStarts
        var (low, high) = (0, starts.count - 1)
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= location { low = middle } else { high = middle - 1 }
        }
        return low
    }

    // Counted from 1, the way error messages count them.
    var cursorPosition: (line: Int, column: Int) {
        let location = min(NSMaxRange(selectedRange), codeStorage.length)
        let line = line(at: location)
        return (line + 1, location - lineStarts[line] + 1)
    }

    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorage.EditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        let digits = String(cachedLineStarts?.count ?? 0).count
        cachedLineStarts = nil
        if options.showsLineNumbers, String(lineStarts.count).count != digits {
            // The layout can't change while the text is being edited.
            DispatchQueue.main.async { [weak self] in self?.updateMetrics() }
        }
        setNeedsLayout()
    }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<CGRect>, lineFragmentUsedRect: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
        let extra = extraLineHeight
        guard extra > 0 else { return false }

        lineFragmentRect.pointee.size.height += extra
        lineFragmentUsedRect.pointee.size.height += extra
        baselineOffset.pointee += (extra / 2).rounded()
        return true
    }

    // ===================================
    // WHAT'S ON SCREEN
    // ===================================

    fileprivate struct VisibleLine {
        let number: Int
        let rect: CGRect
        let isCurrent: Bool
    }

    // The lines on screen, each with the area it covers in the text view.
    fileprivate func visibleLines() -> [VisibleLine] {
        let starts = lineStarts
        let current = line(at: min(selectedRange.location, codeStorage.length))
        let area = bounds.offsetBy(dx: -textContainerInset.left, dy: -textContainerInset.top)
        let glyphs = codeLayout.glyphRange(forBoundingRect: CGRect(x: 0, y: area.minY, width: max(area.maxX, 1), height: area.height), in: textContainer)
        let characters = codeLayout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)

        var result: [VisibleLine] = []
        var index = line(at: characters.location)
        while index < starts.count, starts[index] <= NSMaxRange(characters) {
            let start = starts[index]
            let end = index + 1 < starts.count ? starts[index + 1] : codeStorage.length
            var rect: CGRect

            if start >= codeStorage.length {
                // The empty line at the end, or an empty editor.
                rect = codeLayout.extraLineFragmentRect
                if rect.height == 0 { rect = CGRect(x: 0, y: 0, width: 1, height: codeFont.lineHeight + extraLineHeight) }
            } else {
                let first = codeLayout.glyphIndexForCharacter(at: start)
                let last = codeLayout.glyphIndexForCharacter(at: max(start, end - 1))
                rect = codeLayout.lineFragmentRect(forGlyphAt: first, effectiveRange: nil)
                    .union(codeLayout.lineFragmentRect(forGlyphAt: last, effectiveRange: nil))
            }

            result.append(VisibleLine(number: index + 1, rect: rect.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top), isCurrent: index == current))
            index += 1
        }
        return result
    }

    fileprivate func drawMarks(in context: CGContext) {
        if options.highlightsLine, let line = visibleLines().first(where: \.isCurrent) {
            theme.text.withAlphaComponent(0.09).setFill()
            context.fill(CGRect(x: bounds.minX, y: line.rect.minY, width: bounds.width, height: line.rect.height))
        }

        if options.showsPageGuide {
            let x = textContainerInset.left + textContainer.lineFragmentPadding + CGFloat(options.guideColumn) * columnWidth
            theme.text.withAlphaComponent(0.05).setFill()
            context.fill(CGRect(x: x, y: bounds.minY, width: max(0, bounds.maxX - x), height: bounds.height))
            theme.comment.withAlphaComponent(0.6).setFill()
            context.fill(CGRect(x: x, y: bounds.minY, width: 1, height: bounds.height))
        }

        drawFound()
        if options.showsInvisibles { drawInvisibles() }
        if !options.wrapsLines { drawText() }
    }

    private func drawInvisibles() {
        let area = bounds.offsetBy(dx: -textContainerInset.left, dy: -textContainerInset.top)
        let glyphs = codeLayout.glyphRange(forBoundingRect: area, in: textContainer)
        let text = codeStorage.string as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: codeFont, .foregroundColor: theme.comment.withAlphaComponent(0.75)]
        let lift = (extraLineHeight / 2).rounded()

        for glyph in glyphs.location..<NSMaxRange(glyphs) {
            let character = codeLayout.characterIndexForGlyph(at: glyph)
            guard character < text.length else { break }

            let symbol: String
            switch text.character(at: character) {
            case 32 where options.showsSpaces: symbol = "·"
            case 9 where options.showsTabs: symbol = "→"
            case 0xA0 where options.showsNonBreakingSpaces: symbol = "⎵"
            case 10 where options.showsLineBreaks: symbol = "¬"
            default: continue
            }

            let line = codeLayout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let x = line.minX + codeLayout.location(forGlyphAt: glyph).x
            (symbol as NSString).draw(at: CGPoint(x: x + textContainerInset.left, y: line.minY + lift + textContainerInset.top), withAttributes: attributes)
        }
    }

    fileprivate func drawNumbers(width: CGFloat) {
        let font = numberFont
        for line in visibleLines() {
            let number = String(line.number) as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: line.isCurrent ? theme.text : theme.comment]
            let size = number.size(withAttributes: attributes)
            // Level with the first row of a wrapped line.
            let rowHeight = codeFont.lineHeight + extraLineHeight
            number.draw(at: CGPoint(x: bounds.minX + width - size.width - 6, y: line.rect.minY + (rowHeight - size.height) / 2), withAttributes: attributes)
        }
    }

    fileprivate var gutterColor: UIColor { theme.background }
    fileprivate var gutterLine: UIColor { theme.comment.withAlphaComponent(0.3) }
}

// ===================================
// DRAWING
// ===================================

// Behind the text: the current line, the page guide and the invisible characters.
private final class MarksView: UIView {
    weak var owner: FramedTextView?

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draw(_ rect: CGRect) {
        guard let owner, let context = UIGraphicsGetCurrentContext() else { return }
        context.translateBy(x: -frame.minX, y: -frame.minY)
        owner.drawMarks(in: context)
    }
}

// In front of the text, so long lines slide under the line numbers.
private final class GutterView: UIView {
    weak var owner: FramedTextView?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        contentMode = .redraw
        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draw(_ rect: CGRect) {
        guard let owner, let context = UIGraphicsGetCurrentContext() else { return }
        owner.gutterColor.setFill()
        context.fill(bounds)
        owner.gutterLine.setFill()
        context.fill(CGRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height))
        context.translateBy(x: -frame.minX, y: -frame.minY)
        owner.drawNumbers(width: bounds.width)
    }
}
