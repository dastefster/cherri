// ===================================
// Editor Settings Tests
// v0.0.3 BUILD 2027-01-01 04:52
// Checks the Premium editor settings: saving, the typing rules, the formatter, theme files from other editors, line counting, and undo.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import Testing
import UIKit
@testable import CherriApp

@MainActor
struct EditorSettingsTests {
    // ===================================
    // TYPING
    // ===================================

    // The bar is the cursor, and two of them are a selection.
    private func type(_ key: String, in marked: String, _ change: (inout EditorOptions) -> Void = { _ in }) -> String {
        var options = EditorOptions()
        options.closesPairs = true
        options.deletesPairs = true
        options.indentsNewLines = true
        change(&options)

        let pieces = marked.components(separatedBy: "|")
        let text = pieces.joined()
        let start = pieces[0].utf16.count
        var range = NSRange(location: start, length: pieces.count == 3 ? pieces[1].utf16.count : 0)
        if key.isEmpty, range.length == 0 { range = NSRange(location: start - 1, length: 1) }

        let edit = TypingRules.edit(in: text, range: range, typing: key, options: options)
            ?? TypingRules.Edit(range: range, text: key, selection: NSRange(location: range.location + key.utf16.count, length: 0))
        let result = NSMutableString(string: (text as NSString).replacingCharacters(in: edit.range, with: edit.text))
        if edit.selection.length > 0 { result.insert("|", at: NSMaxRange(edit.selection)) }
        result.insert("|", at: edit.selection.location)
        return result as String
    }

    @Test func bracketsAndQuotesCloseThemselves() {
        #expect(type("(", in: "alert|") == "alert(|)")
        #expect(type("\"", in: "alert(|)") == "alert(\"|\")")
        #expect(type("{", in: "if x |") == "if x {|}")
        #expect(type("'", in: "rawtext(|)") == "rawtext('|')")
        // Stepping over the one that's there.
        #expect(type(")", in: "alert(|)") == "alert()|")
        #expect(type("\"", in: "alert(\"hi|\")") == "alert(\"hi\"|)")
        // One more is still needed.
        #expect(type(")", in: "a(b(1|)") == "a(b(1)|)")
        // Wrapping a selection.
        #expect(type("\"", in: "alert(|hi|)") == "alert(\"|hi|\")")
        #expect(type("(", in: "|a + b| * 2") == "(|a + b|) * 2")
        // Left alone: in front of code, apostrophes, text, comments and the shortcut's name.
        #expect(type("(", in: "|x + 1") == "(|x + 1")
        #expect(type("'", in: "Stefan|") == "Stefan'|")
        #expect(type("(", in: "alert(\"a |\")") == "alert(\"a (|\")")
        #expect(type("'", in: "alert(\"don |\")") == "alert(\"don '|\")")
        #expect(type("(", in: "// note |") == "// note (|")
        #expect(type("'", in: "/* note |") == "/* note '|")
        #expect(type("(", in: "#define name My |\nalert(1)") == "#define name My (|\nalert(1)")
        #expect(type("\"", in: "x = \"a\\|\"") == "x = \"a\\\"|\"" || type("\"", in: "x = \"a\\|\"") == "x = \"a\\\"|")
        // {name} inside text does close.
        #expect(type("{", in: "alert(\"hi |\")") == "alert(\"hi {|}\")")
        // Off means off.
        #expect(type("(", in: "alert|") { $0.closesPairs = false } == "alert(|")
    }

    @Test func deletingTakesBoth() {
        #expect(type("", in: "alert(|)") == "alert|")
        #expect(type("", in: "alert(\"|\")") == "alert(|)")
        #expect(type("", in: "alert(\"{|}\")") == "alert(\"|\")")
        #expect(type("", in: "alert(a|)") == "alert(|)")
        // The quote being deleted closes the text, so the next one isn't its partner.
        #expect(type("", in: "x(\"a\"|\"b\")") == "x(\"a|\"b\")")
        #expect(type("", in: "alert(|)") { $0.deletesPairs = false } == "alert|)")
    }

