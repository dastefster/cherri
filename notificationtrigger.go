package main

import (
	"fmt"
	"strings"
)

// The Notification trigger.
//
//	#trigger notification ["bundle.id", ...] [title "text"] [subtitle "text"] [message "text"]
//
// Apps are named as for the App trigger. Each filter narrows which of their notifications count.
// Shortcuts doesn't run it until an app is picked, but the filters can be set first.

var notificationFilters = []struct{ word, property string }{
	{"title", "Title"},
	{"subtitle", "Subtitle"},
	{"message", "Body"},
}

func notificationTriggerError(problem string) {
	parserError(problem + "\n\nWrite it like: #trigger notification \"com.apple.weather\" title \"Rain\"")
}

// notificationTriggerParams turns what follows "#trigger notification" into the stored parameters.
func notificationTriggerParams(line string) map[string]any {
	var selected, words = triggerApps(triggerWords.FindAllString(line, -1), notificationTriggerError)

	var conditions = []map[string]any{}
	var used = make(map[string]bool)
	for len(words) > 0 {
		var property string
		for _, filter := range notificationFilters {
			if filter.word == words[0] {
				property = filter.property
			}
		}
		if property == "" {
			notificationTriggerError(fmt.Sprintf("Expected title, subtitle or message, got '%s'", words[0]))
		}
		if used[property] {
			notificationTriggerError(fmt.Sprintf("'%s' is listed twice", words[0]))
		}
		used[property] = true
		if len(words) < 2 || !quotedWord(words[1]) || unquoteWord(words[1]) == "" {
			notificationTriggerError(fmt.Sprintf("Expected text in quotes after '%s'", words[0]))
		}
		conditions = append(conditions, map[string]any{
			"Property":  property,
			"Operator":  0,
			"Removable": true,
			"Values":    map[string]any{property: unquoteWord(words[1])},
		})
		words = words[2:]
	}

	var params = make(map[string]any)
	if len(selected) == 0 && len(conditions) == 0 {
		return params
	}
	if len(selected) > 0 {
		params["SelectedApps"] = oneOrList(selected)
	}
	// Shortcuts keeps the table, even with nothing in it, once an app is picked.
	params["Conditions"] = map[string]any{
		"WFSerializationType": "WFContentPredicateTableTemplate",
		"Value": map[string]any{
			"WFActionParameterFilterPrefix":    1,
			"WFContentPredicateBoundedDate":    false,
			"WFActionParameterFilterTemplates": conditions,
		},
	}

	return params
}

// notificationTriggerValue writes the stored parameters back as what follows "#trigger notification", removing the keys it used.
func notificationTriggerValue(params map[string]any) (string, bool) {
	var apps, ok = appWords(params["SelectedApps"])
	if !ok {
		return "", false
	}
	var words []string
	if apps != "" {
		words = append(words, apps)
	}

	var table, _ = params["Conditions"].(map[string]any)
	var inner, _ = table["Value"].(map[string]any)
	// Only "all of these have to match" has been seen, so anything else is left to the comment.
	if prefix, found := plistInt(inner["WFActionParameterFilterPrefix"]); found && prefix != 1 {
		return "", false
	}
	var list, _ = inner["WFActionParameterFilterTemplates"].([]any)

	var used = make(map[string]bool)
	for _, item := range list {
		var stored, _ = item.(map[string]any)
		var property, _ = stored["Property"].(string)
		var operator, hasOperator = plistInt(stored["Operator"])
		var values, _ = stored["Values"].(map[string]any)
		var text, _ = values[property].(string)

		var word string
		for _, filter := range notificationFilters {
			if filter.property == property {
				word = filter.word
			}
		}
		if word == "" || used[property] || !hasOperator || operator != 0 || text == "" {
			return "", false
		}
		used[property] = true
		words = append(words, word+" "+quoteWord(text))
	}

	delete(params, "SelectedApps")
	delete(params, "Conditions")

	return strings.Join(words, " "), true
}
