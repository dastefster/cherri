package main

import (
	"regexp"
	"strings"
)

var rawActionVariableValueRegex = regexp.MustCompile(`^\$\{@?.*}$`)

func defineRawAction() {
	actions["rawAction"] = &actionDefinition{
		parameters: []parameterDefinition{
			{
				name:      "identifier",
				validType: String,
			},
			{
				name:      "parameters",
				optional:  true,
				validType: Dict,
			},
		},
		makeParams: func(args []actionArgument) map[string]any {
			if len(args) == 1 {
				return map[string]any{}
			}

			var params = getArgValue(args[1]).(map[string]interface{})
			handleRawParams(params)

			return params
		},
	}
}

// appIntentDescriptorKey is the parameter that tells Shortcuts which app's action a raw action is.
const appIntentDescriptorKey = "AppIntentDescriptor"

func handleRawParams(params map[string]any) {
	var _, isAppIntent = params[appIntentDescriptorKey]
	for key, value := range params {
		// Shortcuts reads the descriptor as a plain dictionary. Converting it to the dictionary field format used for
		// other nested values makes Shortcuts (and its own signing tool) reject the action.
		if _, plain := value.(map[string]any); plain && key == appIntentDescriptorKey {
			continue
		}

		// An app's entity (like the device Tailscale's Ping keeps) is a plain dictionary too. Wrapped as a dictionary
		// field, Shortcuts does not recognize it and asks for the entity again every run.
		if entity, plain := value.(map[string]any); plain && isAppIntent && !isTypedShortcutValue(entity) {
			continue
		}

		// A content filter is a plain dictionary as well.
		if isPredicateTable(value) {
			params[key] = restorePredicateValues(key, value)
			continue
		}

		params[key] = normalizeRawActionParamValue(value)
	}
}

func normalizeRawActionParamValue(value any) any {
	if value == nil {
		return nil
	}

	switch v := value.(type) {
	case string:
		if !strings.ContainsAny(v, "{}") {
			return value
		}
		if rawActionVariableValueRegex.MatchString(v) {
			return variableValue(varValue{
				value: strings.Trim(v, "${@}"),
			})
		}
		return attachmentValues(v)
	case map[string]any:
		var normalized any = normalizeRawActionDictionary(v)
		return makeDictionaryValue(&normalized)
	case []any:
		return makeRawActionArrayValue(v)
	default:
		return value
	}
}

func normalizeRawActionDictionary(value map[string]any) map[string]any {
	var normalized = make(map[string]any, len(value))
	for key, item := range value {
		normalized[key] = normalizeRawActionParamValue(item)
	}
	return normalized
}

func makeRawActionArrayValue(value []any) WFArrayValue {
	var items = make([]WFDictionaryFieldValueItem, 0, len(value))
	for _, item := range value {
		items = append(items, makeDictionaryItem("", normalizeRawActionParamValue(item)))
	}
	return makeArrayValue(items)
}