    @Test func newLinesKeepTheIndent() {
        #expect(type("\n", in: "    alert(1)|") == "    alert(1)\n    |")
        #expect(type("\n", in: "if x {|") == "if x {\n    |")
        #expect(type("\n", in: "if x {|}") == "if x {\n    |\n}")
        #expect(type("\n", in: "\tif x {|}") == "\tif x {\n\t\t|\n\t}")
        #expect(type("\n", in: "    item \"One\":|") == "    item \"One\":\n        |")
        #expect(type("\n", in: "if x {|") { $0.tabWidth = 2 } == "if x {\n  |")
        #expect(type("\n", in: "if x {|") { $0.usesSpaces = false } == "if x {\n\t|")
        #expect(type("\n", in: "alert(1)|") == "alert(1)\n|")
        // Text that runs over lines is part of the shortcut.
        #expect(type("\n", in: "    js('a {|')") == "    js('a {\n|')")
        #expect(type("}", in: "if x {\n    a()\n    |") == "if x {\n    a()\n}|")
        #expect(type("}", in: "    if x {\n        |") == "    if x {\n    }|")
    }

    @Test func theTabKey() {
        #expect(type("\t", in: "|a") == "    |a")
        #expect(type("\t", in: "ab|") == "ab  |")
        #expect(type("\t", in: "ab|") { $0.tabWidth = 3 } == "ab |")
        #expect(type("\t", in: "ab|") { $0.usesSpaces = false } == "ab\t|")
        #expect(type("\t", in: "ab|") { $0.tabKey = .indentsLine } == "    ab|")
        #expect(type("\t", in: "|a\nb|\nc") == "|    a\n    b|\nc" || type("\t", in: "|a\nb|\nc") == "    |a\n    b|\nc")

        let options = EditorOptions()
        let back = TypingRules.shifting(in: "    a\n  b\nc", range: NSRange(location: 0, length: 9), options: options, outward: true)
        #expect(back?.text == "a\nb\n" || back?.text == "a\nb\nc")
        #expect(TypingRules.shifting(in: "a", range: NSRange(location: 0, length: 0), options: options, outward: true) == nil)
    }

    // A file pasted in from somewhere else can hold anything, and no spot in it may crash.
    @Test func noSpotInTheCodeCrashes() {
        let code = "#define name Stefan's {x\r\n/* a */ 'raw\n{' \"t\\\"{é}👩🏽‍💻\" // end\n\tif (x) {\n}\n)]}'"
        var options = EditorOptions()
        options.closesPairs = true
        options.deletesPairs = true
        options.indentsNewLines = true
        let length = code.utf16.count
        for spot in 0...length {
            for key in ["(", ")", "{", "}", "\"", "'", "\n", "\t", ""] {
                for size in 0...min(3, length - spot) {
                    if let edit = TypingRules.edit(in: code, range: NSRange(location: spot, length: size), typing: key, options: options) {
                        #expect(NSMaxRange(edit.range) <= length)
                        #expect(NSMaxRange(edit.selection) <= length - edit.range.length + edit.text.utf16.count)
                    }
                }
            }
        }
    }

    // ===================================
    // FORMATTING
    // ===================================

    @Test func formattingTidiesOnlyTheCode() {
        let messy = "#define name Stefan's {Thing  \nmenu \"Pick,one\" {\nitem \"One\":\nalert(\"a,b\",'raw, {  \n   keep')\nif true {\nshow(\"x\")   \n} else {\n/* a {\n      keep me\n*/\nshow(\"y\") // it's, a {\n}\nitem nil:\n@d = [{\n\"a\":1,\n\"b\":[1,2],\n}, {\n\"c\":2\n}]\n}\n\n\n\nalert(\"hi\")"
        let tidy = "#define name Stefan's {Thing  \nmenu \"Pick,one\" {\n    item \"One\":\n        alert(\"a,b\", 'raw, {  \n   keep')\n        if true {\n            show(\"x\")\n        } else {\n            /* a {\n      keep me\n*/\n            show(\"y\") // it's, a {\n        }\n    item nil:\n        @d = [{\n            \"a\":1,\n            \"b\":[1, 2],\n        }, {\n            \"c\":2\n        }]\n}\n\nalert(\"hi\")"
        #expect(CherriFormatter.format(messy, options: EditorOptions()) == tidy)
        #expect(CherriFormatter.format(tidy, options: EditorOptions()) == tidy)

        var off = EditorOptions()
        off.formatsIndent = false
        off.formatsCommas = false
        off.trimsLineEnds = false
        off.limitsBlankLines = false
        #expect(CherriFormatter.format(messy, options: off) == messy)
    }

