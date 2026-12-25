package main

import (
	"fmt"
	"regexp"
	"strings"
)

// The Arrive and Leave triggers.
//
//	#trigger arrive|leave [16:00 to 21:00]
//
// The place is never set here. Shortcuts removes it from a shared shortcut, signed or not, so there is no stored
// form to write or to read. Whoever adds the shortcut picks the place in Shortcuts.

// The start of each trigger's parameter names.
var locationKeys = map[string]string{"arrive": "WFArrive", "leave": "WFLeave"}

var timeRange = regexp.MustCompile(`(?i)^(\d{1,2}:\d{2}(?:\s*[ap]m)?)\s+to\s+(\d{1,2}:\d{2}(?:\s*[ap]m)?)$`)

// locationTriggerParams turns what follows "#trigger arrive" or "#trigger leave" into the stored parameters.
func locationTriggerParams(name string, line string) map[string]any {
	var fail = func(problem string) {
		parserError(fmt.Sprintf("%s\n\nThe place can't be set in code, pick it in Shortcuts.\nWrite it like: #trigger %s\nor: #trigger %s 4:00 PM to 9:00 PM", problem, name, name))
	}

	var params = make(map[string]any)
	line = strings.TrimSpace(line)
	if line == "" {
		return params
	}

	var found = timeRange.FindStringSubmatch(line)
	if found == nil {
		fail(fmt.Sprintf("Expected a time range such as 16:00 to 21:00, got '%s'", line))
	}

	var prefix = locationKeys[name]
	params[prefix+"TimeRange"] = true
	params[prefix+"StartTimeComponents"] = clockTime(strings.ReplaceAll(found[1], " ", ""), "", fail)
	params[prefix+"EndTimeComponents"] = clockTime(strings.ReplaceAll(found[2], " ", ""), "", fail)

	return params
}

// locationTriggerValue writes stored parameters back as what follows the trigger's name, removing the keys it used.
// It returns "" for no time range. A range that is switched on but not filled in keeps the trigger, and any one
// time it does have is left in params for the importer to report.
func locationTriggerValue(name string, params map[string]any) string {
	var prefix = locationKeys[name]
	var ranged, _ = params[prefix+"TimeRange"].(bool)
	var start, startOK = clockWords(params[prefix+"StartTimeComponents"])
	var end, endOK = clockWords(params[prefix+"EndTimeComponents"])
	delete(params, prefix+"TimeRange")

	var complete = ranged && startOK && endOK
	// With the toggle off, leftover times do nothing.
	if complete || !ranged {
		delete(params, prefix+"StartTimeComponents")
		delete(params, prefix+"EndTimeComponents")
	}
	if !complete {
		return ""
	}

	return start + " to " + end
}

// clockWords writes stored time components as "14:07".
func clockWords(stored any) (string, bool) {
	var components, ok = stored.(map[string]any)
	if !ok {
		return "", false
	}
	var hour, hourOK = plistInt(components["hour"])
	var minute, minuteOK = plistInt(components["minute"])
	if !hourOK || !minuteOK {
		return "", false
	}

	return fmt.Sprintf("%02d:%02d", hour, minute), true
}
