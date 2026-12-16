/*
 * Copyright (c) Cherri
 */

package main

import (
	"fmt"
	"strings"
)

// Actions from Scriptable (dk.simonbs.Scriptable), a third-party JavaScript runner. Like Pythonista and
// unlike the App Intents providers in this package, its actions carry no AppIntentDescriptor and use plain
// camelCase parameter keys, so only the workflow identifier is needed.
//
// Scriptable only exists on iOS and iPadOS, so every definition here is nonMacOnly. Everything below was read
// from device exports; Shortcuts omits any parameter that was never touched, so an untouched action is just
// its UUID and the Cherri definitions only write what the caller passed.
const scriptableBundleIdentifier = "dk.simonbs.Scriptable"
const scriptableTeamIdentifier = "8NQFWJHC63"

// Argument positions shared by the two Run actions.
const (
	scriptableRunArgScript = iota
	scriptableRunArgParameter
	scriptableRunArgTexts
	scriptableRunArgURLs
	scriptableRunArgImages
	scriptableRunArgFiles
)

// scriptableRunDoc builds the doc shared by the two Run actions, which only differ in where the code comes from.
func scriptableRunDoc(title string, description string) selfDoc {
	return selfDoc{
		title: title,
		description: description + " `parameter` is passed to the script as `args.shortcutParameter`, and `texts`, `urls`, " +
			"`images` and `files` as its `plainTexts`, `urls`, `images` and `fileURLs` lists. `runInApp` opens Scriptable to " +
			"run it. From the Scriptable app.",
		category:    "thirdparty",
		subcategory: "Scriptable",
	}
}

// scriptableRunParameters lists the parameters shared by both Run actions after the code source. Shortcuts only
// accepts a variable for the Parameter, Images and Files inputs; Texts and URLs are lists of typed items that are
// written by scriptableRunParams because Shortcuts writes a lone item as a bare value and two or more as a list.
func scriptableRunParameters(source parameterDefinition) []parameterDefinition {
	return []parameterDefinition{
		source,
		{
			name:      "parameter",
			validType: Variable,
			key:       "parameter",
			optional:  true,
		},
		{
			name:      "texts",
			validType: Arr,
			literal:   true,
			optional:  true,
		},
		{
			name:      "urls",
			validType: Arr,
			literal:   true,
			optional:  true,
		},
		{
			name:      "images",
			validType: Variable,
			key:       "images",
			optional:  true,
		},
		{
			name:      "files",
			validType: Variable,
			key:       "files",
			optional:  true,
		},
		{
			name:         "runInApp",
			validType:    Bool,
			key:          "runInApp",
			defaultValue: false,
			optional:     true,
		},
		{
			name:         "showWhenRun",
			validType:    Bool,
			key:          "ShowWhenRun",
			defaultValue: true,
			optional:     true,
		},
	}
}

// scriptableItemList builds one of the Texts or URLs lists. Each item is either plain text or a text token.
func scriptableItemList(arg actionArgument) any {
	if arg.valueType != Arr {
		return nil
	}

	var items = arg.value.([]interface{})
	var values = make([]any, 0, len(items))
	for _, item := range items {
		values = append(values, attachmentValues(fmt.Sprint(item)))
	}

	switch len(values) {
	case 0:
		return nil
	case 1:
		return values[0]
	}

	return values
}

// scriptableRunParams builds the parameters of the two Run actions that automatic handling cannot.
func scriptableRunParams(args []actionArgument, build func(arg actionArgument) (key string, value any)) map[string]any {
	var params = make(map[string]any)
	if len(args) > scriptableRunArgScript {
		var key, value = build(args[scriptableRunArgScript])
		params[key] = value
	}
	if len(args) > scriptableRunArgTexts {
		if texts := scriptableItemList(args[scriptableRunArgTexts]); texts != nil {
			params["texts"] = texts
		}
	}
	if len(args) > scriptableRunArgURLs {
		if urls := scriptableItemList(args[scriptableRunArgURLs]); urls != nil {
			params["urls"] = urls
		}
	}

	return params
}

// scriptableDeprecated marks the two Run actions Scriptable replaced with Run Script. They still run for now, but Shortcuts
// shows a banner on them saying so, so the picker says it too, and points at the action to use instead.
func scriptableDeprecated(doc selfDoc) selfDoc {
	doc.warning = "Deprecated. Scriptable is retiring this action, so use runScriptable instead. It still works for now."

	return doc
}

