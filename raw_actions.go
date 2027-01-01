// Modified for Cherri Shortcuts by Stefan Hottel. First changed on 2026-10-15, last changed on 2026-12-25.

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
			if len(args) == 1 || args[1].valueType == Nil {
				return map[string]any{}
			}

			var params, isDictionary = getArgValue(args[1]).(map[string]interface{})
			if !isDictionary {
				parserError("The parameters of a raw action have to be written out as a dictionary, like {\"WFInput\": \"text\"}. To pass a variable in, use it as a value: \"${name}\".")
			}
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

		// A place and a Focus are plain dictionaries too. Wrapped as a dictionary field, the action comes out blank.
		if place, plain := value.(map[string]any); plain && (key == "WFLocation" || key == "FocusModes") && !isTypedShortcutValue(place) {
			continue
		}

		// A content filter is a plain dictionary as well.
		if isPredicateTable(value) {
			params[key] = restorePredicateValues(key, value)
			continue
		}

		// So is a value already in one of Shortcuts' own shapes, like an amount with a unit.
		if stored, plain := value.(map[string]any); plain && isPlainStoredValue(stored) {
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
			return rawVariableValue(v)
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

// rawVariableValue reads "${name}", "${name['Property']}" or "${name.type}" as a variable on its own.
func rawVariableValue(reference string) any {
	var parts = collectInlineVarRegex.FindStringSubmatch(strings.TrimPrefix(reference, "$"))
	if parts == nil {
		return variableValue(varValue{value: strings.Trim(reference, "${@}")})
	}

	var value = varValue{value: parts[1], getAs: parts[2], coerce: parts[3]}
	if found, known := getVariableValue(parts[1]); known {
		value.valueType = found.valueType
	}

	return variableValue(value)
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
