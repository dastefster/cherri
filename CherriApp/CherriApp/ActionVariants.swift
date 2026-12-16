// ===================================
// Action Variants
// v0.0.2 BUILD 2026-12-15 22:15
// Cherri actions that Shortcuts shows as one action with a switch (Show cancel button, the Use Model menu), so the picker can show one entry and the form picks the right function name.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// VARIANT TABLE
// ===================================

nonisolated struct ActionVariant: Sendable {
    let primary: String
    let alternate: String
    let switchTitle: String
    let switchNote: String
}

nonisolated enum ActionVariants {
    // Hand-kept on purpose: only pairs worth merging go here, not every action.
    static let all: [ActionVariant] = [
        ActionVariant(
            primary: "alert",
            alternate: "confirm",
            switchTitle: "Show cancel button",
            switchNote: "Adds a Cancel button that stops the shortcut when tapped. Written as confirm instead of alert."
        )
    ]

    static func variant(for name: String) -> ActionVariant? {
        all.first { $0.primary == name }
    }

    static func isAlternate(_ name: String) -> Bool {
        all.contains { $0.alternate == name } || ModelActions.isAlternate(name)
    }
}

// ===================================
// USE MODEL
// ===================================

nonisolated struct ModelChoice: Hashable, Identifiable, Sendable {
    // The Cherri function that writes this model.
    let name: String
    // What the model menu calls it.
    let title: String

    var id: String { name }
}

// Shortcuts has one Use Model action with a model menu, but Cherri writes each model as its own function (and only the cloud ones have Allow Search). The picker lists Use Model once, and the form's model menu decides which function the call is written with and which fields it shows.
nonisolated enum ModelActions {
    static let primary = "askModel"

    static let choices: [ModelChoice] = [
        ModelChoice(name: "askModel", title: "Cloud"),
        ModelChoice(name: "askProModel", title: "Cloud Pro"),
        ModelChoice(name: "askDeviceModel", title: "On-Device"),
        ModelChoice(name: "askChatGPT", title: "ChatGPT"),
    ]

    static let title = "Use Model"
    static let summary = "Ask a language model using a prompt. Pick the model in the form: Cloud, Cloud Pro, On-Device or ChatGPT. Follow up opens a follow-up prompt to the model."

    static func includes(_ name: String) -> Bool {
        choices.contains { $0.name == name }
    }

    // Every model but the first is folded into the Use Model entry, so only that one is listed.
    static func isAlternate(_ name: String) -> Bool {
        name != primary && includes(name)
    }

    // The words people search by: the old Ask LLM name, and every model, since the other three are not listed on their own.
    static let searchTerms = ["ask llm", "llm", "use model", "language model", "apple intelligence", "ask cloud model", "ask cloud pro model", "ask on-device model", "ask chat gpt", "chatgpt", "openai", "on-device", "cloud pro"]
}