    // ===================================
    // SAVING
    // ===================================

    @Test func settingsSurviveSavingAndBadValues() {
        var options = EditorOptions()
        options.showsLineNumbers = true
        options.tabKey = .indentsLine
        options.letterSpacing = 1.5
        #expect(EditorOptions(saved: options.saved) == options)
        #expect(EditorOptions(saved: "") == EditorOptions())
        #expect(EditorOptions(saved: "not json") == EditorOptions())
        // Saved by an older version, or a newer one.
        #expect(EditorOptions(saved: #"{"tabWidth":2,"somethingNew":true}"#).tabWidth == 2)
        #expect(EditorOptions(saved: #"{"tabWidth":900,"lineHeight":-5}"#).tabWidth == 8)

        // Without Premium nothing that was saved reaches the editor.
        let free = EditorSettings.style(fontID: "system", size: 16, lightID: "dracula", darkID: "dracula", dark: true, premium: false, savedOptions: options.saved)
        #expect(free.options == EditorOptions() && !free.showsTabKey)
        let paid = EditorSettings.style(fontID: "system", size: 16, lightID: "dracula", darkID: "dracula", dark: true, premium: true, savedOptions: options.saved)
        #expect(paid.options == options && paid.showsTabKey && paid.key != free.key)
    }

    // ===================================
    // THEME FILES
    // ===================================

    @Test func readsThemesFromOtherEditors() throws {
        let code = """
        {
          // a comment, with a "quote"
          "name": "Night // Sky",
          "colors": { "editor.background": "#101020", "editor.foreground": "#eeeeffcc", "editorCursor.foreground": "#f0f", },
          "tokenColors": [
            { "settings": { "foreground": "#abcdef" } },
            { "scope": ["comment", "punctuation.definition.comment"], "settings": { "foreground": "#666677", "fontStyle": "italic" } },
            { "scope": "string, string.template", "settings": { "foreground": "#88cc88" } },
            { "scope": "constant.numeric", "settings": { "foreground": "#ffaa00" } },
            { "scope": "keyword.control", "settings": { "foreground": "#ff5577" } },
            { "scope": "variable.parameter", "settings": { "foreground": "#99bbff" } },
            { "scope": "entity.name.function", "settings": { "foreground": "#55ddff" } }, /* last */
          ],
        }
        """
        let theme = try #require(ThemeFile.read(Data(code.utf8), fileName: "night.json"))
        #expect(theme.name == "Night // Sky")
        #expect(theme[.background] == 0x101020 && theme[.text] == 0xEEEEFF && theme[.caret] == 0xFF00FF)
        #expect(theme[.comment] == 0x666677 && theme[.string] == 0x88CC88 && theme[.number] == 0xFFAA00)
        #expect(theme[.keyword] == 0xFF5577 && theme[.variable] == 0x99BBFF && theme[.action] == 0x55DDFF)
        // Not in the file, so it looks like plain text.
        #expect(theme[.type] == 0xEEEEFF)

        let textMate: [String: Any] = ["name": "Mate", "settings": [
            ["settings": ["background": "#272822", "foreground": "#F8F8F2", "caret": "#F8F8F0"]],
            ["scope": "comment", "settings": ["foreground": "#75715E"]],
            ["scope": "string", "settings": ["foreground": "#E6DB74"]],
        ]]
        let plist = try PropertyListSerialization.data(fromPropertyList: textMate, format: .xml, options: 0)
        let mate = try #require(ThemeFile.read(plist, fileName: "x.tmTheme"))
        #expect(mate.name == "Mate" && mate[.background] == 0x272822 && mate[.comment] == 0x75715E && mate[.string] == 0xE6DB74)

        let xcode: [String: Any] = ["DVTSourceTextBackground": "0 0 0 1", "DVTSourceTextSyntaxColors": ["xcode.syntax.plain": "1 1 1 1", "xcode.syntax.keyword": "1 0.5 0 1", "xcode.syntax.comment": "0.5 0.5 0.5 1"]]
        let other = try #require(ThemeFile.read(PropertyListSerialization.data(fromPropertyList: xcode, format: .binary, options: 0), fileName: "My Xcode.xccolortheme"))
        #expect(other.name == "My Xcode" && other[.keyword] == 0xFF8000 && other[.text] == 0xFFFFFF)

        // Our own, there and back.
        let back = try #require(ThemeFile.read(ThemeFile.data(for: theme), fileName: "x.json"))
        #expect(back.colors == theme.colors && back.name == theme.name && back.id != theme.id)

        for junk in ["", "hello", "[]", "{}", #"{"colors":{}}"#, #"{"name":"x","version":1}"#, #"{"cherriTheme":1,"colors":{"text":"red"}}"#] {
            #expect(ThemeFile.read(Data(junk.utf8), fileName: "x") == nil, "\(junk)")
        }
    }