// scriptableIntent builds the descriptor Scriptable's newer actions carry. They are App Intents, unlike its older ones.
func scriptableIntent(appIntentIdentifier string) appIntent {
	return appIntent{
		name:                "Scriptable",
		bundleIdentifier:    scriptableBundleIdentifier,
		appIntentIdentifier: appIntentIdentifier,
		teamIdentifier:      scriptableTeamIdentifier,
	}
}

// scriptableScriptEntity builds the library script Run Script runs. Shortcuts resolves it by the script's name; the title and
// subtitle are only what the parameter chip shows.
func scriptableScriptEntity(name string) map[string]any {
	return map[string]any{
		"title":      map[string]string{"key": name},
		"subtitle":   map[string]string{"key": name},
		"symbol":     map[string]string{"systemName": "curlybraces"},
		"identifier": name,
	}
}

// Argument positions of Run Script.
const (
	scriptableUnifiedArgScript = iota
	scriptableUnifiedArgCode
	scriptableUnifiedArgInputType
	scriptableUnifiedArgText
	scriptableUnifiedArgNumber
	scriptableUnifiedArgBoolean
	scriptableUnifiedArgURL
	scriptableUnifiedArgFile
	scriptableUnifiedArgJSON
)

// Run Script keeps all six inputs at once and only passes the one named by inputType, so each input type maps to its own key.
var scriptableInputKeys = []struct {
	inputType string
	arg       int
	key       string
}{
	{"text", scriptableUnifiedArgText, "text"},
	{"number", scriptableUnifiedArgNumber, "numbers"},
	{"boolean", scriptableUnifiedArgBoolean, "booleans"},
	{"url", scriptableUnifiedArgURL, "urls"},
	{"file", scriptableUnifiedArgFile, "files"},
	{"json", scriptableUnifiedArgJSON, "json"},
}

func scriptableArgGiven(args []actionArgument, index int) bool {
	return len(args) > index && args[index].valueType != Nil && args[index].value != nil
}

