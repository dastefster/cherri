/*
 * Actions that belong to the Cherri Shortcuts iOS app (com.dastefster.CherriApp).
 * They only exist in the app's fork of the compiler: they name the app's own bundle
 * and signing team, so they mean nothing to anyone running the plain compiler.
 */

package main

const cherriAppTeamIdentifier = "B6A27JW462"
const cherriAppBundleIdentifier = "com.dastefster.CherriApp"
const cherriAppName = "Cherri Shortcuts"

// cherriAppIntent builds the descriptor shared by every Cherri Shortcuts action, varying only by its AppIntentIdentifier.
func cherriAppIntent(appIntentIdentifier string) appIntent {
	return appIntent{
		name:                cherriAppName,
		bundleIdentifier:    cherriAppBundleIdentifier,
		appIntentIdentifier: appIntentIdentifier,
		teamIdentifier:      cherriAppTeamIdentifier,
	}
}

func init() {
	// The app's LogLevel cases (raw values), registered here so the fork's changes stay out of action.go.
	enumerations["logLevel"] = []string{"info", "success", "warning", "error"}

	// The app's LogCondition raw values for Log If. The first one is "is", the Swift case is isEqual.
	enumerations["logCondition"] = []string{"is", "isNot", "contains", "doesNotContain", "beginsWith", "endsWith", "hasAnyValue", "doesNotHaveAnyValue"}

	// Read from a Shortcuts export of the Log Step action: the identifier is bundle.intent, and each parameter's key is the Swift property name (messages, level).
	// Level, title and includeDeviceDetails are optional because the app defaults them, so shortcuts compiled before they existed behave the same.
	actions["log"] = &actionDefinition{
		doc: selfDoc{
			title: "Log Step",
			description: "Records shortcut data in Cherri's developer log, with timestamps and selectable Info, Success, Warning, or Error levels. Log text, JSON, and other data to inspect execution and troubleshoot your shortcuts.\n\n" +
				"• Messages: What to log. Several messages are joined, one per line, into a single log entry.\n" +
				"• Level: Info, Success, Warning, or Error. Defaults to Info.\n" +
				"• Title: An optional heading shown above the message in the log. Titles are searchable.\n" +
				"• Attachments: Files or images to keep with the line. Images show as thumbnails, and any file can be opened from the log. Each file can be up to 25 MB, and the log keeps up to 150 MB of attachments in total, removing the oldest first.\n" +
				"• Include Device Details: Adds the iOS version, device, app version, network, battery, Low Power Mode, and thermal state to the entry. Off by default.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "LogStepIntent",
		appIntent:     cherriAppIntent("LogStepIntent"),
		parameters: []parameterDefinition{
			{
				// The app's parameter is a list (messages), and Logger's own export stores a one-item list as a plain string, so a single text compiles the same way.
				name:      "message",
				key:       "messages",
				validType: String,
			},
			{
				name:         "level",
				key:          "level",
				validType:    String,
				enum:         "logLevel",
				optional:     true,
				defaultValue: "info",
			},
			{
				// Added after Log Step shipped, so it is optional and shortcuts compiled without it behave the same.
				name:      "title",
				key:       "title",
				validType: String,
				optional:  true,
			},
			{
				// Also added later. Off by default: collecting device details is only worth doing when someone asks for it.
				name:         "includeDeviceDetails",
				key:          "includeDeviceDetails",
				validType:    Bool,
				optional:     true,
				defaultValue: false,
			},
			{
				// Last, because Cherri passes arguments by position and every older form of the action must keep meaning the same thing. A variable, since it holds a file or an image from an earlier action and is passed through untouched.
				name:      "attachments",
				key:       "attachments",
				validType: Variable,
				optional:  true,
			},
		},
	}

	// The conditional logger. Keys are the Swift property names. The compare value is required here even though the app hides it for the two "any value" conditions, because it sits in the middle of the sentence: pass "" there.
	// Then Messages come before the optional parameters, and the optional ones are ordered by how often they are wanted, since Cherri passes them by position.
	actions["logIf"] = &actionDefinition{
		doc: selfDoc{
			title: "Log If",
			description: "Logs only when a condition is met, like an If action for Cherri's developer log. Compare a value, then choose what to log when it matches and, if you like, what to log when it doesn't. A side with no messages logs nothing.\n" +
				"\n" +
				"• Input: The value to check.\n" +
				"• Condition: How to compare the input: is, is not, contains, does not contain, begins with, ends with, has any value, or does not have any value.\n" +
				"• Value: What to compare the input against. Not needed for the two \"any value\" conditions.\n" +
				"• Case Sensitive: On by default. Turn it off to ignore uppercase and lowercase when comparing.\n" +
				"• Messages: What to log. Several messages are joined, one per line, into a single log entry. There is one set for when the condition is met and one for when it isn't.\n" +
				"• Level and Title: Optional for each side. Level is Info, Success, Warning, or Error, and defaults to Info. A title is shown above the message in the log and is searchable.\n" +
				"• Attachments: Files or images to keep with the entry, whichever side logs. Images show as thumbnails, and any file can be opened from the log. Each file can be up to 25 MB, and the log keeps up to 150 MB of attachments in total, removing the oldest first.\n" +
				"• Include Device Details: Adds the iOS version, device, app version, network, battery, Low Power Mode, and thermal state to the entry. Off by default.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "LogIfIntent",
		appIntent:     cherriAppIntent("LogIfIntent"),
		parameters: []parameterDefinition{
			{
				name:      "input",
				key:       "input",
				validType: String,
			},
			{
				name:      "condition",
				key:       "condition",
				validType: String,
				enum:      "logCondition",
			},
			{
				name:      "comparisonValue",
				key:       "comparisonValue",
				validType: String,
			},
			{
				// Like Log Step's messages, the app's parameter is a list and a single text compiles as a one-item list.
				name:      "thenMessages",
				key:       "thenMessages",
				validType: String,
			},
			{
				// Nothing here means nothing is logged when the condition fails.
				name:      "otherwiseMessages",
				key:       "otherwiseMessages",
				validType: String,
				optional:  true,
			},
			{
				name:         "thenLevel",
				key:          "thenLevel",
				validType:    String,
				enum:         "logLevel",
				optional:     true,
				defaultValue: "info",
			},
			{
				name:         "otherwiseLevel",
				key:          "otherwiseLevel",
				validType:    String,
				enum:         "logLevel",
				optional:     true,
				defaultValue: "info",
			},
			{
				// On by default, like Shortcuts' own If.
				name:         "caseSensitive",
				key:          "caseSensitive",
				validType:    Bool,
				optional:     true,
				defaultValue: true,
			},
			{
				name:      "thenTitle",
				key:       "thenTitle",
				validType: String,
				optional:  true,
			},
			{
				name:      "otherwiseTitle",
				key:       "otherwiseTitle",
				validType: String,
				optional:  true,
			},
			{
				name:         "includeDeviceDetails",
				key:          "includeDeviceDetails",
				validType:    Bool,
				optional:     true,
				defaultValue: false,
			},
			{
				// Last because Cherri passes arguments by position, so anything added after the older parameters keeps every saved shortcut compiling. One list for both sides: the files describe the moment being logged, not the branch.
				name:      "attachments",
				key:       "attachments",
				validType: Variable,
				optional:  true,
			},
		},
	}

	// The parameter key is the Swift property name (shortcut), typed as a shortcut file in the app.
	// The input is a variable because a picked shortcut is passed through untouched, not converted.
	actions["getCherriCode"] = &actionDefinition{
		doc: selfDoc{
			title:       "Get Cherri Code",
			description: "Unlock the inner workings of your shortcuts. Convert any shortcut into readable Cherri code, exposing its complete structure and logic for inspection and development like never before.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "GetCherriCodeIntent",
		appIntent:     cherriAppIntent("GetCherriCodeIntent"),
		parameters: []parameterDefinition{
			{
				name:      "shortcut",
				key:       "shortcut",
				validType: Variable,
			},
		},
		outputType: String,
	}

	// The parameter key is the Swift property name (shortcut), a shortcut file. Pick one with getShortcuts() and chooseFromList(): getShortcuts() fed in directly does not mean the running shortcut (phone test, 2026-12-02).
	// It opens the app, so there is no output to chain on.
	actions["editShortcutInCherri"] = &actionDefinition{
		doc: selfDoc{
			title:       "Edit Shortcut in Cherri",
			description: "Imports an existing shortcut into Cherri, converting it into Cherri code and opening it directly in the editor. Select a shortcut using Get My Shortcuts and Choose from List. To open code you already have as text, use Edit in Cherri.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "EditShortcutInCherriIntent",
		appIntent:     cherriAppIntent("EditShortcutInCherriIntent"),
		parameters: []parameterDefinition{
			{
				name:      "shortcut",
				key:       "shortcut",
				validType: Variable,
			},
			{
				// Shortcuts shows this toggle on both Edit actions because they bring the app forward. On by default, like Shortcuts.
				name:         "openWhenRun",
				key:          "OpenWhenRun",
				validType:    Bool,
				optional:     true,
				defaultValue: true,
			},
		},
	}

	// The parameter key is the Swift property name (code). It opens the app, so there is no output to chain on.
	actions["editInCherri"] = &actionDefinition{
		doc: selfDoc{
			title:       "Edit in Cherri",
			description: "Master your Cherri code in the editor. Opens Cherri Shortcuts with your code loaded and ready to edit and compile. To open a whole shortcut, use Edit Shortcut in Cherri.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "EditInCherriIntent",
		appIntent:     cherriAppIntent("EditInCherriIntent"),
		parameters: []parameterDefinition{
			{
				name:      "code",
				key:       "code",
				validType: String,
			},
			{
				// Shortcuts shows this toggle on both Edit actions because they bring the app forward. On by default, like Shortcuts.
				name:         "openWhenRun",
				key:          "OpenWhenRun",
				validType:    Bool,
				optional:     true,
				defaultValue: true,
			},
		},
	}

	// The parameter key is the Swift property name (request). It runs without opening the app, and the prompt it returns is built inside the app, so the instructions never live in the shortcut.
	actions["getCherriAIPrompt"] = &actionDefinition{
		doc: selfDoc{
			title:       "Get Cherri AI Prompt",
			description: "Equips an AI model with the context it needs to write Cherri code. Pair it with a natural-language request and a compatible AI model action to unlock a new level of shortcut creation.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "GetCherriAIPromptIntent",
		appIntent:     cherriAppIntent("GetCherriAIPromptIntent"),
		parameters: []parameterDefinition{
			{
				name:      "request",
				key:       "request",
				validType: String,
			},
		},
		outputType: String,
	}

	// The parameter key is the Swift property name (code). It runs without opening the app and returns a signed shortcut file, so the result is a variable like other file results.
	actions["makeShortcutFromCherriCode"] = &actionDefinition{
		doc: selfDoc{
			title:       "Make Shortcut from Cherri Code",
			description: "Compiles Cherri code and signs it, then gives you back a shortcut file ready to run.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "MakeShortcutFromCherriCodeIntent",
		appIntent:     cherriAppIntent("MakeShortcutFromCherriCodeIntent"),
		parameters: []parameterDefinition{
			{
				name:      "code",
				key:       "code",
				validType: String,
			},
		},
		outputType: Variable,
	}
}
