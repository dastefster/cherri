/*
 * Copyright (c) Cherri
 */

package main

// Actions from the Claude app (com.anthropic.claude), read from a Shortcuts export of each one.
const (
	claudeBundleIdentifier = "com.anthropic.claude"
	claudeTeamIdentifier   = "Q6L2SF6YDW"
	claudeAppName          = "Claude"
)

// claudeAction defines a Claude action, keeping the identifier and descriptor from drifting apart.
func claudeAction(title, description, intentIdentifier string, parameters []parameterDefinition) *actionDefinition {
	return &actionDefinition{
		doc: selfDoc{
			title:       title,
			description: description,
			category:    "thirdparty",
			subcategory: claudeAppName,
		},
		appIdentifier: claudeBundleIdentifier,
		identifier:    intentIdentifier,
		appIntent: appIntent{
			name:                claudeAppName,
			bundleIdentifier:    claudeBundleIdentifier,
			appIntentIdentifier: intentIdentifier,
			teamIdentifier:      claudeTeamIdentifier,
		},
		parameters: parameters,
	}
}

func init() {
	// The identifier really is the name of the app's extension, not "AskClaudeIntent".
	actions["askClaude"] = claudeAction(
		"Ask Claude",
		"Sends `message` to Claude and returns the answer as text. Needs the Claude app.\n\nThe answer also pops up on screen. Set `showWhenRun` to false to only pass it on to the next action.",
		"ClaudeAppIntentsExtension",
		[]parameterDefinition{
			{name: "message", validType: String, key: "message"},
			{name: "showWhenRun", validType: Bool, key: "ShowWhenRun", defaultValue: true, optional: true},
		},
	)

	actions["analyzePhotoWithClaude"] = claudeAction(
		"Analyze Photo with Claude",
		"Opens the camera in the Claude app, so you can take a photo and ask about it. Needs the Claude app.",
		"ClaudeCameraCaptureIntent",
		nil,
	)
}