    @Test func customThemesCopyAndName() {
        let copy = CustomTheme(copying: .dracula, name: "Mine")
        #expect(copy[.background] == 0x282A36 && copy[.symbol] == 0xFF79C6)
        #expect(CustomThemes.decode(CustomThemes.encode([copy])) == [copy])
        #expect(CustomThemes.freeName("Mine", in: [copy]) == "Mine 2")
        #expect(CustomThemes.freeName("Dracula", in: []) == "Dracula 2")
        #expect(!PremiumFeatures.themeIsFree(copy.id))

        var changed = copy
        changed[.text] = 0x123456
        #expect(changed.editorTheme.revision != copy.editorTheme.revision)
    }

    // ===================================
    // THE TEXT VIEW
    // ===================================

    private func editor(_ text: String, _ change: (inout EditorOptions) -> Void = { _ in }) -> FramedTextView {
        var options = EditorOptions()
        change(&options)
        let view = FramedTextView()
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        view.text = text
        CherriHighlighter.style(view, with: EditorStyle(font: .monospacedSystemFont(ofSize: 16, weight: .regular), theme: .dracula, options: options))
        view.layoutIfNeeded()
        return view
    }

    @Test func linesAreCountedLikeErrorMessages() {
        let view = editor("one\ntwo\n\nfour\n")
        #expect(view.lineStarts == [0, 4, 8, 9, 14])
        view.selectedRange = NSRange(location: 5, length: 0)
        #expect(view.cursorPosition == (2, 2))
        view.selectedRange = NSRange(location: 14, length: 0)
        #expect(view.cursorPosition == (5, 1))
        view.textStorage.replaceCharacters(in: NSRange(location: 0, length: 4), with: "")
        #expect(view.lineStarts == [0, 4, 5, 10])
        #expect(editor("").lineStarts == [0])
    }

    @Test func wrappingAndLineHeightChangeTheLayout() {
        let long = String(repeating: "word ", count: 60)
        let wrapped = editor(long)
        let straight = editor(long) { $0.wrapsLines = false }
        #expect(wrapped.contentSize.width <= 321)
        #expect(straight.contentSize.width > 1500 && straight.contentSize.width < 4000, "\(straight.contentSize)")
        #expect(straight.contentSize.height < wrapped.contentSize.height)

        let tall = editor(long) { $0.lineHeight = 200 }
        #expect(tall.contentSize.height > wrapped.contentSize.height * 1.7)

        let numbered = editor(long) { $0.showsLineNumbers = true }
        #expect(numbered.textContainerInset.left > wrapped.textContainerInset.left + 20)
    }

    @Test func formattingIsOneUndo() {
        let view = editor("if x {\na()\n}")
        let history = EditHistory()
        let before = view.text ?? ""
        let tidy = CherriFormatter.format(before, options: EditorOptions())
        history.replaceBlock(NSRange(location: 0, length: before.utf16.count), with: tidy, in: view)
        #expect(view.text == "if x {\n    a()\n}")
        #expect(history.undo(in: view) && view.text == before && !history.canUndo)
    }