func init() {
	enumerations["scriptableInputType"] = []string{"text", "number", "boolean", "url", "file", "json", "none"}

	actions["runScriptable"] = &actionDefinition{
		doc: selfDoc{
			title: "Run Scriptable",
			description: "Runs a script in Scriptable, either one from its library by `script` name (without .js) or JavaScript " +
				"written into the action as `code`, a raw string ('...') so braces and `${}` in it are not read as variables. " +
				"Give one of the two, or neither to leave it for the Shortcuts editor. Scriptable keeps a separate input for each of `text`, `number`, `boolean`, `url`, `file` and " +
				"`json`, and passes only the one named by `inputType`. When you pass a single input, `inputType` is set to match it; " +
				"with more than one, set `inputType` yourself, or use `none` to pass no input. The input reaches the script as " +
				"`args.shortcutParameter`: text, url and file as strings, number and boolean as their own types, and json already " +
				"parsed into an object. Text also fills `args.plainTexts`, a url `args.urls` and a file `args.fileURLs`. With `none` there is no input: the value is null and those arrays are empty. " +
				"`showWhenRun` and `openWhenRun` are " +
				"on by default, and `allowLongRunning` is off. From the Scriptable app.",
			category:    "thirdparty",
			subcategory: "Scriptable",
		},
		appIdentifier: scriptableBundleIdentifier,
		identifier:    "UnifiedRunScriptIntent",
		appIntent:     scriptableIntent("UnifiedRunScriptIntent"),
		decomp:        decompScriptableUnified,
		nonMacOnly:    true,
		parameters: []parameterDefinition{
			{name: "script", validType: String, literal: true, optional: true},
			{name: "code", validType: RawString, key: "javaScript", optional: true},
			{name: "inputType", validType: String, enum: "scriptableInputType", literal: true, optional: true},
			{name: "text", validType: String, optional: true},
			{name: "number", validType: Integer, optional: true},
			{name: "boolean", validType: Bool, optional: true},
			{name: "url", validType: String, key: "urls", optional: true},
			{name: "file", validType: Variable, key: "files", optional: true},
			{name: "json", validType: String, key: "json", optional: true},
			{name: "showWhenRun", validType: Bool, key: "ShowWhenRun", defaultValue: true, optional: true},
			{name: "openWhenRun", validType: Bool, key: "OpenWhenRun", defaultValue: true, optional: true},
			{name: "allowLongRunning", validType: Bool, key: "allowLongRunning", defaultValue: false, optional: true},
		},
		check: func(args []actionArgument, _ *actionDefinition) {
			var hasScript = scriptableArgGiven(args, scriptableUnifiedArgScript)
			var hasCode = scriptableArgGiven(args, scriptableUnifiedArgCode)
			if hasScript && hasCode {
				parserError("Give either 'script' (a script from the Scriptable library) or 'code' (JavaScript to run), and not both.")
			}

			if hasScript && strings.ContainsAny(fmt.Sprint(args[scriptableUnifiedArgScript].value), "{}") {
				parserError("Scriptable's script picker only accepts a script name, not text with inline variables.")
			}

			if scriptableArgGiven(args, scriptableUnifiedArgInputType) {
				return
			}

			var given int
			for _, input := range scriptableInputKeys {
				if scriptableArgGiven(args, input.arg) {
					given++
				}
			}
			if given > 1 {
				parserError("More than one input was given, so set 'inputType' to the one the script should receive.")
			}
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			var params = make(map[string]any)

			// An empty script name is how an action nobody has set up yet reads back, and it stays as untouched as it was.
			if scriptableArgGiven(args, scriptableUnifiedArgScript) {
				if name := fmt.Sprint(args[scriptableUnifiedArgScript].value); name != "" {
					params["source"] = "savedScript"
					params["savedScript"] = scriptableScriptEntity(name)
				}
			} else {
				params["source"] = "javaScript"
			}

			// A lone variable is passed as the attachment itself, and anything else as text with its variables in it.
			if scriptableArgGiven(args, scriptableUnifiedArgText) {
				var text = args[scriptableUnifiedArgText]
				if text.valueType == Variable {
					params["text"] = variableValue(text.value.(varValue))
				} else {
					params["text"] = paramValue(text, String)
				}
			}

			// Shortcuts writes a number as text and a boolean as 0 or 1 here, unlike the toggles next to them.
			if scriptableArgGiven(args, scriptableUnifiedArgNumber) {
				var number = args[scriptableUnifiedArgNumber]
				if number.valueType == Variable {
					params["numbers"] = variableValue(number.value.(varValue))
				} else {
					params["numbers"] = fmt.Sprint(number.value)
				}
			}
			if scriptableArgGiven(args, scriptableUnifiedArgBoolean) {
				var boolean = args[scriptableUnifiedArgBoolean]
				if boolean.valueType == Variable {
					params["booleans"] = variableValue(boolean.value.(varValue))
				} else if boolean.value == true {
					params["booleans"] = 1
				} else {
					params["booleans"] = 0
				}
			}

			if scriptableArgGiven(args, scriptableUnifiedArgInputType) {
				params["inputType"] = fmt.Sprint(args[scriptableUnifiedArgInputType].value)
			} else {
				// Text is the input type an untouched action has, and Shortcuts leaves it out, so it is not written for it.
				for _, input := range scriptableInputKeys {
					if scriptableArgGiven(args, input.arg) && input.inputType != "text" {
						params["inputType"] = input.inputType
					}
				}
			}

			return params
		},
		outputType: Variable,
		outputName: "Script Result",
	}

	actions["runScriptableScript"] = &actionDefinition{
		doc: scriptableDeprecated(scriptableRunDoc(
			"Run Scriptable Script (Deprecated)",
			"Runs a script from the Scriptable library by `script` name, without its .js extension.",
		)),
		appIdentifier: scriptableBundleIdentifier,
		identifier:    "ParameterizedRunScriptIntent",
		decomp:        decompScriptableRun("fileName", false),
		nonMacOnly:    true,
		defaultAction: true,
		parameters: scriptableRunParameters(parameterDefinition{
			name:      "script",
			validType: String,
		}),
		check: func(args []actionArgument, _ *actionDefinition) {
			if len(args) > scriptableRunArgScript && args[scriptableRunArgScript].valueType == String &&
				strings.ContainsAny(args[scriptableRunArgScript].value.(string), "{}") {
				parserError("Scriptable's script picker only accepts a script name or a whole variable, not text with inline variables.")
			}
		},
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return scriptableRunParams(args, func(arg actionArgument) (string, any) {
				if arg.valueType != Variable {
					return "fileName", arg.value
				}

				// Scriptable's own Ask Each Time carries no VariableName, unlike the one Cherri writes for
				// first-party actions, so drop it to match what the Shortcuts app produces.
				var attachment = variableValue(arg.value.(varValue))
				if token, ok := attachment.(WFTextTokenAttachment); ok && token.Value.Type == Ask {
					token.Value.VariableName = ""
					return "fileName", token
				}

				return "fileName", attachment
			})
		},
		outputType: Variable,
		outputName: "Output",
	}

	actions["runScriptableInlineScript"] = &actionDefinition{
		doc: scriptableDeprecated(scriptableRunDoc(
			"Run Scriptable Inline Script (Deprecated)",
			"Runs JavaScript written into the action instead of a library script. `source` is a raw string ('...'), "+
				"so braces and `${}` in the code are not read as variables.",
		)),
		appIdentifier: scriptableBundleIdentifier,
		identifier:    "RunScriptInlineIntent",
		decomp:        decompScriptableRun("script", true),
		nonMacOnly:    true,
		// A raw string because JavaScript is full of braces, which a regular string would read as variables.
		parameters: scriptableRunParameters(parameterDefinition{
			name:      "source",
			validType: RawString,
		}),
		appendParamsFunc: func(args []actionArgument) map[string]any {
			return scriptableRunParams(args, func(arg actionArgument) (string, any) {
				return "script", paramValue(arg, String)
			})
		},
		outputType: Variable,
		outputName: "Output",
	}

	actions["refreshAllScriptableWidgets"] = &actionDefinition{
		doc: selfDoc{
			title:       "Refresh All Scriptable Widgets",
			description: "Refreshes every Scriptable widget. From the Scriptable app.",
			category:    "thirdparty",
			subcategory: "Scriptable",
		},
		appIdentifier: scriptableBundleIdentifier,
		identifier:    "RefreshAllWidgetsIntent",
		nonMacOnly:    true,
	}

	actions["createScriptableFileBookmark"] = &actionDefinition{
		doc: selfDoc{
			title: "Create Scriptable File Bookmark",
			description: "Creates a Scriptable file bookmark named `name` for `file`, which scripts can then read " +
				"with `FileManager.bookmarkedPath`. From the Scriptable app.",
			category:    "thirdparty",
			subcategory: "Scriptable",
		},
		appIdentifier: scriptableBundleIdentifier,
		identifier:    "CreateFileBookmarkAppIntent",
		appIntent:     scriptableIntent("CreateFileBookmarkAppIntent"),
		nonMacOnly:    true,
		parameters: []parameterDefinition{
			{
				name:      "name",
				validType: String,
				key:       "name",
				optional:  true,
			},
			{
				name:      "file",
				validType: Variable,
				key:       "location",
				optional:  true,
			},
		},
	}
}

