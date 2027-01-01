/*
 * Copyright (c) Cherri
 *
 * Modified for Cherri Shortcuts by Stefan Hottel. First changed on 2026-10-15, last changed on 2027-01-01.
 */

package main

import (
	"encoding/base64"
	"fmt"
	"maps"
	"os"
	"reflect"
	"regexp"
	"slices"
	"strings"

	"github.com/electrikmilk/args-parser"
	"github.com/google/uuid"
)

const SetVariableIdentifier = "is.workflow.actions.setvariable"
const AppendVariableIdentifier = "is.workflow.actions.appendvariable"

var weekdays = []string{"monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"}

var fileLabelsMap = map[string]int{
	"red":    6,
	"orange": 7,
	"yellow": 5,
	"green":  2,
	"blue":   4,
	"purple": 3,
	"gray":   1,
}

var toggleAlarmIntent = appIntent{
	name:                "Clock",
	bundleIdentifier:    "com.apple.clock",
	appIntentIdentifier: "ToggleAlarmIntent",
}

var createShortcutiCloudLinkIntent = appIntent{
	name:                "Shortcuts",
	bundleIdentifier:    "com.apple.shortcuts",
	appIntentIdentifier: "CreateShortcutiCloudLinkAction",
}

var setMultitaskingModeIntent = appIntent{
	name:                "ShortcutsActions",
	bundleIdentifier:    "com.apple.ShortcutsActions",
	appIntentIdentifier: "SetMultitaskingModeAction",
}

var getOrientationIntent = appIntent{
	name:                "ShortcutsActions",
	bundleIdentifier:    "com.apple.ShortcutsActions",
	appIntentIdentifier: "GetOrientationAction",
}

var setSilentModeIntent = appIntent{
	name:                "ShortcutsActions",
	bundleIdentifier:    "com.apple.ShortcutsActions",
	appIntentIdentifier: "SetSilentModeAction",
}

var generateImageIntent = appIntent{
	name:                "Playground",
	bundleIdentifier:    "com.apple.GenerativePlaygroundApp",
	appIntentIdentifier: "GenerateImageIntent",
}

var openVisualIntelligenceIntent = appIntent{
	name:                "Siri",
	bundleIdentifier:    "com.apple.siri",
	appIntentIdentifier: "VisualIntelligenceCameraLaunch",
}

// imagePlaygroundStyle is one entry of Create Image's Style menu, as Shortcuts stores it.
type imagePlaygroundStyle struct {
	identifier string
	title      string
	// Styles from before iOS 27 keep their title as plain text. From iOS 27 it is a localized {"key": ...} dictionary.
	legacy bool
}

// imagePlaygroundStyles maps the names Cherri accepts to the style each one writes. Read from the iOS 27 Create Image
// action's Style menu, which lists exactly these six. Animation is the menu's default, so it is written by leaving style out.
var imagePlaygroundStyles = map[string]imagePlaygroundStyle{
	"any":          {identifier: "any", title: "Any Style"},
	"genmoji":      {identifier: "emoji", title: "Genmoji"},
	"illustration": {identifier: "illustration", title: "Illustration"},
	"sketch":       {identifier: "sketch", title: "Sketch"},
	"chatgpt":      {identifier: "z_external_provider_com.apple.gms.GenerativePartnerPrototypeExtension.GenerativePartnerPrototypeIntentChatGPT", title: "ChatGPT"},
	"animation":    {identifier: "animation", title: "Animation", legacy: true},
}

// imagePlaygroundStyleValue is the style dictionary Shortcuts expects for the style named.
func imagePlaygroundStyleValue(name string) map[string]any {
	var style = imagePlaygroundStyles[name]
	if style.legacy {
		return map[string]any{"identifier": style.identifier, "title": style.title, "subtitle": style.title}
	}

	return map[string]any{
		"identifier": style.identifier,
		"title":      map[string]any{"key": style.title},
		"subtitle":   map[string]any{"key": style.title},
	}
}

// imagePlaygroundStyleName is the reverse: the name Cherri uses for the style identifier found in a shortcut.
func imagePlaygroundStyleName(identifier string) (name string, found bool) {
	for styleName, style := range imagePlaygroundStyles {
		if style.identifier == identifier {
			return styleName, true
		}
	}
	return "", false
}

