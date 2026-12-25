package main

import (
	"fmt"
	"slices"
	"strings"
)

// The App trigger.
//
//	#trigger app "com.anthropic.claude", "contacts" [opened|closed|both]
//
// An app is named the way openApp takes it: by bundle ID, or by one of the short names.
// Like openApp, Cherri writes only the ID and leaves the name and team Shortcuts stores beside it.

var validAppStates = []string{"opened", "closed", "both"}

func appTriggerError(problem string) {
	parserError(problem + "\n\nWrite it like: #trigger app \"com.apple.mobilesafari\" closed")
}

// triggerApps reads the comma-separated apps in quotes at the start of words, and returns what follows them.
func triggerApps(words []string, fail func(string)) (selected []map[string]any, rest []string) {
	for len(words) > 0 && quotedWord(words[0]) {
		selected = append(selected, map[string]any{"BundleIdentifier": replaceAppID(unquoteWord(words[0]))})
		words = words[1:]
		if len(words) == 0 || words[0] != "," {
			break
		}
		words = words[1:]
		if len(words) == 0 || !quotedWord(words[0]) {
			fail("Expected an app in quotes after the comma")
		}
	}

	return selected, words
}

// oneOrList stores one choice on its own and several as a list, as Shortcuts does.
func oneOrList(items []map[string]any) any {
	if len(items) == 1 {
		return items[0]
	}

	return items
}

// appWords writes stored apps back as quoted bundle IDs.
func appWords(stored any) (string, bool) {
	var apps []any
	switch list := stored.(type) {
	case nil:
	case []any:
		apps = list
	default:
		apps = []any{list}
	}

	var words []string
	for _, item := range apps {
		var app, _ = item.(map[string]any)
		var id, _ = app["BundleIdentifier"].(string)
		if id == "" {
			return "", false
		}
		words = append(words, quoteWord(id))
	}

	return strings.Join(words, ", "), true
}

// appTriggerParams turns what follows "#trigger app" into the stored parameters.
func appTriggerParams(line string) map[string]any {
	var selected, words = triggerApps(triggerWords.FindAllString(line, -1), appTriggerError)

	var params = make(map[string]any)
	if len(words) > 0 {
		if len(words) > 1 || !slices.Contains(validAppStates, words[0]) {
			appTriggerError(fmt.Sprintf("Expected apps in quotes, then opened, closed or both, got '%s'", strings.Join(words, " ")))
		}
		// Shortcuts leaves the key out for "opened", the untouched default.
		if words[0] != "opened" {
			params["WFAppState"] = words[0]
		}
	}

	if len(selected) > 0 {
		params["WFSelectedApps"] = oneOrList(selected)
	}

	return params
}

// appTriggerValue writes the stored parameters back as what follows "#trigger app", removing the keys it used.
func appTriggerValue(params map[string]any) (string, bool) {
	var value, ok = appWords(params["WFSelectedApps"])
	if !ok {
		return "", false
	}

	var state, chosen = params["WFAppState"].(string)
	if !chosen {
		state = "opened"
	}
	if !slices.Contains(validAppStates, state) {
		return "", false
	}
	// With nothing picked at all, the untouched trigger is written bare.
	if value != "" || chosen {
		value = strings.TrimSpace(value + " " + state)
	}

	delete(params, "WFSelectedApps")
	delete(params, "WFAppState")

	return value, true
}