// decompScriptableRun reads the arguments of the two Scriptable Run actions back out of the plist. Their
// script, texts and urls parameters have no plist key of their own (appendParamsFunc writes them), and the
// generic argument reader matches parameters by key, so without this every argument was dropped and the
// decompiled call could not be compiled again.
func decompScriptableRun(scriptKey string, rawScript bool) func(action *ShortcutAction) []string {
	return func(action *ShortcutAction) []string {
		var keys = []string{scriptKey, "parameter", "texts", "urls", "images", "files", "runInApp", "ShowWhenRun"}
		var arguments = make([]string, len(keys))
		for i, key := range keys {
			var value, found = action.WFWorkflowActionParameters[key]
			if !found {
				continue
			}

			switch key {
			case scriptKey:
				arguments[i] = decompScriptableScript(value, rawScript)
			case "texts", "urls":
				arguments[i] = decompScriptableItems(value)
			default:
				arguments[i] = decompValue(value)
			}
		}

		// The script is the one required argument, so it is always written even if the plist left it out.
		if arguments[0] == "" {
			arguments[0] = decompScriptableScript("", rawScript)
		}

		// Optional arguments the plist never set are dropped from the end and skipped with nil in between.
		var last = len(arguments) - 1
		for last > 0 && arguments[last] == "" {
			last--
		}
		arguments = arguments[:last+1]
		for i := range arguments {
			if arguments[i] == "" {
				arguments[i] = "nil"
			}
		}

		return arguments
	}
}