// actions is the data structure that determines every action the compiler knows about.
// The key determines the identifier of the identifier that must be used in the syntax, it's value defines its behavior, etc. using an actionDefinition.
var actions = map[string]*actionDefinition{
	"createAlarm": {
		doc: selfDoc{
			title:       "Create Alarm",
			description: "Creates an alarm at a specific time with a name, snooze allowance, and applicable weekdays.",
			category:    "calendar",
			subcategory: "Alarms",
		},
		appIdentifier: "com.apple.mobiletimer-framework",
		identifier:    "MobileTimerIntents.MTCreateAlarmIntent",
		parameters: []parameterDefinition{
			{
				name:      "name",
				validType: String,
				key:       "name",
			},
			{
				name:      "time",
				validType: String,
				key:       "dateComponents",
			},
			{
				name:         "allowsSnooze",
				validType:    Bool,
				key:          "allowsSnooze",
				defaultValue: true,
				optional:     true,
			},
			{
				name:      "repeatWeekdays",
				validType: Arr,
				optional:  true,
			},
		},
		appIntent: appIntent{
			name:                "Clock",
			bundleIdentifier:    "com.apple.clock",
			appIntentIdentifier: "CreateAlarmIntent",
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			if len(args) < 4 {
				return
			}

			var repeatDays, _ = getArgValue(args[3]).([]interface{})
			for _, day := range repeatDays {
				if !slices.Contains(weekdays, strings.ToLower(day.(string))) {
					parserError(fmt.Sprintf("Invalid repeat weekday for alarm '%s'", day))
				}
			}
		},
		appendParamsFunc: func(args []actionArgument) (params map[string]any) {
			if len(args) < 4 || args[3].valueType == Nil {
				return
			}

			var repeatDays, _ = getArgValue(args[3]).([]interface{})
			var repeats []map[string]any
			for _, day := range repeatDays {
				var dayStr = day.(string)
				var dayLower = strings.ToLower(dayStr)
				var dayCap = capitalize(dayStr)

				repeats = append(repeats, map[string]any{
					"identifier": dayLower,
					"value":      dayLower,
					"title": map[string]string{
						"key": dayCap,
					},
					"subtitle": map[string]string{
						"key": dayCap,
					},
				})
			}

			return map[string]any{
				"repeats": repeats,
			}
		},
	},
	"deleteAlarm": {
		doc: selfDoc{
			title:       "Delete Alarm",
			description: "Deletes an alarm.",
			category:    "calendar",
			subcategory: "Alarms",
		},
		appIdentifier: "com.apple.clock",
		identifier:    "DeleteAlarmIntent",
		appIntent: appIntent{
			name:                "Clock",
			bundleIdentifier:    "com.apple.clock",
			appIntentIdentifier: "DeleteAlarmIntent",
		},
		parameters: []parameterDefinition{
			{
				name:      "alarm",
				validType: Variable,
				key:       "entities",
			},
		},
	},
	"turnOnAlarm": {
		doc: selfDoc{
			title:       "Turn On Alarm",
			description: "Turn on an alarm.",
			category:    "calendar",
			subcategory: "Alarms",
		},
		appIdentifier: "com.apple.mobiletimer-framework",
		identifier:    "MobileTimerIntents.MTToggleAlarmIntent",
		appIntent:     toggleAlarmIntent,
		parameters: []parameterDefinition{
			{
				name:      "alarm",
				validType: Variable,
				key:       "alarm",
			},
			{
				name:         "showWhenRun",
				validType:    Bool,
				key:          "ShowWhenRun",
				defaultValue: true,
				optional:     true,
			},
		},
		appendParams: map[string]any{
			"state": 1,
		},
		defaultAction: true,
	},
	"turnOffAlarm": {
		doc: selfDoc{
			title:       "Turn Off Alarm",
			description: "Turn off an alarm.",
			category:    "calendar",
			subcategory: "Alarms",
		},
		appIdentifier: "com.apple.mobiletimer-framework",
		identifier:    "MobileTimerIntents.MTToggleAlarmIntent",
		appIntent:     toggleAlarmIntent,
		parameters: []parameterDefinition{
			{
				name:      "alarm",
				validType: Variable,
				key:       "alarm",
			},
			{
				name:         "showWhenRun",
				validType:    Bool,
				key:          "ShowWhenRun",
				defaultValue: true,
				optional:     true,
			},
		},
		appendParams: map[string]any{
			"state": 0,
		},
	},
	"toggleAlarm": {
		doc: selfDoc{
			title:       "Toggle Alarm",
			description: "Toggle an alarm.",
			category:    "calendar",
			subcategory: "Alarms",
		},
		parameters: []parameterDefinition{
			{
				name:      "alarm",
				validType: Variable,
				key:       "alarm",
			},
			{
				name:         "showWhenRun",
				validType:    Bool,
				key:          "ShowWhenRun",
				defaultValue: true,
				optional:     true,
			},
		},
		appIntent: toggleAlarmIntent,
		appendParams: map[string]any{
			"operation": "Toggle",
		},
	},
	"emailAddress": {
		doc: selfDoc{
			title:       "Email Address",
			description: "Create an email address value.",
			category:    "contacts",
			subcategory: "Email",
		},
		identifier: "email",
		parameters: []parameterDefinition{
			{
				name:      "email",
				validType: String,
				infinite:  true,
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			checkContactRows(args, "an email address")
		},
		makeParams: func(args []actionArgument) map[string]any {
			if isVariableArgument(args[0]) {
				return map[string]any{
					"WFEmailAddress": argumentValue(args, 0),
				}
			}

			return map[string]any{
				"WFEmailAddress": contactValue(emailAddress, args),
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompContactValue(action, "WFEmailAddress", emailAddress)
		},
	},
	"phoneNumber": {
		doc: selfDoc{
			title:       "Phone Number",
			description: "Create a phone number value.",
			category:    "contacts",
			subcategory: "Phone",
		},
		parameters: []parameterDefinition{
			{
				name:      "number",
				validType: String,
				infinite:  true,
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			checkContactRows(args, "a phone number")
		},
		makeParams: func(args []actionArgument) map[string]any {
			if isVariableArgument(args[0]) {
				return map[string]any{
					"WFPhoneNumber": argumentValue(args, 0),
				}
			}

			return map[string]any{
				"WFPhoneNumber": contactValue(phoneNumber, args),
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompContactValue(action, "WFPhoneNumber", phoneNumber)
		},
	},
	"newContact": {
		doc: selfDoc{
			title:       "Add New Contact",
			description: "Create a new contact.",
			category:    "contacts",
		},
		identifier: "addnewcontact",
		parameters: []parameterDefinition{
			{
				name:      "firstName",
				validType: String,
				key:       "WFContactFirstName",
			},
			{
				name:      "lastName",
				validType: String,
				key:       "WFContactLastName",
			},
			{
				name:      "phoneNumber",
				validType: String,
			},
			{
				name:      "emailAddress",
				validType: String,
			},
			{
				name:      "company",
				validType: String,
				key:       "WFContactCompany",
			},
			{
				name:      "notes",
				validType: String,
				key:       "WFContactNotes",
			},
			{
				name:         "prompt",
				validType:    Bool,
				key:          "ShowWhenRun",
				defaultValue: false,
				optional:     true,
			},
		},
		decomp: decompNewContact,
		check: func(args []actionArgument, _ *actionDefinition) {
			for i, what := range map[int]string{2: "a phone number", 3: "an email address"} {
				if len(args) > i {
					checkContactRows(args[i:i+1], what)
				}
			}
		},
		appendParamsFunc: func(args []actionArgument) (params map[string]any) {
			params = make(map[string]any)
			if len(args) >= 3 {
				if isVariableArgument(args[2]) {
					params["WFContactPhoneNumbers"] = argumentValue(args, 2)
				} else {
					params["WFContactPhoneNumbers"] = contactValue(phoneNumber, []actionArgument{args[2]})
				}
			}

			if len(args) >= 4 {
				if isVariableArgument(args[3]) {
					params["WFContactEmails"] = argumentValue(args, 3)
				} else {
					params["WFContactEmails"] = contactValue(emailAddress, []actionArgument{args[3]})
				}
			}

			return
		},
	},
	"labelFile": {
		doc: selfDoc{
			title:       "Label File",
			description: "Label a file.",
			category:    "documents",
			subcategory: "Files & Folders",
		},
		identifier: "file.label",
		decomp: func(action *ShortcutAction) (arguments []string) {
			arguments = []string{decompValue(action.WFWorkflowActionParameters["WFInput"])}
			var stored = action.WFWorkflowActionParameters["WFLabelColorNumber"]
			for color, number := range fileLabelsMap {
				if fmt.Sprint(stored) == fmt.Sprint(number) {
					return append(arguments, fmt.Sprintf("\"%s\"", color))
				}
			}
			if isReferenceOrText(stored) {
				return append(arguments, decompValue(stored))
			}
			// Red is what Shortcuts shows when no color was picked.
			return append(arguments, `"red"`)
		},
		parameters: []parameterDefinition{
			{
				name:      "file",
				validType: Variable,
				key:       "WFInput",
			},
			{
				name:      "color",
				validType: String,
				optional:  false,
				enum:      "fileLabel",
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) == 0 {
				return map[string]any{}
			}

			// A color held in a variable or asked for each time has no number to look up, so it's passed through as it is.
			var color, isText = getArgValue(args[1]).(string)
			if !isText {
				return map[string]any{
					"WFLabelColorNumber": variableValue(args[1].value.(varValue)),
				}
			}

			return map[string]any{
				"WFLabelColorNumber": fileLabelsMap[strings.ToLower(color)],
			}
		},
	},
	"filterFiles": {
		doc: selfDoc{
			title:       "Filter Files",
			description: "Narrow down a list of files, optionally with a 'where' filter.",
			category:    "documents",
			subcategory: "Files & Folders",
		},
		identifier: "filter.files",
		parameters: []parameterDefinition{
			{
				name:      "files",
				validType: Variable,
				key:       "WFContentItemInputParameter",
			},
			{
				name:      "limit",
				validType: Integer,
				key:       "WFContentItemLimitNumber",
				optional:  true,
			},
			{
				name:      "sortBy",
				validType: String,
				key:       "WFContentItemSortProperty",
				enum:      "filesSortBy",
				optional:  true,
			},
			{
				name:      "orderBy",
				validType: String,
				key:       "WFContentItemSortOrder",
				enum:      "fileOrderings",
				optional:  true,
			},
		},
	},
	"getPDFText": {
		doc: selfDoc{
			title:       "Get PDF Text",
			description: "Get text from PDF.",
			category:    "pdf",
		},
		identifier: "gettextfrompdf",
		parameters: []parameterDefinition{
			{
				name:      "pdfFile",
				validType: Variable,
				key:       "WFInput",
			},
			{
				name:         "richText",
				validType:    Bool,
				defaultValue: false,
				optional:     true,
				decomp: func(action *ShortcutAction) string {
					if action.WFWorkflowActionParameters["WFGetTextFromPDFTextType"] == "Rich Text" {
						return "true"
					}
					return ""
				},
			},
			{
				name:         "combinePages",
				validType:    Bool,
				key:          "WFCombinePages",
				defaultValue: true,
				optional:     true,
			},
			{
				name:      "headerText",
				validType: String,
				key:       "WFGetTextFromPDFPageHeader",
				optional:  true,
			},
			{
				name:      "footerText",
				validType: String,
				key:       "WFGetTextFromPDFPageFooter",
				optional:  true,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) == 0 {
				return map[string]any{}
			}

			if len(args) > 1 {
				var richText, _ = getArgValue(args[1]).(bool)
				if richText {
					return map[string]any{
						"WFGetTextFromPDFTextType": "Rich Text",
					}
				}
			}

			return map[string]any{
				"WFGetTextFromPDFTextType": "Text",
			}
		},
	},
	"containsText": {
		doc: selfDoc{
			title:       "Contains Text",
			description: "Uses Match Text to check if text is within subject.",
			category:    "text",
			subcategory: "Text Editing",
		},
		identifier: "text.match",
		parameters: []parameterDefinition{
			{
				name:      "subject",
				validType: String,
				key:       "text",
			},
			{
				name:      "text",
				key:       "WFMatchTextPattern",
				validType: String,
			},
			{
				name:         "caseSensitive",
				validType:    Bool,
				key:          "WFMatchTextCaseSensitive",
				defaultValue: true,
				optional:     true,
			},
		},
		// The text used to get a "^" in front, which matches only at the very start, so this said no to text in the middle.
	},
	"getFileFromFolder": {
		doc: selfDoc{
			title:       "Get File From Folder",
			description: "Get a file from a folder. Prepend path with a `~` to access the home folder on macOS.",
			category:    "documents",
			subcategory: "Files & Folders",
		},
		identifier: "documentpicker.open",
		parameters: []parameterDefinition{
			{
				name:      "folder",
				validType: String,
			},
			{
				name:      "path",
				validType: String,
				key:       "WFGetFilePath",
			},
			{
				name:         "errorIfNotFound",
				validType:    Bool,
				key:          "WFFileErrorIfNotFound",
				defaultValue: true,
				optional:     true,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) == 0 {
				return map[string]any{}
			}
			if _, isText := getArgValue(args[0]).(string); !isText {
				parserError("The folder has to be written out. Shortcuts can't take a variable here.")
			}
			var folderPath = getArgValue(args[0])
			var pathParts = strings.Split(folderPath.(string), "/")
			var fileLocationType = pathParts[0]

			var filename = end(pathParts)
			slices.Delete(pathParts, 0, len(pathParts)-1)
			folderPath = strings.Trim(strings.Join(pathParts, "/"), "/")
			var fileLocation = map[string]any{
				"relativeSubpath": folderPath,
			}

			if fileLocationType == "~" {
				fileLocation["WFFileLocationType"] = "Home"
			}

			return map[string]any{
				"WFFile": map[string]any{
					"fileLocation": fileLocation,
					"filename":     filename,
					"displayName":  filename,
				},
			}
		},
	},
	"splitText": {
		doc: selfDoc{
			title:       "Split Text",
			description: "Split text by a separator.",
			category:    "text",
			subcategory: "Text Editing",
		},
		identifier: "text.split",
		parameters: []parameterDefinition{
			{
				name:      "text",
				key:       "text",
				validType: String,
			},
			{
				name:         "separator",
				validType:    String,
				defaultValue: "\n",
			},
		},
		appendParamsFunc: textParts,
		decomp:           decompTextParts,
		outputType:       Arr,
	},
	"joinText": {
		doc: selfDoc{
			title:       "Join Text",
			description: "Join text by a combiner.",
			category:    "text",
			subcategory: "Text Editing",
		},
		identifier: "text.combine",
		parameters: []parameterDefinition{
			{
				name:      "text",
				key:       "text",
				validType: Variable,
			},
			{
				name:         "glue",
				validType:    String,
				defaultValue: "\n",
			},
		},
		appendParamsFunc: textParts,
		decomp:           decompTextParts,
		outputType:       String,
	},
	"url": {
		doc: selfDoc{
			title:       "URL",
			description: "Create a URL value.",
			category:    "web",
			subcategory: "URLs",
		},
		parameters: []parameterDefinition{
			{
				name:      "url",
				validType: String,
				infinite:  true,
			},
		},
		makeParams: func(args []actionArgument) map[string]any {
			var urlItems []any
			for _, item := range args {
				urlItems = append(urlItems, paramValue(item, String))
			}

			return map[string]any{
				"Show-WFURLActionURL": true,
				"WFURLActionURL":      urlItems,
			}
		},
		decomp: decompInfiniteURLAction,
	},
	"addToReadingList": {
		doc: selfDoc{
			title:       "Add to Reading List",
			description: "Add a link to the reading list.",
			category:    "web",
			subcategory: "Safari",
		},
		identifier: "readinglist",
		parameters: []parameterDefinition{
			{
				name:      "url",
				validType: String,
				infinite:  true,
			},
		},
		makeParams: func(args []actionArgument) map[string]any {
			var urlItems []any
			for _, item := range args {
				urlItems = append(urlItems, paramValue(item, String))
			}

			return map[string]any{
				"Show-WFURLActionURL": true,
				"WFURL":               urlItems,
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			// The compiler writes a list here, and Shortcuts a single link.
			switch links := action.WFWorkflowActionParameters["WFURL"].(type) {
			case nil:
				return []string{`""`}
			case []interface{}:
				for _, link := range links {
					arguments = append(arguments, decompValue(link))
				}
			default:
				arguments = []string{decompValue(links)}
			}
			return
		},
	},
	"prompt": {
		doc: selfDoc{
			title:       "Ask for Input",
			description: "Ask for input with prompt, with optional inputType and defaultValue.",
			category:    "basic",
			subcategory: "Notifications",
		},
		identifier: "ask",
		parameters: []parameterDefinition{
			{
				name:      "prompt",
				validType: String,
				key:       "WFAskActionPrompt",
			},
			{
				name:         "inputType",
				validType:    String,
				key:          "WFInputType",
				enum:         "inputType",
				optional:     true,
				defaultValue: "Text",
			},
			{
				name:      "defaultValue",
				validType: String,
				key:       "WFAskActionDefaultAnswer",
				optional:  true,
			},
			{
				name:         "multiline",
				validType:    Bool,
				key:          "WFAllowsMultilineText",
				optional:     true,
				defaultValue: true,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) < 3 || args[2].valueType == Nil {
				return map[string]any{}
			}
			var defaultAnswer = map[string]any{
				"WFAskActionDefaultAnswer": argumentValue(args, 2),
			}
			if getArgValue(args[1]) == "Number" {
				defaultAnswer["WFAskActionDefaultAnswerNumber"] = paramValue(args[2], Integer)
			}

			return defaultAnswer
		},
	},
	"openApp": {
		doc: selfDoc{
			title:       "Open App",
			description: "Open an app.",
			category:    "device",
			subcategory: "Apps",
		},
		defaultAction: true,
		parameters: []parameterDefinition{
			{
				name:      "appID",
				validType: String,
				key:       "WFAppIdentifier",
			},
		},
		check: func(args []actionArgument, definition *actionDefinition) {
			replaceAppIDs(args, definition)
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if args[0].valueType == Variable {
				return map[string]any{
					"WFSelectedApp": argumentValue(args, 0),
				}
			}

			return map[string]any{
				"WFSelectedApp": map[string]any{
					"BundleIdentifier": argumentValue(args, 0),
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFAppIdentifier", action)
		},
	},
	"hideApp": {
		doc: selfDoc{
			title:       "Hide App",
			description: "Hide an app.",
			category:    "device",
			subcategory: "Apps",
		},
		identifier:    "hide.app",
		defaultAction: true,
		parameters: []parameterDefinition{
			{
				name:      "appID",
				validType: String,
			},
		},
		check: func(args []actionArgument, definition *actionDefinition) {
			replaceAppIDs(args, definition)
		},
		makeParams: func(args []actionArgument) map[string]any {
			if args[0].valueType == Variable {
				return map[string]any{
					"WFApp": argumentValue(args, 0),
				}
			}

			return map[string]any{
				"WFApp": map[string]any{
					"BundleIdentifier": argumentValue(args, 0),
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFApp", action)
		},
	},
	"hideAllApps": {
		doc: selfDoc{
			title:       "Hide Apps",
			description: "Hide multiple apps. Allows exception.",
			category:    "device",
			subcategory: "Apps",
		},
		identifier: "hide.app",
		parameters: []parameterDefinition{
			{
				name:      "except",
				validType: String,
				optional:  true,
				infinite:  true,
			},
		},
		check:      replaceAppIDs,
		makeParams: makeAllAppsAction,
		appendParams: map[string]any{
			"WFHideAppMode": "All Apps",
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFAppsExcept", action)
		},
	},
	"quitApp": {
		doc: selfDoc{
			title:       "Quit App",
			description: "Quit an app.",
			category:    "device",
			subcategory: "Apps",
		},
		identifier:    "quit.app",
		defaultAction: true,
		parameters: []parameterDefinition{
			{
				name:      "appID",
				validType: String,
			},
		},
		check: func(args []actionArgument, definition *actionDefinition) {
			replaceAppIDs(args, definition)
		},
		makeParams: func(args []actionArgument) map[string]any {
			if args[0].valueType == Variable {
				return map[string]any{
					"WFApp": argumentValue(args, 0),
				}
			}

			return map[string]any{
				"WFApp": map[string]any{
					"BundleIdentifier": argumentValue(args, 0),
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFApp", action)
		},
	},
	"quitAllApps": {
		doc: selfDoc{
			title:       "Quit All Apps",
			description: "Quits all apps. Allows exceptions.",
			category:    "device",
			subcategory: "Apps",
		},
		identifier: "quit.app",
		parameters: []parameterDefinition{
			{
				name:      "except",
				validType: String,
				optional:  true,
				infinite:  true,
			},
		},
		check:      replaceAppIDs,
		makeParams: makeAllAppsAction,
		appendParams: map[string]any{
			"WFQuitAppMode": "All Apps",
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFAppsExcept", action)
		},
	},
	"killApp": {
		doc: selfDoc{
			title:       "Kill App",
			description: "Kill an app.",
			warning:     "This will not ask to save changes!",
			category:    "device",
			subcategory: "Apps",
		},
		identifier: "quit.app",
		parameters: []parameterDefinition{
			{
				name:      "appID",
				validType: String,
			},
		},
		check: func(args []actionArgument, definition *actionDefinition) {
			replaceAppIDs(args, definition)
		},
		makeParams: func(args []actionArgument) (params map[string]any) {
			params = make(map[string]any)

			params["WFAskToSaveChanges"] = false

			if args[0].valueType == Variable {
				params["WFApp"] = argumentValue(args, 0)
				return
			}

			params["WFApp"] = map[string]any{
				"BundleIdentifier": argumentValue(args, 0),
			}

			return
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFApp", action)
		},
	},
	"killAllApps": {
		doc: selfDoc{
			title:       "Kill All Apps",
			description: "Kills all apps. Allows exceptions.",
			warning:     "This will quit all the apps running on the device without asking to save changes!",
			category:    "device",
			subcategory: "Apps",
		},
		identifier: "quit.app",
		parameters: []parameterDefinition{
			{
				name:      "except",
				validType: String,
				optional:  true,
				infinite:  true,
			},
		},
		check: replaceAppIDs,
		appendParams: map[string]any{
			"WFQuitAppMode":      "All Apps",
			"WFAskToSaveChanges": false,
		},
		makeParams: makeAllAppsAction,
		decomp: func(action *ShortcutAction) (arguments []string) {
			return decompAppAction("WFAppsExcept", action)
		},
	},
	"splitApps": {
		doc: selfDoc{
			title:       "Split Apps",
			description: "Split apps across the screen.",
			category:    "device",
			subcategory: "Apps",
		},
		identifier: "splitscreen",
		parameters: []parameterDefinition{
			{
				name:      "firstAppID",
				validType: String,
			},
			{
				name:      "secondAppID",
				validType: String,
			},
			{
				name:         "ratio",
				key:          "WFAppRatio",
				validType:    String,
				optional:     true,
				enum:         "appSplitRatio",
				defaultValue: "half",
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			if args[0].valueType != Variable {
				args[0].value = replaceAppID(getArgValue(args[0]).(string))
			}
			if args[1].valueType != Variable {
				args[1].value = replaceAppID(getArgValue(args[1]).(string))
			}
			if len(args) > 2 {
				if args[2].valueType == Variable {
					return
				}
				switch args[2].value {
				case "half":
					args[2].value = "½ + ½"
				case "thirdByTwo":
					args[2].value = "⅓ + ⅔"
				}
			}
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			var params = make(map[string]any)
			if args[0].valueType == Variable {
				params["WFPrimaryAppIdentifier"] = argumentValue(args, 0)
			} else {
				params["WFPrimaryAppIdentifier"] = map[string]any{
					"BundleIdentifier": argumentValue(args, 0),
				}
			}

			if args[1].valueType == Variable {
				params["WFSecondaryAppIdentifier"] = argumentValue(args, 1)
			} else {
				params["WFSecondaryAppIdentifier"] = map[string]any{
					"BundleIdentifier": argumentValue(args, 1),
				}
			}

			return params
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			for _, key := range []string{"WFPrimaryAppIdentifier", "WFSecondaryAppIdentifier"} {
				var app = decompAppAction(key, action)
				if len(app) == 0 {
					app = []string{`""`}
				}
				arguments = append(arguments, app[0])
			}
			var ratio = action.WFWorkflowActionParameters["WFAppRatio"]
			if ratio == "⅓ + ⅔" {
				arguments = append(arguments, `"thirdByTwo"`)
			} else if isReferenceOrText(ratio) {
				arguments = append(arguments, decompValue(ratio))
			}

			return
		},
	},
	"openShortcut": {
		doc: selfDoc{
			title:       "Open Shortcut",
			description: "Open a shortcut in the Shortcuts app.",
			category:    "shortcuts",
		},
		appIdentifier: "com.apple.shortcuts",
		identifier:    "OpenWorkflowAction",
		parameters: []parameterDefinition{
			{
				name:      "shortcutName",
				validType: String,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{
				"target": map[string]any{
					"title": argumentValue(args, 0),
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			// Only the shape runSelf itself writes can be read back; anything else just has no argument to show.
			if workflow, isMap := action.WFWorkflowActionParameters["target"].(map[string]interface{}); isMap {
				if title, hasTitle := workflow["title"].(map[string]interface{}); hasTitle && title["key"] != nil {
					arguments = append(arguments, decompValue(title["key"]))
				} else if workflow["title"] != nil {
					arguments = append(arguments, decompValue(workflow["title"]))
				}
			}
			if len(arguments) == 0 {
				arguments = append(arguments, `""`)
			}
			return
		},
	},
	"runSelf": {
		doc: selfDoc{
			title:       "Run Self",
			description: "Run the current Shortcut with optional output.",
			category:    "shortcuts",
		},
		identifier: "runworkflow",
		parameters: []parameterDefinition{
			{
				name:      "output",
				key:       "WFInput",
				validType: Variable,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) == 0 {
				return map[string]any{
					"isSelf": true,
				}
			}

			return map[string]any{
				"WFWorkflow": map[string]any{
					"workflowIdentifier": uuid.New().String(),
					"isSelf":             true,
					"workflowName":       workflowName,
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			if action.WFWorkflowActionParameters["WFInput"] != nil {
				arguments = append(arguments, decompValue(action.WFWorkflowActionParameters["WFInput"]))
			}
			return
		},
	},
	"list": {
		doc: selfDoc{
			title:       "List",
			description: "Create an immutable array of text.",
			category:    "basic",
			subcategory: "Lists",
		},
		parameters: []parameterDefinition{
			{
				name:      "listItem",
				validType: String,
				infinite:  true,
			},
		},
		makeParams: func(args []actionArgument) map[string]any {
			var listItems []map[string]any
			for _, item := range args {
				listItems = append(listItems, map[string]any{
					"WFItemType": 0,
					"WFValue":    paramValue(item, String),
				})
			}

			return map[string]any{
				"WFItems": listItems,
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			// A List with nothing in it has no WFItems key at all.
			var listItems, _ = action.WFWorkflowActionParameters["WFItems"].([]interface{})
			for _, item := range listItems {
				var itemValue = item
				if reflect.TypeOf(item).String() != "string" {
					itemValue = item.(map[string]interface{})["WFValue"]
				}
				arguments = append(arguments, decompValue(itemValue))
			}
			return
		},
	},
	"openCustomXCallbackURL": {
		doc: selfDoc{
			title:       "Open Custom X-Callback URL",
			description: "Opens a callback URL for an app that doesn't use the standard x-success, x-cancel, and x-error names. Give the names it uses instead.",
			category:    "web",
		},
		identifier: "openxcallbackurl",
		parameters: []parameterDefinition{
			{
				name:      "url",
				validType: String,
				key:       "WFXCallbackURL",
			},
			{
				name:      "successKey",
				validType: String,
				key:       "WFXCallbackCustomSuccessKey",
				optional:  true,
			},
			{
				name:      "cancelKey",
				validType: String,
				key:       "WFXCallbackCustomCancelKey",
				optional:  true,
			},
			{
				name:      "errorKey",
				validType: String,
				key:       "WFXCallbackCustomErrorKey",
				optional:  true,
			},
			{
				name:      "successURL",
				validType: String,
				key:       "WFXCallbackCustomSuccessURL",
				optional:  true,
			},
		},
		appendParamsFunc: func(args []actionArgument) (xCallbackParams map[string]any) {
			if len(args) == 0 {
				return
			}
			xCallbackParams = make(map[string]any)
			// Any one of the three keys turns the switch on. It used to need all three to be written out, and a skipped one crashed.
			for i := 1; i <= 3 && i < len(args); i++ {
				if hasArgument(args[i]) {
					xCallbackParams["WFXCallbackCustomCallbackEnabled"] = true
				}
			}
			if len(args) == 5 && hasArgument(args[4]) {
				xCallbackParams["WFXCallbackCustomSuccessURLEnabled"] = true
			}

			return
		},
	},
	"createShortcutLink": {
		doc: selfDoc{
			title:       "Create Shortcut Link",
			description: "Creates an iCloud link that shares a shortcut.",
			category:    "shortcuts",
		},
		appIdentifier: "com.apple.shortcuts",
		identifier:    "CreateShortcutiCloudLinkAction",
		appIntent:     createShortcutiCloudLinkIntent,
		parameters: []parameterDefinition{
			{
				name:      "shortcut",
				key:       "shortcut",
				validType: Variable,
			},
		},
	},
	// Loop Forever and Auto Size are switches of their own, and Shortcuts ignores the numbers under them while they're on.
	"makeGIF": {
		doc: selfDoc{
			title:       "Make GIF",
			description: "Makes an animated GIF from images or a video. `delay` is how many seconds each image shows. It repeats forever unless you set `loops`, and picks its own size unless you set `width` or `height`. Those are the most it can measure: it shrinks to fit inside them and keeps its shape, and one you leave out counts as 500.",
			category:    "images",
			subcategory: "GIFs",
		},
		parameters: []parameterDefinition{
			{
				name:      "input",
				validType: Variable,
				key:       "WFInput",
			},
			{
				name:         "delay",
				validType:    String,
				key:          "WFMakeGIFActionDelayTime",
				defaultValue: "0.2",
				optional:     true,
			},
			{
				name:      "loops",
				validType: Integer,
				key:       "WFMakeGIFActionLoopCount",
				optional:  true,
			},
			{
				name:      "width",
				validType: String,
				key:       "WFMakeGIFActionManualSizeWidth",
				optional:  true,
			},
			{
				name:      "height",
				validType: String,
				key:       "WFMakeGIFActionManualSizeHeight",
				optional:  true,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			var given = func(i int) bool { return len(args) > i && args[i].valueType != Nil }

			return map[string]any{
				"WFMakeGIFActionLoopEnabled": !given(2),
				"WFMakeGIFActionAutoSize":    !given(3) && !given(4),
			}
		},
	},
	"getWindows": {
		doc: selfDoc{
			title:       "Get Windows",
			description: "Gets the windows open on your Mac.",
			category:    "mac",
			subcategory: "Windows",
		},
		identifier: "filter.windows",
		parameters: []parameterDefinition{
			{
				name:      "sortBy",
				validType: String,
				key:       "WFContentItemSortProperty",
				enum:      "windowSorting",
				optional:  true,
			},
			{
				name:      "orderBy",
				validType: String,
				key:       "WFContentItemSortOrder",
				enum:      "sortOrder",
				optional:  true,
			},
			{
				name:      "limit",
				validType: Integer,
				key:       "WFContentItemLimitNumber",
				optional:  true,
			},
		},
		appendParamsFunc: func(args []actionArgument) (params map[string]any) {
			if len(args) == 0 {
				return map[string]any{}
			}

			if len(args) > 2 && args[2].value != nil {
				params = map[string]any{
					"WFContentItemLimitEnabled": true,
				}
			}
			return
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			if len(args) > 1 && args[0].valueType == String && args[1].valueType == String {
				var alphabetic = []string{"Title", "App Name", "Name", "Random"}
				var numeric = []string{"Width", "Height", "X Position", "Y Position", "Window Index"}
				var sortBy = getArgValue(args[0]).(string)
				var orderBy = getArgValue(args[1]).(string)
				if sortBy != "Random" {
					if slices.Contains(alphabetic, sortBy) {
						switch orderBy {
						case "asc":
							args[1].value = "A to Z"
						case "desc":
							args[1].value = "Z to A"
						}
					} else if slices.Contains(numeric, sortBy) {
						switch orderBy {
						case "asc":
							args[1].value = "Biggest First"
						case "desc":
							args[1].value = "Smallest First"
						}
					}
				}
			}
		},
		macOnly: true,
	},
	"convertMeasurement": {
		doc: selfDoc{
			title:       "Convert Measurement",
			description: "Converts a measurement to another unit of the same kind, such as kilometers to miles.",
			category:    "math",
			subcategory: "Measurement",
		},
		identifier: "measurement.convert",
		parameters: []parameterDefinition{
			{
				name:      "measurement",
				validType: Variable,
				key:       "WFInput",
			},
			{
				name:      "unitType",
				validType: String,
				key:       "WFMeasurementUnitType",
				enum:      "measurementUnitType",
			},
			{
				name:      "unit",
				validType: String,
				literal:   true,
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			var value = getArgValue(args[1])
			if reflect.TypeOf(value).Kind() != reflect.String {
				return
			}

			var unitType = value.(string)
			checkEnum(&parameterDefinition{
				name: "measurement unit",
				enum: unitType,
			}, &args[2])
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) == 0 {
				return map[string]any{
					"isSelf": false,
				}
			}

			return map[string]any{
				"WFMeasurementUnit": map[string]any{
					"WFNSUnitType":   argumentValue(args, 1),
					"WFNSUnitSymbol": argumentValue(args, 2),
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			arguments = append(arguments,
				decompValue(action.WFWorkflowActionParameters["WFInput"]),
				decompValue(action.WFWorkflowActionParameters["WFMeasurementUnitType"]),
			)

			if action.WFWorkflowActionParameters["WFMeasurementUnit"] != nil {
				var measurementUnit WFMeasurementUnit
				mapToStruct(action.WFWorkflowActionParameters["WFMeasurementUnit"].(map[string]interface{}), &measurementUnit)

				arguments = append(arguments, decompValue(measurementUnit.WFNSUnitSymbol))
			}

			return
		},
	},
	"measurement": {
		doc: selfDoc{
			title:       "Create Measurement",
			description: "Creates a measurement from a number and a unit, such as 5 km.",
			category:    "math",
			subcategory: "Measurement",
		},
		identifier: "measurement.create",
		parameters: []parameterDefinition{
			{
				name:      "magnitude",
				validType: String,
			},
			{
				name:      "unitType",
				validType: String,
				key:       "WFMeasurementUnitType",
				enum:      "measurementUnitType",
			},
			{
				name:      "unit",
				validType: String,
				literal:   true,
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			var value = getArgValue(args[1])
			if reflect.TypeOf(value).String() != "string" {
				return
			}

			var unitType = value.(string)
			checkEnum(&parameterDefinition{
				name: fmt.Sprintf("%s unit", unitType),
				enum: unitType,
			}, &args[2])
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) == 0 {
				return map[string]any{}
			}

			return map[string]any{
				"WFMeasurementUnit": map[string]any{
					"Value": map[string]any{
						"Magnitude": argumentValue(args, 0),
						"Unit":      argumentValue(args, 2),
					},
					"WFSerializationType": "WFQuantityFieldValue",
				},
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			if action.WFWorkflowActionParameters["WFMeasurementUnit"] != nil {
				var measurementUnit WFMeasurementUnit
				mapToStruct(action.WFWorkflowActionParameters["WFMeasurementUnit"].(map[string]interface{}), &measurementUnit)

				arguments = append(arguments,
					decompValue(measurementUnit.Value.Magnitude),
					decompValue(action.WFWorkflowActionParameters["WFMeasurementUnitType"]),
					decompValue(measurementUnit.Value.Unit),
				)
			}

			return
		},
	},
	"makeVCard": {
		doc: selfDoc{
			title:       "Make VCard",
			description: "Writes a contact card (vCard) as text, with a title, a subtitle, and an optional picture. Shortcuts often use these as menu items with icons.",
			category:    "builtin",
		},
		identifier: "gettext",
		parameters: []parameterDefinition{
			{
				name:      "title",
				validType: String,
				literal:   true,
			},
			{
				name:      "subtitle",
				validType: String,
				literal:   true,
			},
			{
				name:      "base64Image",
				validType: String,
				optional:  true,
			},
		},
		makeParams: func(args []actionArgument) map[string]any {
			var title = args[0].value.(string)
			var subtitle = args[1].value.(string)
			wrapVariableReference(&title)
			wrapVariableReference(&subtitle)

			var vcard strings.Builder
			vcard.WriteString(fmt.Sprintf("BEGIN:VCARD\nVERSION:3.0\nN;CHARSET=utf-8:%s\nORG:%s\n", title, subtitle))

			if len(args) > 2 {
				var photo string
				var text, isText = getArgValue(args[2]).(string)
				if args[2].valueType == Variable && !isText {
					photo = fmt.Sprintf("{%s}", makeVariableReferenceString(args[2].value.(varValue)))
				} else {
					photo = text
				}

				if photo != "" {
					vcard.WriteString(fmt.Sprintf("PHOTO;ENCODING=b:%s\n", photo))
				}
			}

			vcard.WriteString("END:VCARD")
			args[0] = actionArgument{
				valueType: String,
				value:     vcard.String(),
			}

			return map[string]any{
				"WFTextActionText": argumentValue(args, 0),
			}
		},
	},
	"embedFile": {
		doc: selfDoc{
			title:       "Base 64 Embed File",
			description: "Embed file at path as base 64 text.",
			category:    "builtin",
		},
		identifier: "gettext",
		parameters: []parameterDefinition{
			{
				name:      "filePath",
				validType: String,
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			var file = getArgValue(args[0])
			if args[0].valueType == Variable && reflect.TypeOf(file).Kind() != reflect.String {
				parserError("File path must be a string literal")
			}
			if _, err := os.Stat(file.(string)); os.IsNotExist(err) {
				parserError(fmt.Sprintf("File '%s' does not exist!", file))
			}
		},
		makeParams: func(args []actionArgument) map[string]any {
			var file = getArgValue(args[0]).(string)
			var bytes, readErr = os.ReadFile(file)
			handle(readErr)
			var encodedFile = base64.StdEncoding.EncodeToString(bytes)

			return map[string]any{
				"WFTextActionText": encodedFile,
			}
		},
	},
	"updateContact": {
		doc: selfDoc{
			title:       "Update Contact",
			description: "Changes one detail of a contact, such as the company or job title.",
			category:    "contacts",
		},
		identifier:    "setters.contacts",
		defaultAction: true,
		parameters: []parameterDefinition{
			{
				name:      "contact",
				validType: Variable,
				key:       "WFInput",
			},
			{
				name:      "detail",
				validType: String,
				key:       "WFContentItemPropertyName",
				enum:      "contactDetail",
			},
			{
				name:      "value",
				validType: String,
			},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			var contactDetail, isText = args[1].value.(string)
			if !isText {
				parserError("The contact detail to update can't be a variable, because each detail is stored under its own name. Write it out, like \"Notes\".")
			}
			var contactDetailKey = strings.ReplaceAll(contactDetail, " ", "")
			currentAction.definition.parameters[2].key = "WFContactContentItem" + contactDetailKey
		},
		appendParams: map[string]any{
			"Mode": "Set",
		},
	},
	"getOrientation": {
		doc: selfDoc{
			title:       "Get Orientation",
			description: "Get the current orientation of the device. Compare it in an 'if' against Portrait, Portrait Upside Down, Landscape Left, Landscape Right, Face Up, Face Down or Unknown.",
			category:    "device",
			subcategory: "Device",
		},
		appIdentifier: "com.apple.ShortcutsActions",
		identifier:    "GetOrientationAction",
		appIntent:     getOrientationIntent,
		outputType:    String,
		outputName:    "GetOrientation",
		// Shortcuts keeps these choices as numbers, not text, so an 'if' has to write the number.
		linkEnumeration: map[string]int{
			"Portrait":             0,
			"Portrait Upside Down": 1,
			"Landscape Left":       2,
			"Landscape Right":      3,
			"Face Up":              4,
			"Face Down":            5,
			"Unknown":              6,
		},
	},
	"flashlightOn": {
		doc: selfDoc{
			title:       "Turn On Flashlight",
			description: "Turn on the flashlight on the device, optionally at a brightness from 0 to 1.",
			category:    "device",
			subcategory: "Device",
		},
		identifier: "flashlight",
		nonMacOnly: true,
		parameters: []parameterDefinition{
			{name: "brightness", validType: Float, key: "WFFlashlightLevel", optional: true},
		},
		// appendParamsFunc, not appendParams: the decompiler tells the three apart by scoring this map, and only reads the func.
		// Shortcuts stores these as integers; the DSL wrote floats, which the app showed as the wrong setting.
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{"state": uint64(1)}
		},
	},
	"flashlightOff": {
		doc: selfDoc{
			title:       "Turn Off Flashlight",
			description: "Turn off the flashlight on the device.",
			category:    "device",
			subcategory: "Device",
		},
		identifier: "flashlight",
		nonMacOnly: true,
		// appendParamsFunc, not appendParams: the decompiler tells the three apart by scoring this map, and only reads the func.
		// Shortcuts stores these as integers; the DSL wrote floats, which the app showed as the wrong setting.
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{"state": uint64(0)}
		},
	},
	"toggleFlashlight": {
		doc: selfDoc{
			title:       "Toggle Flashlight",
			description: "Toggle the flashlight on the device.",
			category:    "device",
			subcategory: "Device",
		},
		identifier: "flashlight",
		nonMacOnly: true,
		parameters: []parameterDefinition{
			{name: "brightness", validType: Float, key: "WFFlashlightLevel", optional: true},
		},
		// appendParamsFunc, not appendParams: the decompiler tells the three apart by scoring this map, and only reads the func.
		// Shortcuts stores these as integers; the DSL wrote floats, which the app showed as the wrong setting.
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{"operation": "toggle"}
		},
		defaultAction: true,
	},
	"silentModeOn": {
		doc: selfDoc{
			title:       "Turn Silent Mode On",
			description: "Turn the ringer's silent mode on.",
			category:    "settings",
			subcategory: "Sound",
		},
		appIdentifier: "com.apple.ShortcutsActions",
		identifier:    "SetSilentModeAction",
		appIntent:     setSilentModeIntent,
		// appendParamsFunc, not appendParams: the decompiler tells these three apart by scoring this map, and only reads the func.
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{"operation": "turn", "state": uint64(1)}
		},
	},
	"silentModeOff": {
		doc: selfDoc{
			title:       "Turn Silent Mode Off",
			description: "Turn the ringer's silent mode off.",
			category:    "settings",
			subcategory: "Sound",
		},
		appIdentifier: "com.apple.ShortcutsActions",
		identifier:    "SetSilentModeAction",
		appIntent:     setSilentModeIntent,
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{"operation": "turn", "state": uint64(0)}
		},
	},
	"toggleSilentMode": {
		doc: selfDoc{
			title:       "Toggle Silent Mode",
			description: "Turn the ringer's silent mode on if it is off, or off if it is on.",
			category:    "settings",
			subcategory: "Sound",
		},
		appIdentifier: "com.apple.ShortcutsActions",
		identifier:    "SetSilentModeAction",
		appIntent:     setSilentModeIntent,
		// Toggle matches on one setting only, which the decompiler does not treat as a decisive match, so it needs to be the fallback.
		defaultAction: true,
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return map[string]any{"operation": "toggle"}
		},
	},
	"setWindowedMultitasking": {
		doc: selfDoc{
			title:       "Set Windowed Multitasking Mode",
			description: "Set the multitasking mode to windowed. Applies to iPadOS and macOS only.",
			category:    "settings",
			subcategory: "Multitasking",
		},
		appIdentifier: "com.apple.ShortcutsActions",
		identifier:    "SetMultitaskingModeAction",
		defaultAction: true,
		appIntent:     setMultitaskingModeIntent,
		parameters: []parameterDefinition{
			{
				name:      "automaticallyShowAndHideDock",
				validType: Bool,
				key:       "automaticallyShowAndHideDock",
				optional:  true,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return appendSetMultitaskingModeParam("Windowed Apps", "windowedApps", "macwindow.on.rectangle")
		},
		minVersion: 26,
	},
	"setStageManagerMultitasking": {
		doc: selfDoc{
			title:       "Set Stage Manager Multitasking Mode",
			description: "Set the multitasking mode to Stage Manager. Applies to iPadOS and macOS only.",
			category:    "settings",
			subcategory: "Multitasking",
		},
		appIdentifier: "com.apple.ShortcutsActions",
		identifier:    "SetMultitaskingModeAction",
		parameters: []parameterDefinition{
			{
				name:      "automaticallyShowAndHideDock",
				validType: Bool,
				key:       "automaticallyShowAndHideDock",
				optional:  true,
			},
			{
				name:      "showRecentApps",
				validType: Bool,
				key:       "showRecentApps",
				optional:  true,
			},
		},
		appIntent: setMultitaskingModeIntent,
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return appendSetMultitaskingModeParam("Stage Manager", "stageManager", "squares.leading.rectangle")
		},
		minVersion: 26,
	},
	"setFocusMode": {
		doc: selfDoc{
			title:       "Set Focus Mode",
			description: "Turn a focus mode on. Optionally set until with optional arguments for time or event.",
			category:    "settings",
			subcategory: "Notifications",
		},
		identifier: "dnd.set",
		parameters: []parameterDefinition{
			{
				name:         "focusMode",
				validType:    String,
				defaultValue: "Do Not Disturb",
				enum:         "focusModes",
				optional:     true,
			},
			{
				name:         "until",
				validType:    String,
				key:          "AssertionType",
				defaultValue: "Turned Off",
				enum:         "focusUntil",
				optional:     true,
			},
			{
				name:      "time",
				validType: String,
				key:       "Time",
				optional:  true,
			},
			{
				name:      "event",
				validType: Variable,
				key:       "Event",
				optional:  true,
			},
		},
		decomp: decompSetFocusMode,
		appendParamsFunc: func(args []actionArgument) map[string]any {
			// Shortcuts reads a missing Enabled as "Turn Off", so turning a focus on has to say so.
			var params = map[string]any{
				"Enabled": 1,
			}

			if len(args) > 0 {
				var mode, _ = getArgValue(args[0]).(string)
				if fm, found := focusModes[mode]; found {
					params["FocusModes"] = fm
				}
			}

			return params
		},
	},
	"turnFocusOff": {
		doc: selfDoc{
			title:       "Turn Focus Off",
			description: "Turn a focus mode off.",
			category:    "settings",
			subcategory: "Notifications",
		},
		identifier: "dnd.set",
		parameters: []parameterDefinition{
			{
				name:         "focusMode",
				validType:    String,
				defaultValue: "Do Not Disturb",
				enum:         "focusModes",
				optional:     true,
			},
		},
		decomp: decompFocusMode,
		appendParamsFunc: func(args []actionArgument) map[string]any {
			var params = map[string]any{
				"Enabled": 0,
			}

			if len(args) > 0 {
				var mode, _ = getArgValue(args[0]).(string)
				if fm, found := focusModes[mode]; found {
					params["FocusModes"] = fm
				}
			}

			return params
		},
	},
	"toggleFocusMode": {
		doc: selfDoc{
			title:       "Toggle Focus Mode",
			description: "Toggle a focus mode.",
			category:    "settings",
			subcategory: "Notifications",
		},
		identifier: "dnd.set",
		parameters: []parameterDefinition{
			{
				name:         "focusMode",
				validType:    String,
				defaultValue: "Do Not Disturb",
				enum:         "focusModes",
				optional:     true,
			},
		},
		decomp: decompFocusMode,
		appendParamsFunc: func(args []actionArgument) map[string]any {
			var params = map[string]any{
				"Operation": "Toggle",
			}

			if len(args) > 0 {
				var mode, _ = getArgValue(args[0]).(string)
				if fm, found := focusModes[mode]; found {
					params["FocusModes"] = fm
				}
			}

			return params
		},
	},
	"generateImage": {
		doc: selfDoc{
			title:       "Create Image using Image Playground",
			description: "Generate an Image with a prompt using the Image Playground app. Style is one of any, animation, genmoji, illustration, sketch or chatgpt. Save to library is always, askWhenRun or never.",
			category:    "intelligence",
			subcategory: "Image Playground",
		},
		appIdentifier: "com.apple.GenerativePlaygroundApp",
		identifier:    "GenerateImageIntent",
		appIntent:     generateImageIntent,
		parameters: []parameterDefinition{
			{
				name:      "prompt",
				validType: String,
				key:       "prompt",
			},
			{
				name:      "image",
				validType: Variable,
				key:       "image",
				optional:  true,
			},
			{
				name:      "style",
				validType: String,
				optional:  true,
				enum:      "imagePlaygroundStyle",
			},
			{
				name:         "saveToLibrary",
				validType:    String,
				key:          "saveToLibrary",
				enum:         "saveToPlaygroundBehavior",
				defaultValue: "always",
				optional:     true,
			},
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			if len(args) < 3 || args[2].valueType == Nil {
				return map[string]any{}
			}

			// Animation is what Shortcuts picks when no style is stored, so omitting the key is the exact way to ask for it.
			if args[2].valueType == String && getArgValue(args[2]).(string) == "animation" {
				return map[string]any{}
			}

			// A style held in a variable can't be looked up, so it is passed through as the identifier.
			if args[2].valueType != String {
				return map[string]any{
					"style": map[string]any{"identifier": argumentValue(args, 2)},
				}
			}

			return map[string]any{
				"style": imagePlaygroundStyleValue(getArgValue(args[2]).(string)),
			}
		},
		decomp: func(action *ShortcutAction) (arguments []string) {
			var parameters = action.WFWorkflowActionParameters

			var image = "nil"
			// A picture chosen from Files is stored as a pointer to that file, which Cherri can't write. A variable it can.
			if imageValue, isMap := parameters["image"].(map[string]interface{}); isMap && imageValue["fileLocation"] == nil {
				image = decompValue(imageValue)
			}

			var style = "nil"
			if styleValue, isMap := parameters["style"].(map[string]interface{}); isMap {
				if identifier, isText := styleValue["identifier"].(string); isText {
					if name, found := imagePlaygroundStyleName(identifier); found {
						style = fmt.Sprintf("\"%s\"", name)
					}
				}
			}

			var save = "nil"
			for _, key := range []string{"saveToLibrary", "saveToPlayground"} {
				if saveValue, isText := parameters[key].(string); isText {
					save = fmt.Sprintf("\"%s\"", saveValue)
					break
				}
			}

			arguments = []string{decompValue(parameters["prompt"]), image, style, save}
			for len(arguments) > 1 && arguments[len(arguments)-1] == "nil" {
				arguments = arguments[:len(arguments)-1]
			}
			return
		},
	},
	"openVisualIntelligence": {
		doc: selfDoc{
			title:       "Open Visual Intelligence",
			description: "Open the Visual Intelligence camera.",
			category:    "intelligence",
			subcategory: "Visual Intelligence",
		},
		appIdentifier: "com.apple.siri",
		identifier:    "VisualIntelligenceCameraLaunch",
		appIntent:     openVisualIntelligenceIntent,
		nonMacOnly:    true,
	},
}

type focusMode struct {
	DisplayString string
	Identifier    string
}

var focusModes = map[string]focusMode{
	"Do Not Disturb": {
		DisplayString: "Do Not Disturb",
		Identifier:    "com.apple.donotdisturb.mode.default",
	},
	"Personal": {
		DisplayString: "Personal",
		Identifier:    "com.apple.focus.personal-time",
	},
	"Work": {
		DisplayString: "Work",
		Identifier:    "com.apple.focus.work",
	},
	"Sleep": {
		DisplayString: "Sleep",
		Identifier:    "com.apple.focus.sleep-mode",
	},
	"Driving": {
		DisplayString: "Driving",
		Identifier:    "com.apple.donotdisturb.mode.driving",
	},
	"Study": {
		DisplayString: "Study",
		Identifier:    "com.apple.donotdisturb.mode.graduationcapfill",
	},
}

var actionIncludes = []string{
	"a11y",
	"calendar",
	"contacts",
	"crypto",
	"device",
	"documents",
	"dropbox",
	"images",
	"location",
	"intelligence",
	"mac",
	"math",
	"media",
	"music",
	"network",
	"pdf",
	"photos",
	"settings",
	"sharing",
	"shortcuts",
	"storage",
	"text",
	"translation",
	"web",
}

var includedStandardActions bool
var includedBasicStandardActions bool

func loadStandardActions() {
	includeStandardActions()
	includeBasicStandardActions()
	handleIncludes()
	handleActionDefinitions()
	resetParse()
}

func loadBasicStandardActions() {
	includeBasicStandardActions()
	handleIncludes()
	handleActionDefinitions()
}

func loadActionsByCategory() {
	for _, actionInclude := range actionCategories {
		lines = append(lines, fmt.Sprintf("#include 'actions/%s'\n", actionInclude))
		resetParse()
		handleIncludes()
		currentCategory = actionInclude
		handleActionDefinitions()

		included = []string{}
		includes = []include{}
		lines = []string{}
		tokens = []token{}

		resetParse()
	}
}

func includeBasicStandardActions() {
	if includedBasicStandardActions {
		return
	}
	lines = append([]string{"#include 'actions/basic'\n"}, lines...)
	resetParse()
	includedBasicStandardActions = true
}

func includeStandardActions() {
	if includedStandardActions {
		return
	}
	var standardIncludes []string
	for _, actionInclude := range actionIncludes {
		standardIncludes = append(standardIncludes, fmt.Sprintf("#include 'actions/%s'\n", actionInclude))
	}
	lines = append(standardIncludes, lines...)
	resetParse()
}

// Searching for an action's file loads every file tried before it. Their actions then match without ever asking for
// their include, so an import remembers where each came from.
var includeSources = make(map[string]string)
var includesWritten = make(map[string]bool)

// writeIncludeFor adds the include an imported call needs, once.
func writeIncludeFor(call string) {
	var include, found = includeSources[call]
	if !found || includesWritten[include] {
		return
	}
	includesWritten[include] = true
	popLine(fmt.Sprintf("#include 'actions/%s'", include))
}

func checkMissingStandardInclude(identifier *string, parsing bool) {
	if !parsing && !args.Using("no-toolkit") {
		connectToolkitDB()
		var identifiers = strings.Split(*identifier, ".")
		identifiers = append(identifiers[:3], identifiers[4:]...)
		var baseIdentifier = strings.Join(identifiers, ".")

		var containerId, containerErr = getContainerIdByIdentifier(&baseIdentifier)
		if containerErr == nil {
			var containerName, containerErr = getContainerName(&containerId)
			importActions(baseIdentifier)
			if containerErr == nil {
				popLine(fmt.Sprintf("#import '%s'", containerName))
			} else {
				popLine(fmt.Sprintf("#import '%s'", baseIdentifier))
			}

			return
		}
	}

	// A few actions share one identifier between iOS and macOS (Take Screenshot). The first category that defines it wins, and the
	// macOS one comes before media alphabetically, so an iPhone shortcut would import as a macOS action it can't compile with.
	// Shortcuts are far more often made for iOS, so macOS goes last when searching for an include.
	var searchOrder []string
	for _, actionInclude := range actionIncludes {
		if actionInclude != "mac" {
			searchOrder = append(searchOrder, actionInclude)
		}
	}
	searchOrder = append(searchOrder, "mac")

	for _, actionInclude := range searchOrder {
		if slices.Contains(included, fmt.Sprintf("actions/%s", actionInclude)) {
			continue
		}
		var loadedBefore = maps.Clone(actions)
		lines = append([]string{fmt.Sprintf("#include 'actions/%s'\n", actionInclude)}, lines...)
		resetParse()
		handleIncludes()
		handleActionDefinitions()
		for call := range actions {
			if _, loaded := loadedBefore[call]; !loaded {
				includeSources[call] = actionInclude
			}
		}

		if !parsing {
			mapSplitActions()
		}

		var name, nameErr = getActionNameByIdentifier(identifier)
		if nameErr != nil {
			continue
		}

		var includeStatement = fmt.Sprintf("#include 'actions/%s'", actionInclude)
		if parsing {
			exit(fmt.Sprintf("Action '%s()' requires include:\n\n%s", name, includeStatement))
		} else {
			popLine(includeStatement)
			includesWritten[actionInclude] = true
			break
		}
	}
	return
}

func getActionNameByIdentifier(identifier *string) (name string, err error) {
	if actions[*identifier] == nil {
		var actionName, found = findActionByIdentifier(identifier)
		if !found {
			return "", fmt.Errorf("action name for '%s' not found", *identifier)
		}
		name = actionName
	} else {
		name = *identifier
	}
	return name, nil
}

func findActionByIdentifier(identifier *string) (name string, found bool) {
	for actionName, action := range actions {
		currentAction.definition = *action
		var actionIdentifier = getFullActionIdentifier()
		if *identifier == actionIdentifier {
			return actionName, true
		}
	}
	return "", false
}

type contentKit string

var emailAddress contentKit = "emailaddress"
var phoneNumber contentKit = "phonenumber"

var onlyVariableRegex = regexp.MustCompile(`^\{[^{}]+}$`)

// isVariableArgument reports whether an argument is one variable and nothing else, written as name or as "{name}".
func isVariableArgument(arg actionArgument) bool {
	if arg.valueType == Variable {
		return true
	}
	var text, isText = arg.value.(string)

	return isText && arg.valueType == String && onlyVariableRegex.MatchString(text)
}

// hasArgument reports whether an argument was given and isn't empty.
func hasArgument(arg actionArgument) bool {
	return arg.valueType != Nil && arg.value != nil && arg.value != ""
}

// checkContactRows stops what Shortcuts can't store in a phone number or email field. It holds typed rows, written
// exactly as they are (braces and all), or one variable on its own.
func checkContactRows(args []actionArgument, what string) {
	for _, arg := range args {
		if isVariableArgument(arg) {
			if len(args) > 1 {
				parserError(fmt.Sprintf("Shortcuts only allows one variable for %s, with nothing else next to it.", what))
			}
			continue
		}
		if text, isText := arg.value.(string); isText && arg.valueType == String && collectInlineVarRegex.MatchString(text) {
			parserError(fmt.Sprintf("A variable can't sit inside other text in %s. Put the whole thing in a variable first, then use that variable here.", what))
		}
	}
}

// isReferenceOrText reports whether a stored value is a variable or text with variables in it, not plain data.
func isReferenceOrText(value any) bool {
	var stored, isMap = value.(map[string]interface{})
	if !isMap {
		return false
	}

	return stored["WFSerializationType"] == "WFTextTokenAttachment" || stored["WFSerializationType"] == "WFTextTokenString"
}

// decompNewContact writes every field, because the phone number and email are stored as rows and not under one plain key.
func decompNewContact(action *ShortcutAction) (arguments []string) {
	var params = action.WFWorkflowActionParameters
	var text = func(key string) string {
		if value := params[key]; value != nil {
			return decompValue(value)
		}
		return `""`
	}
	var row = func(key string, kind contentKit) string {
		var stored, isMap = params[key].(map[string]interface{})
		if !isMap {
			return text(key)
		}
		if isReferenceOrText(stored) {
			return decompValue(stored)
		}
		var rows []string
		if inner, hasValue := stored["Value"].(map[string]interface{}); hasValue && inner["WFContactFieldValues"] != nil {
			rows = decompContactValue(action, key, kind)
		}
		if len(rows) == 0 {
			return `""`
		}
		if len(rows) > 1 {
			insertCodeComment(fmt.Sprintf("TODO: Only the first of these %d fits in newContact(): %s", len(rows), strings.Join(rows, ", ")))
		}
		return rows[0]
	}

	arguments = []string{
		text("WFContactFirstName"), text("WFContactLastName"),
		row("WFContactPhoneNumbers", phoneNumber), row("WFContactEmails", emailAddress),
		text("WFContactCompany"), text("WFContactNotes"),
	}
	if prompt := params["ShowWhenRun"]; prompt != nil && prompt != false {
		arguments = append(arguments, decompValue(prompt))
	}

	return
}

func contactValue(contentKit contentKit, args []actionArgument) map[string]any {
	var contactValues []map[string]any
	var entryType int
	switch contentKit {
	case emailAddress:
		entryType = 2
	case phoneNumber:
		entryType = 1
	}
	for _, item := range args {
		contactValues = append(contactValues, map[string]any{
			"EntryType": entryType,
			"SerializedEntry": map[string]any{
				"link.contentkit." + string(contentKit): item.value,
			},
		})
	}

	return map[string]any{
		"Value": map[string]any{
			"WFContactFieldValues": contactValues,
		},
		"WFSerializationType": "WFContactFieldValue",
	}
}

func decompContactValue(action *ShortcutAction, key string, contentKit contentKit) (arguments []string) {
	if action.WFWorkflowActionParameters[key] == nil {
		return
	}

	var wfValue WFValue
	mapToStruct(action.WFWorkflowActionParameters[key], &wfValue)

	if wfValue.WFSerializationType == "WFTextTokenString" {
		return []string{decompValue(action.WFWorkflowActionParameters[key])}
	}

	var value = wfValue.Value.(map[string]interface{})
	var contactFieldValues []WFContactFieldValue
	mapToStruct(value["WFContactFieldValues"].([]interface{}), &contactFieldValues)

	for index, contactFieldValue := range contactFieldValues {
		var serializedKey = fmt.Sprintf("link.contentkit.%s", contentKit)
		var entry, found = contactFieldValue.SerializedEntry[serializedKey].(string)
		if !found {
			var list, _ = value["WFContactFieldValues"].([]interface{})
			if index < len(list) {
				var stored, _ = list[index].(map[string]any)
				entry, found = cardEntry(stored, string(contentKit))
			}
		}
		if found {
			arguments = append(arguments, fmt.Sprintf("\"%s\"", entry))
		}
	}

	return
}

func textParts(args []actionArgument) map[string]any {
	if len(args) == 0 {
		return map[string]any{}
	}

	var data = map[string]any{
		"Show-text": true,
	}

	// The separator is optional and defaults to a new line, so it is not in args when it was left out.
	var separator any = "\n"
	if len(args) > 1 && args[1].valueType != Nil {
		separator = getArgValue(args[1])
	}
	switch {
	case separator == " ":
		data["WFTextSeparator"] = "Spaces"
	case separator == "\n":
		data["WFTextSeparator"] = "New Lines"
	case separator == "" && currentAction.identifier == "splitText":
		data["WFTextSeparator"] = "Every Character"
	default:
		data["WFTextSeparator"] = "Custom"
		data["WFTextCustomSeparator"] = argumentValue(args, 1)
	}

	return data
}

func decompReferenceValue(paramValue any) string {
	if text, isText := paramValue.(string); isText {
		return text
	}

	return decompValue(paramValue)
}

func decompTextParts(action *ShortcutAction) (arguments []string) {
	arguments = append(arguments, decompValue(action.WFWorkflowActionParameters["text"]))

	var glue string
	var hasCustomSeparator bool
	if action.WFWorkflowActionParameters["WFTextSeparator"] != nil {
		glue = decompReferenceValue(action.WFWorkflowActionParameters["WFTextSeparator"])
	}
	// A separator held in a variable. In quotes its name would become the separator.
	if custom := action.WFWorkflowActionParameters["WFTextCustomSeparator"]; isReferenceOrText(custom) {
		return append(arguments, decompValue(custom))
	}
	if action.WFWorkflowActionParameters["WFTextCustomSeparator"] != nil {
		glue = decompReferenceValue(action.WFWorkflowActionParameters["WFTextCustomSeparator"])
		hasCustomSeparator = true
	}

	if glue != "" || hasCustomSeparator {
		arguments = append(arguments, fmt.Sprintf("\"%s\"", escapeString(glueToChar(glue))))
	}

	return
}

var appIds map[string]string

func makeAppIds() {
	if len(appIds) != 0 {
		return
	}
	appIds = map[string]string{
		"appstore":        "com.apple.AppStore",
		"files":           "com.apple.DocumentsApp",
		"shortcuts":       "com.apple.shortcuts",
		"safari":          "com.apple.mobilesafari",
		"facetime":        "com.apple.facetime",
		"notes":           "com.apple.mobilenotes",
		"phone":           "com.apple.mobilephone",
		"reminders":       "com.apple.reminders",
		"mail":            "com.apple.mobilemail",
		"music":           "com.apple.Music",
		"calendar":        "com.apple.mobilecal",
		"maps":            "com.apple.Maps",
		"contacts":        "com.apple.MobileAddressBook",
		"health":          "com.apple.Health",
		"photos":          "com.apple.mobileslideshow",
		"messages":        "com.apple.MobileSMS",
		"calculator":      "com.apple.calculator",
		"clock":           "com.apple.mobiletimer",
		"compass":         "com.apple.compass",
		"freeform":        "com.apple.freeform",
		"journal":         "com.apple.journal",
		"magnifier":       "com.apple.Magnifier",
		"measure":         "com.apple.measure",
		"passwords":       "com.apple.Passwords",
		"preview":         "com.apple.Preview",
		"siri":            "com.apple.SiriApp",
		"translate":       "com.apple.Translate",
		"voicememos":      "com.apple.VoiceMemos",
		"tv":              "com.apple.tv",
		"books":           "com.apple.iBooks",
		"camera":          "com.apple.camera",
		"games":           "com.apple.games",
		"imageplayground": "com.apple.GenerativePlaygroundApp",
		"news":            "com.apple.news",
		"podcasts":        "com.apple.podcasts",
		"fitness":         "com.apple.Fitness",
		"wallet":          "com.apple.Passbook",
		"weather":         "com.apple.weather",
		"findmy":          "com.apple.findmy",
		"home":            "com.apple.Home",
		"itunesstore":     "com.apple.MobileStore",
		"settings":        "com.apple.Preferences",
		"tips":            "com.apple.tips",
		"watch":           "com.apple.Bridge",
		"stocks":          "com.apple.stocks",
	}
}

func apps(args []actionArgument) (apps []map[string]any) {
	for _, arg := range args {
		if arg.valueType != Variable && arg.valueType != Nil {
			apps = append(apps, map[string]any{
				"BundleIdentifier": arg.value,
				"TeamIdentifier":   "0000000000",
			})
		}
	}
	return
}

var appIdentifierRegex = regexp.MustCompile(`^(.*?)\.(.*?)\.(.*?)$`)

// Bundle IDs can have just two parts, such as md.obsidian, which appIdentifierRegex turns away.
var bundleIdentifierRegex = regexp.MustCompile(`^.+\..+$`)

func replaceAppID(id string) string {
	makeAppIds()
	if appID, found := appIds[id]; found {
		return appID
	}

	if !bundleIdentifierRegex.MatchString(id) {
		parserError(fmt.Sprintf("Invalid app bundle identifier: %s", id))
	}
	return id
}

func replaceAppIDs(args []actionArgument, _ *actionDefinition) {
	if len(args) >= 1 {
		for a := range args {
			if args[a].valueType == Variable || args[a].valueType == Nil {
				continue
			}

			var id = getArgValue(args[a]).(string)
			args[a].value = replaceAppID(id)
		}
	}
}

func makeAllAppsAction(args []actionArgument) (params map[string]any) {
	if len(args) == 0 || args[0].valueType == Nil {
		return map[string]any{}
	}

	params = make(map[string]any)

	if args[0].valueType != Variable {
		params["WFAppsExcept"] = apps(args)
	} else {
		params["WFAppsExcept"] = argumentValue(args, 0)
	}

	return
}

func appendSetMultitaskingModeParam(title, identifier, symbol string) map[string]any {
	return map[string]any{
		"mode": map[string]any{
			"identifier": identifier,
			"subtitle": map[string]string{
				"key": title,
			},
			"symbol": map[string]string{
				"systemName": symbol,
			},
			"title": map[string]string{
				"key": title,
			},
			"value": identifier,
		},
	}
}

func decompAppAction(key string, action *ShortcutAction) (arguments []string) {
	if action.WFWorkflowActionParameters[key] != nil {
		switch reflect.TypeOf(action.WFWorkflowActionParameters[key]).Kind() {
		case reflect.String:
			return append(arguments, decompValue(action.WFWorkflowActionParameters[key]))
		case reflect.Map:
			var app = action.WFWorkflowActionParameters[key].(map[string]interface{})
			if isReferenceOrText(app) {
				return append(arguments, decompValue(app))
			}
			if bundle, found := app["BundleIdentifier"]; found {
				arguments = append(arguments, decompValue(bundle))
			}
		// A list read from a shortcut is a slice, never a fixed-size array, so an "except" list stopped the import.
		case reflect.Array, reflect.Slice:
			for _, app := range action.WFWorkflowActionParameters[key].([]interface{}) {
				var bundleIdentifer = app.(map[string]interface{})["BundleIdentifier"]
				arguments = append(arguments, fmt.Sprintf("\"%s\"", bundleIdentifer))
			}
		default:
			decompError("Unknown app value type", action)
		}
	}

	return
}

func decompInfiniteURLAction(action *ShortcutAction) (arguments []string) {
	var rawURL = action.WFWorkflowActionParameters["WFURLActionURL"]
	// A URL action with nothing typed into it has no URL key at all, which reads the same as an empty string.
	if rawURL == nil {
		return append(arguments, decompValue(""))
	}
	var urlValueType = reflect.TypeOf(rawURL).Kind()
	if urlValueType == reflect.Map || urlValueType == reflect.String {
		return append(arguments, decompValue(rawURL))
	}

	var urls, isList = rawURL.([]interface{})
	if !isList {
		return append(arguments, decompValue(""))
	}
	for _, url := range urls {
		arguments = append(arguments, decompValue(url))
	}

	return
}
