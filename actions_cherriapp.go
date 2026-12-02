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
	// Read from a Shortcuts export of the Log Step action: the identifier is bundle.intent, and the one parameter's key is the Swift property name (message).
	actions["log"] = &actionDefinition{
		doc: selfDoc{
			title:       "Log Step",
			description: "Adds a line to the Cherri Shortcuts log, with the time it ran, without opening the app. Open the log in the app to see where a shortcut got to.",
			category:    "thirdparty",
			subcategory: "Cherri Shortcuts",
		},
		appIdentifier: cherriAppBundleIdentifier,
		identifier:    "LogStepIntent",
		appIntent:     cherriAppIntent("LogStepIntent"),
		parameters: []parameterDefinition{
			{
				name:      "message",
				key:       "message",
				validType: String,
			},
		},
	}

	// The parameter key is the Swift property name (shortcut), typed as a shortcut file in the app.
	// The input is a variable because a picked shortcut is passed through untouched, not converted.
	actions["getCherriCode"] = &actionDefinition{
		doc: selfDoc{
			title:       "Get Cherri Code",
			description: "Turns a shortcut back into readable Cherri code, so you can see how it works, edit it, or recompile it.",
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

	// The parameter key is the Swift property name (code). It opens the app, so there is no output to chain on.
	actions["editInCherri"] = &actionDefinition{
		doc: selfDoc{
			title:       "Edit in Cherri",
			description: "Opens Cherri Shortcuts with this Cherri code loaded in the editor, ready to edit and compile.",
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
		},
	}
}
