package main

import (
	"fmt"
	"strings"
)

const doNotDisturb = "Do Not Disturb"

// focusModeName reads which Focus a Set Focus action points at. No FocusModes at all means Do Not Disturb. A Focus that
// isn't one of the known ones (a custom Focus, or one we don't have a sample for) can't be written by name.
func focusModeName(value any) (name string, known bool) {
	if value == nil {
		return doNotDisturb, true
	}
	if plain, isMap := value.(map[string]interface{}); isMap {
		if identifier, found := plain["Identifier"].(string); found {
			for mode, details := range focusModes {
				if details.Identifier == identifier {
					return mode, true
				}
			}
			return "", false
		}
	}
	// DNDOn and DNDOff write theirs wrapped as a dictionary value, so look for the identifier inside it.
	var flat = fmt.Sprint(value)
	for mode, details := range focusModes {
		if strings.Contains(flat, details.Identifier) {
			return mode, true
		}
	}
	return "", false
}

func focusIsOn(value any) bool {
	var text = fmt.Sprint(value)
	return text == "1" || text == "true"
}

// focusActionName picks which action writes a Set Focus back. Five actions share the one identifier and differ only in
// values the general matcher can't tell apart, so every import used to come back as DNDOff(). Empty means none can.
func focusActionName(params map[string]any) string {
	var mode, known = focusModeName(params["FocusModes"])
	if !known {
		return ""
	}
	if params["Operation"] == "Toggle" {
		if mode == doNotDisturb {
			return "toggleDND"
		}
		return "toggleFocusMode"
	}
	if focusIsOn(params["Enabled"]) {
		if mode == doNotDisturb && params["AssertionType"] == nil && params["Time"] == nil && params["Event"] == nil {
			return "DNDOn"
		}
		return "setFocusMode"
	}
	if mode == doNotDisturb {
		return "DNDOff"
	}
	return "turnFocusOff"
}

// decompFocusMode writes the focus argument of turnFocusOff and toggleFocusMode.
func decompFocusMode(action *ShortcutAction) []string {
	var mode, _ = focusModeName(action.WFWorkflowActionParameters["FocusModes"])
	if mode == doNotDisturb {
		return nil
	}
	return []string{fmt.Sprintf("\"%s\"", mode)}
}

// decompSetFocusMode writes setFocusMode's arguments, leaving defaults as nil and dropping the trailing ones.
func decompSetFocusMode(action *ShortcutAction) []string {
	var params = action.WFWorkflowActionParameters
	var arguments = []string{"nil", "nil", "nil", "nil"}
	if mode, _ := focusModeName(params["FocusModes"]); mode != doNotDisturb {
		arguments[0] = fmt.Sprintf("\"%s\"", mode)
	}
	for i, key := range []string{"AssertionType", "Time", "Event"} {
		if value := params[key]; value != nil && value != "Turned Off" {
			arguments[i+1] = decompValue(value)
		}
	}
	for len(arguments) > 0 && arguments[len(arguments)-1] == "nil" {
		arguments = arguments[:len(arguments)-1]
	}
	return arguments
}
