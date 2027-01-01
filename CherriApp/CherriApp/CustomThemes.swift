// ===================================
// Custom Themes
// v0.0.1 BUILD 2027-01-01 03:49
// Editor themes people make or import themselves: how they're saved, and reading theme files made for other editors (VS Code, TextMate and Sublime Text, Xcode) plus the ones Cherri Shortcuts shares. Those files name dozens of kinds of code; each of our colors takes the closest one.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation
import UIKit

// ===================================
// THEME
// ===================================

nonisolated struct CustomTheme: Codable, Identifiable, Equatable {
    enum Part: String, CaseIterable, Identifiable {
        case background, text, comment, string, number, keyword, variable, action, type, symbol, caret

        var id: String { rawValue }

        var title: String {
            switch self {
            case .background: "Background"
            case .text: "Text"
            case .comment: "Comments"
            case .string: "Text in Quotes"
            case .number: "Numbers"
            case .keyword: "Keywords"
            case .variable: "Variables"
            case .action: "Actions"
            case .type: "Types"
            case .symbol: "Symbols"
            case .caret: "Cursor"
            }
        }
    }

    var id = CustomThemes.prefix + UUID().uuidString
    var name: String
    // Keyed by part, as plain RRGGBB numbers.
    var colors: [String: UInt32]

    subscript(part: Part) -> UInt32 {
        get { colors[part.rawValue] ?? (part == .background ? 0x1E1E1E : 0xFFFFFF) }
        set { colors[part.rawValue] = newValue }
    }
}

extension CustomTheme {
    // A copy of any theme, as it looks right now in light or dark mode.
    init(copying theme: EditorTheme, name: String, traits: UITraitCollection = .current) {
        let sources: [(Part, UIColor)] = [
            (.background, theme.background), (.text, theme.text), (.comment, theme.comment), (.string, theme.string), (.number, theme.number), (.keyword, theme.keyword),
            (.variable, theme.variable), (.action, theme.action), (.type, theme.type), (.symbol, theme.symbol), (.caret, theme.caret),
        ]
        self.init(name: name, colors: Dictionary(uniqueKeysWithValues: sources.map { ($0.rawValue, $1.resolvedColor(with: traits).hexValue) }))
    }

    var editorTheme: EditorTheme {
        func color(_ part: Part) -> UIColor { UIColor(hex: self[part]) }
        return EditorTheme(
            id: id, name: name,
            background: color(.background), text: color(.text), comment: color(.comment), string: color(.string), number: color(.number), keyword: color(.keyword),
            variable: color(.variable), action: color(.action), type: color(.type), caret: color(.caret), symbolOverride: color(.symbol),
            // A faint frame, because nobody knows what background someone will pick.
            border: color(.text).withAlphaComponent(0.18),
            revision: Part.allCases.map { String(self[$0], radix: 16) }.joined()
        )
    }
}

extension UIColor {
    var hexValue: UInt32 {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        getRed(&red, green: &green, blue: &blue, alpha: nil)
        return [red, green, blue].reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
    }
}

// ===================================
// STORE
// ===================================

enum CustomThemes {
    static let key = "customThemes"
    nonisolated static let prefix = "custom-"

    static func decode(_ saved: String) -> [CustomTheme] {
        (try? JSONDecoder().decode([CustomTheme].self, from: Data(saved.utf8))) ?? []
    }

