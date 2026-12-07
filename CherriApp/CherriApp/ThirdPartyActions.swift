// ===================================
// Third-Party Actions
// v0.0.2 BUILD 2026-12-06 16:30
// Looks up which app and what name are behind an action Cherri Shortcuts doesn't support yet (from the bundled ThirdPartyActions.json), and writes the notice shown after an import that contains them. Separate from ActionCatalog, which lists the actions Cherri does support.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// CATALOG
// ===================================

// One row of ThirdPartyActions.json: ["App name", "Action title", 1 if it has an app-item parameter (like a device), "app.bundle.id"].
nonisolated struct ThirdPartyAction: Decodable, Equatable {
    let app: String
    let title: String
    let hasEntity: Bool
    let bundleID: String

    init(app: String, title: String, hasEntity: Bool, bundleID: String) {
        self.app = app
        self.title = title
        self.hasEntity = hasEntity
        self.bundleID = bundleID
    }

    init(from decoder: Decoder) throws {
        var row = try decoder.unkeyedContainer()
        app = try row.decode(String.self)
        title = try row.decode(String.self)
        hasEntity = try row.decode(Int.self) != 0
        bundleID = try row.decode(String.self)
    }
}

nonisolated struct ThirdPartyActionCatalog {
    // Keyed by the identifier a shortcut file stores, like "com.sindresorhus.Actions.CounterIntent".
    let actions: [String: ThirdPartyAction]

    func action(for identifier: String) -> ThirdPartyAction? { actions[identifier] }

    // Loaded once. If the file is ever missing the lookup is just empty, and every action falls back to its raw identifier.
    static let bundled: ThirdPartyActionCatalog = {
        guard let url = Bundle.main.url(forResource: "ThirdPartyActions", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return ThirdPartyActionCatalog(actions: [:]) }
        return decode(data)
    }()

    // A row that can't be read is skipped on its own. Before this, one bad row threw away the whole catalog and every action looked unknown.
    static func decode(_ data: Data) -> ThirdPartyActionCatalog {
        guard let rows = try? JSONDecoder().decode([String: LossyThirdPartyAction].self, from: data) else {
            return ThirdPartyActionCatalog(actions: [:])
        }
        return ThirdPartyActionCatalog(actions: rows.compactMapValues { $0.value })
    }
}

fileprivate nonisolated struct LossyThirdPartyAction: Decodable {
    let value: ThirdPartyAction?

    init(from decoder: Decoder) throws {
        value = try? ThirdPartyAction(from: decoder)
    }
}

// ===================================
// NOTICE
// ===================================

nonisolated struct UnsupportedActionNotice: Equatable {
    let title: String
    let message: String
    // Only when every unsupported action comes from the Actions app, so the button never points at the wrong app.
    let offersOpenActions: Bool

    static let actionsAppBundleID = "com.sindresorhus.Actions"
    static let actionsURL = URL(string: "actions://")!
    static let actionsStoreURL = URL(string: "https://apps.apple.com/app/id1586435171")!
    private static let listLimit = 6

    static func make(
        shortcutName: String,
        identifiers: [String],
        catalog: ThirdPartyActionCatalog = .bundled
    ) -> UnsupportedActionNotice {
        let known = identifiers.compactMap { catalog.action(for: $0) }
        let hasUnknown = known.count < identifiers.count
        let who = shortcutName.isEmpty ? "This shortcut" : "\"\(shortcutName)\""
        let count = identifiers.count == 1 ? "an action" : "\(identifiers.count) actions"
        // Only one app's picked item (Tailscale's device) has been checked by hand, so this is worded as a tip, not a promise.
        let entityTip = known.contains(where: { $0.hasEntity })
            ? "\n\nIf an item you picked (like a device) doesn't show up, choose it again in Shortcuts."
            : ""

        // Something isn't in the catalog (an Apple action Cherri lacks, or an app we haven't catalogued), so no claim is made about where it comes from.
        if hasUnknown {
            let lines = identifiers.map { identifier in
                guard let action = catalog.action(for: identifier) else { return identifier }
                return "\(action.title) (\(action.app))"
            }
            return UnsupportedActionNotice(
                title: "Some Actions Aren't Supported Yet",
                message: "\(who) uses \(count) Cherri Shortcuts doesn't have its own entry for yet:\n\n\(bulletList(lines))\n\nThey're kept in your code as rawAction lines. Check them after compiling to make sure they still work.\(entityTip)",
                offersOpenActions: false
            )
        }

        let apps = known.reduce(into: [String]()) { if !$0.contains($1.app) { $0.append($1.app) } }
        let allFromActionsApp = known.allSatisfy { $0.bundleID == actionsAppBundleID }

        if allFromActionsApp {
            return UnsupportedActionNotice(
                title: "Uses Actions From the Actions App",
                message: "\(who) uses \(count) from the free Actions app:\n\n\(bulletList(known.map { $0.title }))\n\nThe device that runs this shortcut needs the Actions app. Your settings are kept as written. After installing it, open Actions once and restart your device so the actions show up in Shortcuts.\(entityTip)",
                offersOpenActions: true
            )
        }

        let source = apps.count == 1 ? "the \(apps[0]) app" : "other apps"
        let needs = apps.count == 1 ? "that app" : "those apps"
        return UnsupportedActionNotice(
            title: "Uses Actions From Other Apps",
            message: "\(who) uses \(count) from \(source):\n\n\(bulletList(known.map { "\($0.title) (\($0.app))" }))\n\nThe device that runs this shortcut needs \(needs) installed. Your settings are kept as written.\(entityTip)",
            offersOpenActions: false
        )
    }

    // Long imports can have dozens of these, which would push the alert's buttons off screen.
    private static func bulletList(_ lines: [String]) -> String {
        var shown = lines.prefix(listLimit).map { "• \($0)" }
        if lines.count > listLimit { shown.append("• …and \(lines.count - listLimit) more") }
        return shown.joined(separator: "\n")
    }
}
