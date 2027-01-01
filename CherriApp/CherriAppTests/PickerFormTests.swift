// ===================================
// Picker Form Tests
// v0.0.11 BUILD 2027-01-01 02:48
// Compiles everything the Automations and Find forms can write, one menu choice at a time, and every pick from a variable menu, so no choice in the app can end in a compiler error.
// dev by @dastefster 🍒🔨
// ===================================

import Cherri
import Foundation
import Testing
import UIKit
@testable import CherriApp

@MainActor
struct PickerFormTests {
    private static let catalog = try! ActionCatalog.load().addingControlFlowActions().addingVariableActions()

    private static func compileError(_ code: String) -> String? {
        var error: NSError?
        let compiled = CherriCompile(code, "Test", &error)
        if let error { return error.localizedDescription }
        return compiled == nil ? "nothing came back" : nil
    }

    // Nil when a picked variable compiles and reaches the shortcut as the variable, not as typed braces or as its own name.
    private static func pickError(_ code: String, _ name: String) -> String? {
        var error: NSError?
        let compiled = CherriCompile(code, "Test", &error)
        if let error { return error.localizedDescription }
        guard let compiled, let plist = try? PropertyListSerialization.propertyList(from: compiled, format: nil) else { return "nothing came back" }

        // These keys hold a variable's name on purpose.
        let naming: Set<String> = ["VariableName", "OutputName", "CustomOutputName", "WFVariableName", "Type"]
        func typed(_ value: Any) -> Bool {
            if let text = value as? String { return text == name || text.contains("{\(name)}") }
            if let list = value as? [Any] { return list.contains(where: typed) }
            if let dictionary = value as? [String: Any] { return dictionary.contains { !naming.contains($0.key) && typed($0.value) } }
            return false
        }

        return typed(plist) ? "\(name) stayed as typed text" : nil
    }

    private static func triggerError(_ line: String) -> String? {
        compileError("#define name Test\n\(line)\n\nalert(\"hi\")\n")
    }

    // ===================================
    // TRIGGERS
    // ===================================

    // Every way to fill in one field, as the form's dictionary holds it.
    private static func answers(for field: CatalogTriggerField) -> [[String: String]] {
        switch field.kind {
        case "choice":
            return (field.options ?? []).map { [field.key: $0.value] }
        case "choices":
            let all = (field.options ?? []).map(\.value)
            return all.map { [field.key: $0] } + [[field.key: all.joined(separator: "\n")]]
        case "toggle":
            return [[field.key: "true"]]
        case "percent":
            return ["1", "20", "50", "100"].map { [field.key: $0] }
        case "text":
            return [[field.key: "Lunch \"now\" \\ {x}"]]
        case "lines":
            return [[field.key: "Home"], [field.key: "Home\n\nBob's \"5G\"\n"]]
        case "address":
            return [[field.key: "sam@example.com"]]
        case "addresses":
            return [[field.key: "sam@example.com"], [field.key: field.phones == true ? "+1 (555) 555-0100\nsam@example.com" : "a@example.com\nb@example.com"]]
        case "apps":
            return [[field.key: "safari"], [field.key: "safari\nmd.obsidian\ncom.anthropic.claude"]]
        case "timeRange":
            return [[field.key: "true"], [field.key: "true", field.key + ".from": "10:30 PM", field.key + ".to": "6:05 AM"]]
        case "schedule":
            return schedules()
        default:
            Issue.record("no answers for a \(field.kind) field")
            return []
        }
    }

    private static func schedules() -> [[String: String]] {
        let schedule = catalog.schedule
        var list: [[String: String]] = [[:], [ScheduleKeys.clock: "11:45 PM"], [ScheduleKeys.every: "3"]]

        for event in ["sunrise", "sunset"] {
            list.append([ScheduleKeys.event: event])
            for offset in schedule.offsets {
                list += ["before", "after"].map { [ScheduleKeys.event: event, ScheduleKeys.offset: "\(offset.value) \($0)"] }
            }
        }

        let every = schedule.weekdays.map(\.value)
        list += every.map { [ScheduleKeys.unit: "week", ScheduleKeys.weekdays: $0] }
        list.append([ScheduleKeys.unit: "week", ScheduleKeys.every: "2", ScheduleKeys.weekdays: every.joined(separator: "\n")])
        list += (1...31).map { [ScheduleKeys.unit: "month", ScheduleKeys.monthDays: String($0)] }
        list.append([ScheduleKeys.unit: "month", ScheduleKeys.every: "6", ScheduleKeys.monthDays: "1\n15\n31"])
        list += schedule.months.map { [ScheduleKeys.unit: "year", ScheduleKeys.months: $0.value] }

        for position in schedule.positions {
            for kind in schedule.dayKinds {
                list.append([ScheduleKeys.unit: "month", ScheduleKeys.positioned: "true", ScheduleKeys.position: position.value, ScheduleKeys.dayKind: kind.value])
            }
            list.append([ScheduleKeys.unit: "year", ScheduleKeys.months: "mar\njul", ScheduleKeys.positioned: "true", ScheduleKeys.position: position.value])
        }

        return list
    }

    @Test func everyTriggerChoiceCompiles() {
        var lines = Set<String>()
        var failures: [String] = []

        for trigger in Self.catalog.triggers where !trigger.isUnavailable {
            var forms: [[String: String]] = [[:]]
            for field in trigger.fields {
                let answers = Self.answers(for: field)
                forms += answers
                // Next to an answer in every other field too.
                for answer in answers {
                    forms.append(trigger.fields.filter { $0.key != field.key }.compactMap { Self.answers(for: $0).last }.reduce(answer) { $0.merging($1) { first, _ in first } })
                }
            }

            for form in forms {
                let line = trigger.line(with: form)
                guard trigger.blockReason(with: form) == nil, lines.insert(line).inserted else { continue }
                if let error = Self.triggerError(line) { failures.append("\(line)\n   \(error.prefix(200))") }
            }
        }

        #expect(failures.isEmpty, "\(failures.count) of \(lines.count) lines don't compile:\n\(failures.prefix(12).joined(separator: "\n"))")
        #expect(lines.count > 250)
        print("[forms] compiled \(lines.count) trigger lines")
    }