    static func encode(_ themes: [CustomTheme]) -> String {
        (try? JSONEncoder().encode(themes)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    static func theme(id: String) -> EditorTheme? {
        guard id.hasPrefix(prefix) else { return nil }
        return decode(UserDefaults.standard.string(forKey: key) ?? "").first { $0.id == id }?.editorTheme
    }

    // "My Theme", "My Theme 2", and so on.
    static func freeName(_ wanted: String, in themes: [CustomTheme]) -> String {
        let taken = Set(themes.map(\.name) + EditorTheme.all.map(\.name))
        guard taken.contains(wanted) else { return wanted }
        return (2...).lazy.map { "\(wanted) \($0)" }.first { !taken.contains($0) } ?? wanted
    }
}

// ===================================
// THEME FILES
// ===================================

nonisolated enum ThemeFile {
    // Far more than any theme needs. Anything bigger is some other file.
    static let sizeLimit = 3_000_000

    // ===================================
    // SHARING
    // ===================================

    private struct Shared: Codable {
        var cherriTheme = 1
        var name: String
        var colors: [String: String]
    }

    static func data(for theme: CustomTheme) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let colors = Dictionary(uniqueKeysWithValues: CustomTheme.Part.allCases.map { ($0.rawValue, String(format: "#%06X", theme[$0])) })
        return (try? encoder.encode(Shared(name: theme.name, colors: colors))) ?? Data()
    }

    // ===================================
    // READING
    // ===================================

    static func read(_ data: Data, fileName: String) -> CustomTheme? {
        guard data.count <= sizeLimit else { return nil }
        let fallbackName = (fileName as NSString).deletingPathExtension

        if let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            return xcode(plist, name: fallbackName) ?? textMate(plist, name: fallbackName)
        }
        guard let text = String(data: data, encoding: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: Data(withoutComments(text).utf8))) as? [String: Any] else { return nil }
        return shared(json) ?? visualStudio(json, name: fallbackName)
    }

    private static func shared(_ json: [String: Any]) -> CustomTheme? {
        guard json["cherriTheme"] != nil, let colors = json["colors"] as? [String: String] else { return nil }

        let known = colors.reduce(into: [String: UInt32]()) { result, entry in
            if let part = CustomTheme.Part(rawValue: entry.key), let color = hex(entry.value) { result[part.rawValue] = color }
        }
        return finished(name: json["name"] as? String ?? "Theme", colors: known)
    }

    private static func visualStudio(_ json: [String: Any], name: String) -> CustomTheme? {
        let interface = json["colors"] as? [String: Any] ?? [:]
        let rules = (json["tokenColors"] as? [[String: Any]] ?? []).compactMap(rule)
        guard !rules.isEmpty || !interface.isEmpty else { return nil }

        func color(_ key: String) -> UInt32? { (interface[key] as? String).flatMap(hex) }
        var colors = matched(rules)
        colors["background"] = color("editor.background")
        colors["text"] = color("editor.foreground") ?? color("foreground") ?? plain(json["tokenColors"])
        colors["caret"] = color("editorCursor.foreground")
        return finished(name: json["name"] as? String ?? name, colors: colors)
    }

    private static func textMate(_ plist: [String: Any], name: String) -> CustomTheme? {
        guard let settings = plist["settings"] as? [[String: Any]] else { return nil }

        // The entry without a scope holds the colors of the editor itself.
        let editor = settings.first { $0["scope"] == nil }?["settings"] as? [String: Any] ?? [:]
        var colors = matched(settings.compactMap(rule))
        colors["background"] = (editor["background"] as? String).flatMap(hex)
        colors["text"] = (editor["foreground"] as? String).flatMap(hex)
        colors["caret"] = (editor["caret"] as? String).flatMap(hex)
        return finished(name: plist["name"] as? String ?? name, colors: colors)
    }

    private static func xcode(_ plist: [String: Any], name: String) -> CustomTheme? {
        guard let syntax = plist["DVTSourceTextSyntaxColors"] as? [String: String] else { return nil }

        // Written as "0.1 0.2 0.3 1".
        func color(_ value: Any?) -> UInt32? {
            let parts = (value as? String ?? "").split(separator: " ").compactMap { Double($0) }
            guard parts.count >= 3 else { return nil }
            return parts.prefix(3).reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
        }
        func first(_ names: String...) -> UInt32? { names.lazy.compactMap { color(syntax["xcode.syntax." + $0]) }.first }

        var colors: [String: UInt32] = [:]
        colors["background"] = color(plist["DVTSourceTextBackground"])
        colors["caret"] = color(plist["DVTSourceTextInsertionPointColor"])
        colors["text"] = first("plain")
        colors["comment"] = first("comment")
        colors["string"] = first("string")
        colors["number"] = first("number")
        colors["keyword"] = first("keyword")
        colors["variable"] = first("identifier.variable", "identifier.variable.system")
        colors["action"] = first("identifier.function", "identifier.function.system", "declaration.other")
        colors["type"] = first("identifier.type", "identifier.class", "identifier.type.system")
        return finished(name: name, colors: colors)
    }

    // ===================================
    // MATCHING COLORS
    // ===================================

    private typealias Rule = (scopes: [String], color: UInt32)

    // The names editors use for kinds of code, closest first.
    private static let scopes: [(CustomTheme.Part, [String])] = [
        (.comment, ["comment", "comment.line", "comment.block"]),
        (.string, ["string", "string.quoted", "string.quoted.double"]),
        (.number, ["constant.numeric", "constant.numeric.decimal", "constant"]),
        (.keyword, ["keyword", "keyword.control", "storage", "storage.type"]),
        (.variable, ["variable", "variable.other", "variable.other.readwrite", "variable.parameter", "variable.language"]),
        (.action, ["entity.name.function", "support.function", "meta.function-call", "entity.name"]),
        (.type, ["entity.name.type", "support.type", "support.class", "entity.name.class", "storage.type"]),
        (.symbol, ["keyword.operator", "punctuation"]),
    ]

    private static func rule(_ entry: [String: Any]) -> Rule? {
        guard let settings = entry["settings"] as? [String: Any], let color = (settings["foreground"] as? String).flatMap(hex) else { return nil }

        let names = (entry["scope"] as? [String]) ?? (entry["scope"] as? String).map { [$0] } ?? []
        let scopes = names.flatMap { $0.components(separatedBy: ",") }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return scopes.isEmpty ? nil : (scopes, color)
    }

    private static func plain(_ rules: Any?) -> UInt32? {
        let entry = (rules as? [[String: Any]])?.first { $0["scope"] == nil }
        return ((entry?["settings"] as? [String: Any])?["foreground"] as? String).flatMap(hex)
    }

    private static func matched(_ rules: [Rule]) -> [String: UInt32] {
        scopes.reduce(into: [:]) { result, entry in
            // Later rules win in these files, the way they do in the editors themselves.
            result[entry.0.rawValue] = entry.1.lazy.compactMap { wanted in rules.last { $0.scopes.contains(wanted) }?.color }.first
                ?? entry.1.lazy.compactMap { wanted in rules.first { $0.scopes.contains { $0.hasPrefix(wanted + ".") && !$0.contains(" ") } }?.color }.first
        }
    }

    // A file has to bring at least a background or text color, and two more, to count as a theme. What it leaves out looks like plain text.
    private static func finished(name: String, colors: [String: UInt32]) -> CustomTheme? {
        guard colors["background"] != nil || colors["text"] != nil, colors.count >= 3 else { return nil }

        let isDark = colors["background"].map { luminance($0) < 0.5 } ?? (luminance(colors["text"] ?? 0xFFFFFF) >= 0.5)
        let background = colors["background"] ?? (isDark ? 0x1E1E1E : 0xFFFFFF)
        let text = colors["text"] ?? (isDark ? 0xE6E6E6 : 0x1E1E1E)
        var complete = Dictionary(uniqueKeysWithValues: CustomTheme.Part.allCases.map { ($0.rawValue, colors[$0.rawValue] ?? text) })
        complete["background"] = background
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return CustomTheme(name: trimmed.isEmpty ? "Theme" : String(trimmed.prefix(60)), colors: complete)
    }

    private static func luminance(_ color: UInt32) -> Double {
        (0.299 * Double(color >> 16 & 0xFF) + 0.587 * Double(color >> 8 & 0xFF) + 0.114 * Double(color & 0xFF)) / 255
    }

    // #RGB, #RRGGBB, and either with see-through digits at the end, which are ignored.
    static func hex(_ text: String) -> UInt32? {
        var digits = text.trimmingCharacters(in: .whitespaces)
        if digits.hasPrefix("#") { digits.removeFirst() }
        if digits.count == 3 || digits.count == 4 { digits = digits.prefix(3).map { "\($0)\($0)" }.joined() }
        guard digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(digits.prefix(6), radix: 16)
    }

    // VS Code allows comments and a comma after the last entry. Apple's JSON reader doesn't.
    static func withoutComments(_ text: String) -> String {
        let characters = Array(text.unicodeScalars)
        var output = String.UnicodeScalarView()
        var index = 0
        var inString = false

        while index < characters.count {
            let character = characters[index]
            let next = index + 1 < characters.count ? characters[index + 1] : " "

            if inString {
                output.append(character)
                if character == "\\", index + 1 < characters.count {
                    output.append(next)
                    index += 1
                } else if character == "\"" {
                    inString = false
                }
            } else if character == "\"" {
                inString = true
                output.append(character)
            } else if character == "/", next == "/" {
                while index < characters.count, characters[index] != "\n" { index += 1 }
                continue
            } else if character == "/", next == "*" {
                index += 2
                while index + 1 < characters.count, !(characters[index] == "*" && characters[index + 1] == "/") { index += 1 }
                index += 2
                continue
            } else if character == "}" || character == "]" {
                while let last = output.last, last.properties.isWhitespace { output.removeLast() }
                if output.last == "," { output.removeLast() }
                output.append(character)
            } else {
                output.append(character)
            }
            index += 1
        }
        return String(output)
    }
}