    @Test func findAndReplace() {
        let view = editor("name = 1\nshow(Name)\n@name")
        let history = EditHistory()
        var options = EditorOptions()
        options.showsLoopOverlay = false
        let session = CodeFindSession(textView: view, interaction: nil, history: history) { options }
        view.selectedRange = NSRange(location: 5, length: 0)
        session.performSearch(query: "name", options: nil)
        #expect(session.resultCount == 3 && session.highlightedResultIndex == 1)
        session.highlightNextResult(in: .forward)
        session.highlightNextResult(in: .forward)
        #expect(session.highlightedResultIndex == 0)
        session.highlightNextResult(in: .backward)
        #expect(session.highlightedResultIndex == 2)
        options.loopsSearch = false
        session.highlightNextResult(in: .forward)
        #expect(session.highlightedResultIndex == 2)

        session.performSingleReplacement(query: "name", replacementString: "names", options: nil)
        #expect(view.text == "name = 1\nshow(Name)\n@names" && session.resultCount == 3)
        session.replaceAll(searchQuery: "name", replacementString: "x", options: nil)
        #expect(view.text == "x = 1\nshow(x)\n@xs" && session.resultCount == 0)
        #expect(history.undo(in: view) && view.text == "name = 1\nshow(Name)\n@names")
    }

    // With wrapping off, the far end of a long line has to be drawn too, not only the part that fits the screen.
    @Test func longLinesAreDrawnToTheEnd() throws {
        let view = editor(String(repeating: "word ", count: 60)) { $0.wrapsLines = false }
        let window = UIWindow(frame: view.frame)
        window.addSubview(view)
        window.isHidden = false
        for x in [0.0, 900, 2000] {
            view.contentOffset.x = x
            view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let picture = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { view.layer.render(in: $0.cgContext) }
            let image = try #require(picture.pngData().flatMap { PickableImage(data: $0) })
            let background = try #require(image.color(x: 10, y: 200))
            let inked = (0..<image.width).filter { column in (12..<32).contains { image.color(x: column, y: $0) != background } }
            #expect(inked.count > 150, "at \(x): \(inked.count)")
            #expect((inked.last ?? 0) > 280, "at \(x)")
        }
    }

    @Test func theCursorStaysInView() {
        let view = editor("short\n" + String(repeating: "word ", count: 60)) { $0.wrapsLines = false }
        view.selectedRange = NSRange(location: view.text.utf16.count, length: 0)
        view.cursorMoved()
        view.layoutIfNeeded()
        let caret = view.caretRect(for: view.endOfDocument)
        #expect(caret.maxX <= view.bounds.maxX && caret.minX >= view.bounds.minX, "\(caret) in \(view.bounds)")
        view.selectedRange = NSRange(location: 0, length: 0)
        view.cursorMoved()
        view.layoutIfNeeded()
        #expect(view.contentOffset.x == 0)
    }

    @Test func searchFindsWhatItShould() {
        #expect(CodeFindSession.matches(of: "a(", in: "a(b) A(c)", options: nil).count == 2)
        #expect(CodeFindSession.matches(of: "", in: "abc", options: nil).isEmpty)
    }

    // Typing recolors everything, so a very long shortcut shows whether that's still fast enough.
    @Test func longCodeStaysQuick() {
        let block = "if @name == \"Stefan\" {\n    alert(\"Hello {@name}\", \"Total: {total}\")\n}\n"
        let view = editor(String(repeating: block, count: 700)) { $0.showsLineNumbers = true }
        let style = EditorStyle(font: .monospacedSystemFont(ofSize: 16, weight: .regular), theme: .dracula)
        let clock = ContinuousClock()
        let time = clock.measure {
            for _ in 0..<5 {
                view.textStorage.replaceCharacters(in: NSRange(location: 10, length: 0), with: "x")
                CherriHighlighter.apply(to: view.textStorage, style: style)
                view.setNeedsLayout()
                view.layoutIfNeeded()
                _ = view.caretRect(for: view.endOfDocument)
            }
        } / 5
        print("KEYSTROKE", time)
        #expect(time < .milliseconds(400))
    }
}