// decompScriptableScript writes the code argument. Inline code is a raw string because JavaScript is full of
// braces, so only the quote needs escaping.
func decompScriptableScript(value any, rawScript bool) string {
	if text, ok := value.(string); ok && rawScript {
		return "'" + strings.ReplaceAll(text, "'", "\\'") + "'"
	}

	return decompValue(value)
}

// decompScriptableItems turns the Texts or URLs value, a bare item for one and a list for more, into an array.
func decompScriptableItems(value any) string {
	var items, isList = value.([]interface{})
	if !isList {
		items = []interface{}{value}
	}

	var parts = make([]string, 0, len(items))
	for _, item := range items {
		if text, ok := item.(string); ok {
			parts = append(parts, "\""+escapeString(text)+"\"")
			continue
		}

		// Text tokens read back as the string with {variable} references in it, so the quotes are added here.
		var wasDecompilingText = decompilingText
		decompilingText = true
		var text = decompValue(item)
		decompilingText = wasDecompilingText
		parts = append(parts, "\""+text+"\"")
	}

	return "[" + strings.Join(parts, ", ") + "]"
}

// decompScriptableUnified reads Run Script back out of the plist in the order of its parameters. Its code source, number and
// boolean have no plist key that matches their argument, and the generic reader matches by key, so they are read here.
func decompScriptableUnified(action *ShortcutAction) []string {
	var params = action.WFWorkflowActionParameters
	var arguments = make([]string, scriptableUnifiedArgJSON+4)

	// Without a source Shortcuts means the library script, which is its default.
	var inline = params["source"] == "javaScript"
	if inline {
		if code, ok := params["javaScript"].(string); ok {
			arguments[scriptableUnifiedArgCode] = "'" + strings.ReplaceAll(code, "'", "\\'") + "'"
		}
	} else if entity, ok := params["savedScript"].(map[string]interface{}); ok {
		if name, isName := entity["identifier"].(string); isName {
			arguments[scriptableUnifiedArgScript] = "\"" + escapeString(name) + "\""
		}
	}

	if inputType, ok := params["inputType"].(string); ok {
		arguments[scriptableUnifiedArgInputType] = "\"" + inputType + "\""
	}

	for _, input := range scriptableInputKeys {
		var value, found = params[input.key]
		if !found {
			continue
		}

		// A file picked by hand is a device's file location, which has no Cherri form. Only a variable can be passed.
		if entity, isMap := value.(map[string]interface{}); isMap && input.arg == scriptableUnifiedArgFile {
			if _, isToken := entity["Value"]; !isToken {
				continue
			}
		}

		switch typed := value.(type) {
		case string:
			switch {
			case input.arg == scriptableUnifiedArgNumber:
				arguments[input.arg] = typed
			case strings.ContainsAny(typed, "{}"):
				// Braces in a regular string are read as variables, so JSON and the like are written as a raw string.
				arguments[input.arg] = "'" + strings.ReplaceAll(typed, "'", "\\'") + "'"
			default:
				arguments[input.arg] = decompValue(typed)
			}
		case uint64:
			if input.arg == scriptableUnifiedArgBoolean {
				arguments[input.arg] = fmt.Sprint(typed != 0)
			} else {
				arguments[input.arg] = decompValue(typed)
			}
		default:
			arguments[input.arg] = decompValue(value)
		}
	}

	var toggles = []string{"ShowWhenRun", "OpenWhenRun", "allowLongRunning"}
	for i, key := range toggles {
		if value, found := params[key]; found {
			arguments[scriptableUnifiedArgJSON+1+i] = decompValue(value)
		}
	}

	var last = len(arguments) - 1
	for last >= 0 && arguments[last] == "" {
		last--
	}
	arguments = arguments[:last+1]
	for i := range arguments {
		if arguments[i] == "" {
			arguments[i] = "nil"
		}
	}

	return arguments
}
