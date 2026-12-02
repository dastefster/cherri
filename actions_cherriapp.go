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
}