    // What the form refuses really is refused by the compiler.
    @Test func blockedTriggersWouldNotCompile() throws {
        func trigger(_ id: String) throws -> CatalogTrigger { try #require(Self.catalog.triggers.first { $0.id == id }) }

        let cases: [(String, [String: String])] = [
            ("email", ["recipient": "sam@example.com"]),
            ("email", ["sender": "sam"]),
            ("message", ["sender": "Mom"]),
            ("time", [ScheduleKeys.unit: "week"]),
            ("time", [ScheduleKeys.unit: "month"]),
            ("time", [ScheduleKeys.unit: "year"]),
        ]
        for (id, form) in cases {
            let trigger = try trigger(id)
            #expect(trigger.blockReason(with: form) != nil, "\(id) \(form) should be blocked")
            #expect(Self.triggerError(trigger.line(with: form)) != nil, "\(trigger.line(with: form)) compiles after all")
        }
        #expect(try trigger("focus.custom").blockReason(with: [:]) != nil)
    }

    @Test func triggerLinesReadAsExpected() throws {
        func line(_ id: String, _ form: [String: String]) throws -> String {
            try #require(Self.catalog.triggers.first { $0.id == id }).line(with: form)
        }

        #expect(try line("time", [:]) == "#trigger time 8:00 AM every day")
        #expect(try line("time", [ScheduleKeys.unit: "week", ScheduleKeys.every: "2", ScheduleKeys.weekdays: "mon\nfri"]) == "#trigger time 8:00 AM every 2 weeks on mon, fri")
        #expect(try line("wifi", ["interruption": "true", "names": "Home\nWork"]) == "#trigger wifi joined afterInterruption \"Home\", \"Work\"")
        #expect(try line("focus.Work", ["when": "both"]) == "#trigger focus \"Work\" both")
        #expect(try line("nfc", [:]) == "#trigger nfc")
        #expect(try line("wallet", ["merchant": "Pay\nApple", "category": "travel\nfood"]) == "#trigger wallet category food, travel merchant \"Apple\", \"Pay\"")
        #expect(try line("arrive", ["range": "true"]) == "#trigger arrive 9:00 AM to 5:00 PM")
        #expect(try line("battery", ["level": "20", "when": "fallsBelow"]) == "#trigger battery 20 fallsBelow")
    }

    // ===================================
    // PLACEMENT
    // ===================================

    // What the picker adds has to reach the code exactly as written: straight quotes, one undo step, cursor left alone.
    @Test func pickerInsertsLandAsWritten() {
        let view = UITextView()
        let editor = EditorController()
        editor.textView = view
        view.text = "alert(\"hi 🍒\")\n"
        view.selectedRange = NSRange(location: 3, length: 0)
        let before = view.text

        editor.insertTrigger("#trigger focus \"Work\" enable")
        #expect(view.text == "#trigger focus \"Work\" enable\n\nalert(\"hi 🍒\")\n")
        #expect(view.selectedRange.location == 3 + 30)

        editor.insertStatement("openApp(\"safari\")")
        #expect(view.text.hasSuffix("alert(\"hi 🍒\")\nopenApp(\"safari\")\n"))

        editor.history.undo(in: view)
        editor.history.undo(in: view)
        #expect(view.text == before)
    }

    @Test func triggersGoToTheTopOfTheCode() {
        func placed(_ source: String) -> String {
            let (location, text) = TriggerPlacement.place("#trigger nfc", in: source)
            return (source as NSString).replacingCharacters(in: NSRange(location: location, length: 0), with: text)
        }

        #expect(placed("") == "#trigger nfc\n")
        #expect(placed("alert(\"a\")") == "#trigger nfc\n\nalert(\"a\")")
        #expect(placed("#define name 🍒\n#define color red\n\nalert(\"a\")\n") == "#define name 🍒\n#define color red\n#trigger nfc\n\nalert(\"a\")\n")
        #expect(placed("#define name A\nalert(\"a\")") == "#define name A\n#trigger nfc\n\nalert(\"a\")")
        #expect(placed("#define name A") == "#define name A\n#trigger nfc\n")
        #expect(placed("#trigger airplane on\n\nalert(\"a\")") == "#trigger airplane on\n#trigger nfc\n\nalert(\"a\")")
        #expect(placed("// My shortcut\n// by me\n\nalert(\"a\")") == "// My shortcut\n// by me\n\n#trigger nfc\n\nalert(\"a\")")
        #expect(placed("/*\n#trigger nope\n*/\n\n#include 'actions/calendar'\n\nalert(\"a\")") == "/*\n#trigger nope\n*/\n\n#include 'actions/calendar'\n#trigger nfc\n\nalert(\"a\")")
        // Only the top counts, not a line further down.
        #expect(placed("alert(\"a\")\n#trigger nope\n") == "#trigger nfc\n\nalert(\"a\")\n#trigger nope\n")
    }

    // Comments are where a trigger can land somewhere it does nothing. Every result is compiled too, and the trigger has to reach the shortcut.
    @Test func commentsNeverSwallowATrigger() {
        func placed(_ source: String) -> String {
            let (location, text) = TriggerPlacement.place("#trigger nfc", in: source)
            return (source as NSString).replacingCharacters(in: NSRange(location: location, length: 0), with: text)
        }
        func reachesTheShortcut(_ code: String) -> Bool {
            var error: NSError?
            guard let compiled = CherriCompile(code, "Test", &error), error == nil,
                  let plist = try? PropertyListSerialization.propertyList(from: compiled, format: nil),
                  let xml = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else { return false }
            return String(decoding: xml, as: UTF8.self).range(of: "nfc", options: .caseInsensitive) != nil
        }

        let cases: [(name: String, source: String, expected: String)] = [
            ("opens and closes on one line",
             "/* My shortcut */\n\nalert(\"a\")",
             "/* My shortcut */\n\n#trigger nfc\n\nalert(\"a\")"),
            ("one line, right above the code",
             "/* My shortcut */\nalert(\"a\")",
             "#trigger nfc\n\n/* My shortcut */\nalert(\"a\")"),
            ("one-line comment between setup lines",
             "#define name A\n/* why red */\n#define color red\n\nalert(\"a\")",
             "#define name A\n/* why red */\n#define color red\n#trigger nfc\n\nalert(\"a\")"),
            ("// between setup lines",
             "#define name A\n// why red\n\n#define color red\nalert(\"a\")",
             "#define name A\n// why red\n\n#define color red\n#trigger nfc\n\nalert(\"a\")"),
            ("long comment between setup lines, with a fake one inside",
             "#define name A\n/*\n#define color blue\n\n*/\n#define color red\n\nalert(\"a\")",
             "#define name A\n/*\n#define color blue\n\n*/\n#define color red\n#trigger nfc\n\nalert(\"a\")"),
            ("comment after a setup line",
             "#define color red // or blue\n\nalert(\"a\")",
             "#define color red // or blue\n#trigger nfc\n\nalert(\"a\")"),
            ("comment that starts after a setup line and runs on",
             "#define color red /* or\nblue */\n\nalert(\"a\")",
             "#define color red /* or\nblue */\n#trigger nfc\n\nalert(\"a\")"),
            ("comment after an include",
             "#include 'actions/calendar' /* dates */\n\nalert(\"a\")",
             "#include 'actions/calendar' /* dates */\n#trigger nfc\n\nalert(\"a\")"),
            ("comment that starts after a question and runs on",
             "#question who \"Who's there?\" \"Bob\" /* asked\non import */\n\nalert(\"a\")",
             "#question who \"Who's there?\" \"Bob\" /* asked\non import */\n#trigger nfc\n\nalert(\"a\")"),
            ("comment marks inside quotes",
             "#question who \"A /* or \\\" // B?\" \"Bob\"\n#define color red\n\nalert(\"a\")",
             "#question who \"A /* or \\\" // B?\" \"Bob\"\n#define color red\n#trigger nfc\n\nalert(\"a\")"),
            ("comment for the code under the setup lines",
             "#define color red\n/* says hi */\nalert(\"a\")",
             "#define color red\n#trigger nfc\n\n/* says hi */\nalert(\"a\")"),
            ("closes and opens again on one line",
             "/* one\ntwo */ /* three\nfour */\n\nalert(\"a\")",
             "/* one\ntwo */ /* three\nfour */\n\n#trigger nfc\n\nalert(\"a\")"),
            ("/*/ opens a comment, it doesn't close one",
             "/*/\n#define color blue\n*/\n\nalert(\"a\")",
             "/*/\n#define color blue\n*/\n\n#trigger nfc\n\nalert(\"a\")"),
            ("/* inside a // comment",
             "// not a /* real one\n#define color red\n\nalert(\"a\")",
             "// not a /* real one\n#define color red\n#trigger nfc\n\nalert(\"a\")"),
            ("comment marks in the name",
             "#define name AC/DC // a /* b\n#define color red\n\nalert(\"a\")",
             "#define name AC/DC // a /* b\n#define color red\n#trigger nfc\n\nalert(\"a\")"),
            ("nothing but spaces", "   ", "#trigger nfc\n   "),
            ("nothing but blank lines", "\n\n", "#trigger nfc\n\n\n"),
            ("nothing but a comment", "/* My shortcut */", "#trigger nfc\n\n/* My shortcut */"),
            ("nothing but a comment and a blank line", "// My shortcut\n\n", "// My shortcut\n\n#trigger nfc\n\n"),
            ("code after a comment on the same line",
             "/* hi */ alert(\"a\")\n\n#define color red",
             "#trigger nfc\n\n/* hi */ alert(\"a\")\n\n#define color red"),
        ]

        for (name, source, expected) in cases {
            let result = placed(source)
            #expect(result == expected, "\(name)")
            #expect(Self.compileError(source) == nil, "\(name)")
            #expect(reachesTheShortcut(result), "the trigger doesn't reach the shortcut: \(name)")
        }
        #expect(!reachesTheShortcut("alert(\"a\")"))
        #expect(!reachesTheShortcut("/*\n#trigger nfc\n*/\nalert(\"a\")"))

        // Windows line endings, from code pasted out of an email or a file.
        #expect(placed("#define name A\r\n\r\n#define color red\r\n\r\nalert(\"a\")").contains("color red\r\n#trigger nfc\n"))
    }

    // The editor colors a name as plain text, and everything under it like it would without the name.
    @Test func namesDontChangeTheColorsUnderThem() {
        let style = EditorStyle(font: .monospacedSystemFont(ofSize: 15, weight: .regular), theme: EditorTheme.theme(id: "dracula"))
        let code = "#define color red\n\nconst photos = selectPhotos(true)\nalert(\"it's {photos}\", 'raw')\n"

        func colors(_ source: String, from offset: Int) -> [UIColor] {
            let storage = NSTextStorage(string: source)
            CherriHighlighter.apply(to: storage, style: style)
            return (offset..<storage.length).compactMap { storage.attribute(.foregroundColor, at: $0, effectiveRange: nil) as? UIColor }
        }

        let expected = colors(code, from: 0)
        #expect(Set(expected).count > 4)
        for name in ["Stefan's Date/Time", "AC/DC // live", "a /* b", "Say \"hi", "if photos for 5", "Plain"] {
            let line = "#define name \(name)\n"
            #expect(colors(line + code, from: line.utf16.count) == expected, "\(name)")
            // All one color after "#define".
            #expect(Set(colors(line.trimmingCharacters(in: .newlines) + "\n" + code, from: 7).prefix(line.utf16.count - 8)) == [style.theme.text], "\(name)")
        }

        var nesting = Nesting()
        nesting.feed("#define name Stefan's { /* thing")
        #expect(nesting.depth == 0 && !nesting.inBlockComment)
    }

    // The form's check and the compiler's check have to agree. Neither one says the address exists or belongs to a contact.
    @Test func addressesAreJudgedLikeTheCompiler() {
        func quoted(_ text: String) -> String { "\"" + text + "\"" }
        let addresses = ["sam@example.com", "sam+work@example.co.uk", "@", "sam@", "sam @example.com", "sam", "", "911", "12", "+1 (555) 555-0100", "1a2b3c", "Mom 555", "٣٤٥"]

        // A non-breaking space, which comes along when an address is copied off a web page. The form is the stricter one here.
        #expect(!CatalogTriggerField.isAddress("sam@exa\u{00A0}mple.com", phones: false))

        for address in addresses {
            #expect(CatalogTriggerField.isAddress(address, phones: false) == (Self.triggerError("#trigger email sender \(quoted(address))") == nil), "email: \(address)")
            #expect(CatalogTriggerField.isAddress(address, phones: true) == (Self.triggerError("#trigger message sender \(quoted(address))") == nil), "message: \(address)")
        }
    }

    // ===================================
    // FIND
    // ===================================

    private static var findActions: [CatalogAction] { catalog.actions.filter { $0.find != nil } }

    // A value a person could give for each kind of field.
    private static func value(for field: FindField) -> [String: String] {
        switch field.kind {
        case "link":
            return ["v": "Trips"]
        case "choice":
            return field.choices == nil && field.suggestions == nil ? ["v": "Trips"] : [:]
        case "sender":
            return ["v": "+1 (555) 555-0100"]
        case "text":
            return ["v": "a \"b\""]
        default:
            return [:]
        }
    }

    @Test func everyFindFilterCompiles() {
        var lines = Set<String>()
        var failures: [String] = []

        func check(_ action: CatalogAction, _ form: [String: String], above: String = "") {
            let line = action.call(with: form, takenNames: ["@mine"]).text
            guard let find = action.find, find.blockReason(with: form) == nil else {
                failures.append("blocked: \(line)")
                return
            }
            guard lines.insert(line).inserted else { return }
            if let error = Self.compileError("#include 'actions/\(action.category)'\n\(above)\(line)\n") { failures.append("\(line)\n   \(error.prefix(200))") }
        }

        for action in Self.findActions {
            guard let find = action.find else { continue }
            check(action, [:])

            // Each menu entry with each comparison, unit and choice.
            let index = find.required == nil ? 0 : 1
            let first = [FindKeys.count: String(index + 1)]
            for entry in find.entries {
                for comparison in entry.field.comparisons {
                    var form = first
                    form[FindKeys.row(index, "field")] = entry.title
                    form[FindKeys.row(index, "op")] = comparison.word
                    if !comparison.isPeriod {
                        for (part, value) in Self.value(for: entry.field) { form[FindKeys.row(index, part)] = value }
                    }
                    check(action, form)

                    for unit in comparison.units ?? [] {
                        check(action, form.merging([FindKeys.row(index, "unit"): unit]) { $1 })
                    }
                    for choice in (entry.field.choices ?? []) + (entry.field.suggestions ?? []) {
                        check(action, form.merging([FindKeys.row(index, "v"): choice]) { $1 })
                    }
                    if ["text", "date", "clock"].contains(entry.field.kind), !comparison.isPeriod, (comparison.values ?? 0) > 0 {
                        let both = [FindKeys.row(index, "kind"): "variable", FindKeys.row(index, "v.variable"): "CurrentDate", FindKeys.row(index, "kind2"): "variable", FindKeys.row(index, "v2.variable"): "CurrentDate"]
                        check(action, form.merging(both) { $1 })
                    }
                }
            }

            // What a required first row can say.
            for word in find.firstWords ?? [] {
                check(action, [FindKeys.row(0, "op"): word])
            }

            // Every sort with both of its orders.
            for sort in action.params.first(where: { $0.name == "sortBy" })?.values ?? [] {
                for order in find.orders[sort] ?? [""] {
                    check(action, [FindKeys.sort: sort, FindKeys.order: order, FindKeys.limited: "true", FindKeys.limit: "3"])
                }
            }

            // Three rows matching all, then any, with a list to narrow down.
            for join in ["&&", "||"] {
                var form = [FindKeys.count: String(index + 3), FindKeys.join: join, FindKeys.input: "mine"]
                for row in index..<(index + 3) {
                    form[FindKeys.row(row, "field")] = "Name"
                    form[FindKeys.row(row, "v")] = "a\(row)"
                    if !find.fields.contains(where: { $0.name == "Name" }) { form[FindKeys.row(row, "field")] = "Subject" }
                }
                check(action, form, above: "@mine = ShortcutInput\n")
            }
        }

        #expect(failures.isEmpty, "\(failures.count) of \(lines.count) lines don't compile:\n\(failures.prefix(12).joined(separator: "\n"))")
        #expect(lines.count > 600)
        #expect(Self.findActions.count == 8)
        print("[forms] compiled \(lines.count) Find lines")
    }

    @Test func findLinesReadAsExpected() throws {
        func line(_ name: String, _ form: [String: String], result: String = "") throws -> String {
            try #require(Self.catalog.actions.first { $0.name == name }).call(with: form, takenNames: ["@fam"], resultName: result).text
        }

        #expect(try line("findContacts", [:]) == "findContacts()")
        #expect(try line("findCalendarEvents", [:]) == "findCalendarEvents() where \"Start Date\" inTheNext 7 days")
        #expect(try line("filterFiles", [:]) == "filterFiles(ShortcutInput)")
        #expect(try line("findContacts", [FindKeys.limited: "true"], result: "people") == "const people = findContacts(nil, nil, 5)")
        // The two calls take their arguments in their own order.
        #expect(try line("findContacts", [FindKeys.input: "fam", FindKeys.sort: "Name"]) == "filterContacts(@fam, \"Name\", \"A to Z\")")
        #expect(try line("filterFiles", [FindKeys.input: "@fam", FindKeys.sort: "File Size", FindKeys.order: "Biggest First"]) == "filterFiles(@fam, nil, \"File Size\", \"Biggest First\")")
        #expect(try line("findReminders", [FindKeys.sort: "Random"]) == "findReminders(\"Random\")")
        #expect(try line("findReminders", [FindKeys.count: "1", FindKeys.row(0, "field"): "Is Not Completed"]) == "findReminders() where \"Is Completed\" == false")

        var rows = [FindKeys.count: "3", FindKeys.join: "||"]
        rows[FindKeys.row(1, "field")] = "Title"
        rows[FindKeys.row(1, "op")] = "contains"
        rows[FindKeys.row(1, "v")] = "gym"
        rows[FindKeys.row(2, "field")] = "Is All Day"
        #expect(try line("findCalendarEvents", rows) == "findCalendarEvents() where \"Start Date\" inTheNext 7 days && (\"Title\" contains \"gym\" || \"Is All Day\" == true)")
    }

    // What's on screen and what's written have to be the same number.
    @Test func limitsStayInRange() throws {
        let find = try #require(Self.catalog.actions.first { $0.name == "findContacts" })
        for (typed, shown, written) in [
            ("", "", 5), ("0", "", 5), ("000", "", 5), ("1", "1", 1), ("007", "7", 7), ("9999", "9999", 9999),
            ("10000", "9999", 9999), ("99999999999999999999999", "9999", 9999), ("abc", "", 5), ("-3", "3", 3), ("1,500", "1500", 1500), ("٣", "", 5),
        ] {
            let tidy = CatalogFind.tidyLimit(typed)
            #expect(tidy == shown, "typed \(typed)")
            #expect(find.call(with: [FindKeys.limited: "true", FindKeys.limit: tidy]).text == "findContacts(nil, nil, \(written))", "typed \(typed)")
            // Even if the field never got to tidy it.
            #expect(CatalogFind.limits.contains(try #require(find.find).limit(in: [FindKeys.limit: typed])))
        }
    }

    // A hidden second value is kept for coming back to "is between", and never reaches the code while it's hidden.
    @Test func hiddenValuesAreNeverWritten() throws {
        var tried = 0
        for action in Self.findActions {
            let find = try #require(action.find)
            let index = find.required == nil ? 0 : 1
            for entry in find.entries where entry.field.kind != "bool" {
                let words = entry.field.comparisons
                guard let between = words.first(where: { $0.values == 2 && !$0.isPeriod }) else { continue }

                var form = [FindKeys.count: String(index + 1), FindKeys.row(index, "field"): entry.title, FindKeys.row(index, "op"): between.word]
                let isDate = entry.field.kind == "date"
                form[FindKeys.row(index, "v")] = entry.field.kind == "clock" ? "1:11 AM" : isDate ? "2026-01-01" : "111"
                form[FindKeys.row(index, "v2")] = entry.field.kind == "clock" ? "2:22 AM" : isDate ? "2026-02-22" : "222"
                let second = try #require(form[FindKeys.row(index, "v2")])
                let full = action.call(with: form).text
                #expect(full.contains(second), "\(full)")

                for other in words where (other.values ?? 0) < 2 && !other.isPeriod {
                    form[FindKeys.row(index, "op")] = other.word
                    let line = action.call(with: form).text
                    #expect(!line.contains(second), "\(line)")
                    #expect(Self.compileError("#include 'actions/\(action.category)'\n\(line)\n") == nil, "\(line)")
                    form[FindKeys.row(index, "op")] = between.word
                    #expect(action.call(with: form).text == full)
                    tried += 1
                }
            }
        }
        #expect(tried > 10)
        print("[forms] switched conditions \(tried) times")
    }

    // Date or Variable, back and forth, for every field that has the switch and for both values of "is between". Each side keeps its own value, and only the one on screen is written.
    @Test func switchingToAVariableAndBackKeepsBoth() throws {
        var tried = 0
        for action in Self.findActions {
            let find = try #require(action.find)
            let index = find.required == nil ? 0 : 1
            for entry in find.entries where ["text", "date", "clock"].contains(entry.field.kind) {
                for comparison in entry.field.comparisons where !comparison.isPeriod && (comparison.values ?? 0) > 0 {
                    let typed = ["date": "2026-02-03", "clock": "1:11 AM"][entry.field.kind] ?? "hello"
                    for (part, kind) in [("v", "kind"), ("v2", "kind2")].prefix(comparison.values ?? 0) {
                        // What the field's own binding does: write to wherever the row says the value is kept.
                        var form = [FindKeys.count: String(index + 1), FindKeys.row(index, "field"): entry.title, FindKeys.row(index, "op"): comparison.word]
                        func enter(_ text: String) throws {
                            let row = try #require(find.row(index, in: form))
                            form[FindKeys.row(index, row.place(of: part, kind: form[FindKeys.row(index, kind)] ?? ""))] = text
                        }
                        func line() -> String { action.call(with: form, takenNames: ["@birthday"]).text }

                        try enter(typed)
                        let before = line()
                        #expect(before.contains("\"" + typed + "\""), "\(before)")

                        form[FindKeys.row(index, kind)] = "variable"
                        #expect(!line().contains(typed), "\(line())")
                        #expect(find.blockReason(with: form) != nil, "an empty variable got through: \(line())")
                        try enter("birthday")
                        let variable = line()
                        #expect(variable.contains(" @birthday") && !variable.contains(typed), "\(variable)")

                        form[FindKeys.row(index, kind)] = ""
                        #expect(line() == before)
                        #expect(!line().contains("birthday"))
                        form[FindKeys.row(index, kind)] = "variable"
                        #expect(line() == variable)

                        // Straight to a variable and back, with no date ever picked.
                        form[FindKeys.row(index, part)] = nil
                        form[FindKeys.row(index, kind)] = ""
                        #expect(!line().contains("birthday"), "\(line())")
                        tried += 1
                    }
                }
            }
        }
        #expect(tried > 50)
        print("[forms] switched to a variable and back \(tried) times")
    }

    // Anything the date picker can't read shows as today, so that's what the code gets.
    @Test func datesWriteWhatThePickerShows() throws {
        let reminders = try #require(Self.catalog.actions.first { $0.name == "findReminders" })
        let field = try #require(reminders.find?.fields.first { $0.kind == "date" && $0.comparisons.contains { $0.values == 1 && !$0.isPeriod } })
        let word = try #require(field.comparisons.first { $0.values == 1 && !$0.isPeriod }?.word)
        for (stored, written) in [("2026-02-03", "2026-02-03"), ("2026-02-03 09:30", "2026-02-03 09:30"), ("", FindDates.today), ("@birthday", FindDates.today), ("soon", FindDates.today)] {
            let form = [FindKeys.count: "1", FindKeys.row(0, "field"): field.name, FindKeys.row(0, "op"): word, FindKeys.row(0, "v"): stored]
            #expect(reminders.call(with: form).text.hasSuffix("\"\(written)\""), "\(stored)")
        }
    }

    // The choice a menu shows is the one that's written, touched or not.
    @Test func menusWriteWhatTheyShow() throws {
        var tried = 0
        for action in Self.findActions {
            let find = try #require(action.find)
            let index = find.required == nil ? 0 : 1
            for entry in find.entries {
                guard let options = entry.field.choices ?? entry.field.suggestions, let first = options.first, let last = options.last else { continue }
                // Never touched, picked, and something left over that isn't on the menu.
                for (stored, shown) in [("", first), (last, last), ("not on the menu", first)] {
                    let form = [FindKeys.count: String(index + 1), FindKeys.row(index, "field"): entry.title, FindKeys.row(index, "v"): stored]
                    let row = try #require(find.row(index, in: form))
                    #expect(row.choice(stored, kind: "") == shown)
                    guard (row.comparison.values ?? 0) > 0 else { continue }
                    let line = action.call(with: form).text
                    #expect(line.contains("\"" + shown + "\""), "\(line)")
                    #expect(Self.compileError("#include 'actions/\(action.category)'\n\(line)\n") == nil, "\(line)")
                    tried += 1
                }
            }
        }
        #expect(tried > 10)
        print("[forms] checked \(tried) menus")
    }

    @Test func blockedFindFiltersSayWhy() throws {
        func reason(_ name: String, _ field: String, _ value: [String: String] = [:]) throws -> String? {
            var form = [FindKeys.count: "1", FindKeys.row(0, "field"): field]
            for (part, text) in value { form[FindKeys.row(0, part)] = text }
            return try #require(Self.catalog.actions.first { $0.name == name }?.find).blockReason(with: form)
        }

        #expect(try reason("findMessages", "Sender", ["v": "Mom"]) != nil)
        #expect(try reason("findMessages", "Sender", ["v": "555-0100"]) == nil)
        #expect(try reason("findNotes", "Tags", ["v": "two words"]) != nil)
        #expect(try reason("findNotes", "Folder") == nil)
        #expect(try reason("findNotes", "Folder", ["kind": "other"]) != nil)
        #expect(try reason("findReminders", "List") != nil)
        #expect(try reason("findReminders", "Title", ["kind": "variable"]) != nil)
    }

    @Test func variablesThatFitComeFirst() {
        let code = "const fam = findContacts()\n@pick = selectContact()\n@pick = text(\"no\")\nconst file = selectFile()\n@more = filterContacts(fam)\n"
        #expect(EditorVariables.names(in: code, madeBy: ["findContacts", "filterContacts", "selectContact"]) == ["@more", "fam"])
    }

    // ===================================
    // VARIABLE MENUS
    // ===================================

    // Every field with a variable menu, filled from it, has to compile wherever the same call compiles without it.
    @Test func everyVariableMenuCompiles() {
        let above = "@words = \"hi\"\n@count = 5\n@facts = {\"a\": \"b\"}\nconst rem = findReminders()\n"
        var tried = 0
        var skipped = Set<String>()
        var failures: [String] = []

        // Something ordinary in a field, so the other required fields don't get in the way.
        func plain(_ param: CatalogParam) -> [String: String] {
            if let first = param.values?.first { return [param.name: first] }
            if param.isRepeatingText { return ["\(param.name)#items": "a"] }

            switch param.type {
            case "variable":
                return [param.name: "rem"]
            case "number", "float":
                return [param.name: "1"]
            case "text", "rawtext":
                return [param.name: "a"]
            default:
                return [:]
            }
        }

        for action in Self.catalog.actions where !action.isRetired && action.foldedInto == nil && action.find == nil && !action.isVariableAction && !action.isControlFlowAction {
            let others = action.params.filter { !$0.isOptional }.map(plain).reduce([:]) { $0.merging($1) { $1 } }

            for param in action.params {
                guard let style = action.variableStyle(for: param) else { continue }

                let form = others.merging(plain(param)) { $1 }
                if Self.compileError("\(above)\(action.call(with: form).text)\n") != nil {
                    skipped.insert("\(action.name).\(param.name)")
                    continue
                }

                for name in param.fittingVariables(in: above, returns: Self.catalog.returns) + (param.takesBuiltIns ? EditorVariables.builtIns : []) {
                    let key = param.isRepeatingText ? "\(param.name)#items" : param.name
                    let line = action.call(with: form.merging([key: style == .inText ? "Hi {\(name)}" : name]) { $1 }, takenNames: EditorVariables.names(in: above)).text
                    tried += 1

                    if let error = Self.pickError("\(above)\(line)\n", name) {
                        failures.append("\(action.name).\(param.name) | \(line) | \(error.replacingOccurrences(of: "\n", with: " ").prefix(170))")
                    }
                }
            }
        }

        #expect(failures.isEmpty, "\(failures.count) of \(tried) picks don't compile:\n\(failures.prefix(12).joined(separator: "\n"))")
        #expect(tried > 3000)
        // These two only need a real unit.
        #expect(skipped == ["measurement.magnitude", "convertMeasurement.measurement"], "\(skipped.sorted())")
        print("[forms] compiled \(tried) variable picks")
    }

    // ===================================
    // AMOUNTS AND EMPTY FIELDS
    // ===================================

    // The form used to write the unit alone, like startTimer("min"), and that never compiled.
    @Test func everyAmountCompilesWithEveryUnit() {
        var tried = 0
        var failures: [String] = []

        for action in Self.catalog.actions where !action.isRetired {
            for param in action.params where param.qty == true {
                for unit in param.values ?? [] {
                    for amount in ["5", "@count"] {
                        var form = [param.name: QuantityField.written(amount: amount, unit: unit)]
                        for other in action.params where other.name != param.name && !other.isOptional {
                            form[other.name] = other.values?.first ?? (other.type == "variable" ? "@count" : "a")
                        }
                        let line = action.call(with: form).text
                        tried += 1
                        if let error = Self.compileError("@count = 5\n\(line)\n") {
                            failures.append("\(line) | \(error.prefix(150))")
                        }
                    }
                }
            }
        }

        #expect(failures.isEmpty, "\(failures.count) of \(tried):\n\(failures.prefix(8).joined(separator: "\n"))")
        #expect(tried > 40)
    }

    // A backslash at the end used to swallow the closing quote.
    @Test func typedBackslashesStayText() throws {
        #expect(CatalogParam.escaped(#"C:\Docs\"#) == #"C:\\Docs\\"#)
        #expect(CatalogParam.escaped(#"one\ntwo"#) == #"one\ntwo"#)
        #expect(CatalogParam.escaped(#"say "hi""#) == #"say \"hi\""#)

        let show = try #require(Self.catalog.actions.first { $0.name == "show" })
        for text in [#"ends in \"#, #"\"quoted\""#, "smile :}", "{"] {
            let field = try #require(show.params.first).name
            #expect(Self.compileError(show.call(with: [field: text]).text + "\n") == nil, "\(show.call(with: [field: text]).text)")
        }
    }

    @Test func anAmountIsReadBackIntoItsField() throws {
        #expect(QuantityField.written(amount: " 2,5 ", unit: "hr") == "qty(2.5, \"hr\")")
        #expect(QuantityField.written(amount: "", unit: "hr").isEmpty)
        let saved = try #require(QuantityField.read("qty(@count, \"min\")"))
        #expect(saved.amount == "@count" && saved.unit == "min")
        #expect(QuantityField.read("min") == nil)
    }

    @Test func leavingFieldsEmptyStillCompiles() throws {
        for name in ["startTimer", "seek", "takePhoto", "getDeviceUsage", "hideAllApps", "quitAllApps", "killAllApps"] {
            let action = try #require(Self.catalog.actions.first { $0.name == name })
            #expect(Self.compileError("\(action.call(with: [:]).text)\n") == nil, "\(action.call(with: [:]).text)")
        }
        let quitAll = try #require(Self.catalog.actions.first { $0.name == "quitAllApps" })
        #expect(quitAll.call(with: ["except#items": "safari\ncom.example.app"]).text == "quitAllApps(\"safari\", \"com.example.app\")")
        #expect(quitAll.params.first?.app == true)
    }

    @Test func onlyVariablesThatFitAreOffered() throws {
        let code = "@words = \"hi\"\n@count = 5\n@items = [\"a\"]\n@facts = {\"a\": 1}\nconst half = 0.5\nconst rem = findReminders()\nconst level = getBatteryLevel()\nconst when = currentDate()\n@later: number\n"
        let returns = ["getBatteryLevel": "number", "currentDate": "date", "findReminders": ""]
        func offered(_ type: String) -> Set<String> {
            Set(CatalogParam(name: "x", type: type, values: nil, optional: nil, literal: nil, repeats: nil, qty: nil, defaultValue: nil).fittingVariables(in: code, returns: returns))
        }

        #expect(offered("number") == ["@count", "half", "rem", "level", "@later"])
        #expect(offered("dictionary") == ["@facts", "rem"])
        #expect(offered("text").count == 9)

        let show = try #require(Self.catalog.actions.first { $0.name == "show" })
        #expect(show.params.first.flatMap(show.variableStyle) == .inText)
        #expect(show.call(with: ["input": "{rem}"]).text == "show(\"{rem}\")")
    }

    // The forms that aren't built from parameter rows: Choose from Menu, If, Set Variable, the loops and typed list items.
    @Test func handBuiltPicksBecomeVariables() throws {
        let above = "#include 'actions/calendar'\n@words = \"hi\"\n@count = 5\n@items = [\"a\"]\nconst rem = findReminders()\n"
        var failures: [String] = []
        var tried = 0

        func check(_ action: String, _ form: [String: String], _ picked: String) throws {
            let call = try #require(Self.catalog.actions.first { $0.name == action }).call(with: form, takenNames: EditorVariables.names(in: above))
            let line = call.text.withoutCursorMarker
            tried += 1
            if let error = Self.pickError(above + line + "\n", picked) {
                failures.append("\(line) | \(error.replacingOccurrences(of: "\n", with: " ").prefix(170))")
            }
        }

        func condition(_ left: String, _ op: String, _ value: String, kind: String = "", high: String = "") -> [String: String] {
            [
                IfConditions.key(0, "left"): left, IfConditions.key(0, "op"): op, IfConditions.key(0, "v"): value,
                IfConditions.key(0, "kind"): kind, IfConditions.key(0, "v2"): high,
            ]
        }

        let everything = EditorVariables.namesInScope(of: above) + EditorVariables.builtIns
        for name in everything {
            try check(ControlFlowActions.menuName, ["menu.prompt": "Pick {\(name)}", "menu.items": "{\(name)}\nGo {\(name)}"], name)
            try check(VariableActions.setName, ["name": "fresh", "value": "Hi {\(name)}"], name)
            try check(VariableActions.addName, ["name": "words", "value": " and {\(name)}"], name)
            try check(VariableActions.setName, ["name": "fresh", "value": name, "value#kind": "variable"], name)
            try check(VariableActions.addName, ["name": "items", "value": name, "value#kind": "variable"], name)
            try check("chooseFromList", ["list#mode": "items", "list#items": "{\(name)}\nb"], name)
            try check(ControlFlowActions.repeatName, ["times": name], name)
            try check(ControlFlowActions.forEachName, ["listVariable": name], name)
            for op in ["==", "contains", "beginsWith"] {
                try check(ControlFlowActions.ifName, condition("@words", op, "Hi {\(name)}"), name)
            }
        }

        // If offers only what fits its left side and its condition.
        for (left, op) in [("@words", "=="), ("@words", "contains"), ("@count", "=="), ("count", "!="), ("@count", ">"), ("@count", "<>"), ("rem", "==")] {
            let offered = EditorVariables.comparable(with: left, numbersOnly: op == ">" || op == "<>", in: above, returns: Self.catalog.returns)
            for name in offered.variables + offered.builtIns {
                let form = op == "<>" ? condition(left, op, name, high: name) : condition(left, op, name, kind: "variable")
                try check(ControlFlowActions.ifName, form, name)
            }
        }

        #expect(failures.isEmpty, "\(failures.count) of \(tried) picks are broken:\n\(failures.prefix(12).joined(separator: "\n"))")
        #expect(tried > 80)

        let forNumbers = EditorVariables.comparable(with: "count", numbersOnly: false, in: above, returns: Self.catalog.returns)
        #expect(forNumbers.builtIns.isEmpty)
        #expect(forNumbers.variables.contains("@count") && !forNumbers.variables.contains("@words") && !forNumbers.variables.contains("@items"))
        #expect(EditorVariables.comparable(with: "@words", numbersOnly: false, in: above, returns: Self.catalog.returns).builtIns == EditorVariables.builtIns)
        print("[forms] compiled \(tried) hand-built picks")
    }

    // The compiler keeps these as typed, so a variable is the whole value or nothing.
    @Test func wholeVariableFieldsWriteTheVariableAlone() throws {
        func action(_ name: String) throws -> CatalogAction { try #require(Self.catalog.actions.first { $0.name == name }) }
        let email = try action("emailAddress")
        let known = ["rem", "@who"]

        #expect(email.call(with: ["email#items": "rem"], takenNames: known).text == "emailAddress(rem)")
        #expect(email.call(with: ["email#items": "a@b.co\nc@d.co"], takenNames: known).text == "emailAddress(\"a@b.co\", \"c@d.co\")")
        #expect(email.blockReason(with: ["email#items": "rem"], knownNames: known) == nil)
        #expect(email.blockReason(with: ["email#items": "a@b.co\nrem"], knownNames: known) != nil)
        #expect(email.blockReason(with: ["email#items": "{rem}"], knownNames: known) != nil)

        let contact = try action("newContact")
        let form = ["firstName": "A", "lastName": "B", "phoneNumber": "@who", "emailAddress": "Clipboard", "company": "C", "notes": "N"]
        #expect(contact.call(with: form, takenNames: known).text == "newContact(\"A\", \"B\", @who, Clipboard, \"C\", \"N\")")
        #expect(contact.blockReason(with: form, knownNames: known) == nil)
    }

    @Test func variablesGoInAtTheCursor() {
        func put(_ text: String, _ from: Int, _ to: Int? = nil) -> String {
            let start = text.index(text.startIndex, offsetBy: from)
            let (result, cursor) = CatalogParam.inserting("@b", into: text, at: start..<text.index(text.startIndex, offsetBy: to ?? from))
            return result.prefix(cursor) + "|" + result.dropFirst(cursor)
        }

        #expect(put("", 0) == "{@b}|")
        #expect(put("Hi 🍒 there", 4) == "Hi 🍒{@b}| there")
        #expect(put("Hi there", 3, 8) == "Hi {@b}|")
        // Never inside a variable that's already there.
        #expect(put("{rem} end", 0) == "{@b}|{rem} end")
        #expect(put("{rem} end", 1) == "{rem}{@b}| end")
        #expect(put("{rem} end", 5) == "{rem}{@b}| end")
        #expect(put("a {rem} end", 4, 9) == "a {@b}|nd")
        #expect(put("a {rem}{x}", 0, 4) == "{@b}|{x}")
    }

    @Test func descriptionsShowNoBackticks() {
        let marked = Self.catalog.actions.compactMap(\.shownDescription).filter { String($0.withCodeWords.characters).contains("`") }
        #expect(marked.isEmpty, "\(marked)")
    }

    // ===================================
    // PICKER
    // ===================================

    @Test func everyPickerIconExistsOnIOS() {
        let symbols = [PickerIcons.automations, PickerIcons.favorites] + PickerIcons.triggers.values + PickerIcons.actions.values
        let missing = symbols.map(\.name).filter { UIImage(systemName: $0) == nil }
        #expect(missing.isEmpty, "Missing SF Symbols: \(missing.sorted())")

        #expect(Set(Self.catalog.triggers.map(\.id)) == Set(PickerIcons.triggers.keys))
        #expect(Set(Self.findActions.map(\.name)) == Set(PickerIcons.actions.keys))
    }

    @Test func favoritesKeepTheirOrderAndSkipUnknownActions() throws {
        let catalog = try ActionCatalog.load().addingControlFlowActions().addingVariableActions()
        #expect(catalog.starred(["show", "noSuchAction", "alert"]).map(\.name) == ["show", "alert"])
        #expect(catalog.starred(["noSuchAction"]).isEmpty)
        #expect(catalog.actions.contains { $0.displayName == FavoritesHowTo.exampleTitle })
    }

    @Test func starredFilterActionsMoveToTheirFindEntry() {
        let folder = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storage = FavoritesStorage(directory: folder)
        storage.save(["alert", "filterContacts", "filterNotes", "findNotes"])

        let store = FavoritesStore(storage: storage)
        store.fold(["filterContacts": "findContacts", "filterNotes": "findNotes"])
        #expect(store.names == ["alert", "findContacts", "findNotes"])
        #expect(storage.load() == store.names)
    }

    @Test func appSearchReadsAppleAnswers() throws {
        let json = #"{"resultCount":3,"results":[{"bundleId":"md.obsidian","trackName":"Obsidian","sellerName":"Dynalist","artworkUrl60":"https://example.com/a.png","price":0},{"bundleId":"md.obsidian","trackName":"Again"},{"bundleId":"com.b","trackName":"B"}]}"#
        #expect(try AppSearch.decode(Data(json.utf8)).map(\.bundleId) == ["md.obsidian", "com.b"])
        #expect(AppSearch.url(for: "a & b", country: "US")?.absoluteString.contains("term=a%20%26%20b") == true)
        #expect(AppSearch.isBundleID("md.obsidian"))
        #expect(!AppSearch.isBundleID("obsidian"))
        #expect(!AppSearch.isBundleID("a. b"))
    }

    @Test func everyAppleAppHasAnIcon() {
        #expect(!Self.catalog.apps.isEmpty)

        for app in Self.catalog.apps {
            #expect(UIImage(named: AppSearch.iconName(app.bundleID)) != nil, "\(app.bundleID) has no icon")
        }
    }
}
