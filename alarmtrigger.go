package main

import (
	"fmt"
	"regexp"
	"slices"
	"strings"
)

// The Alarm trigger.
//
//	#trigger alarm [goesOff|snoozed|stopped] [wakeUp | "label" "id"]
//
// Any alarm is the default and stores nothing. Shortcuts knows a specific alarm by an ID from the phone it was
// picked on, so the quoted form is what an import writes rather than something to type.

var validAlarmEvents = []string{"goesOff", "snoozed", "stopped"}

// The Sleep schedule's Wake Up alarm is stored with an empty ID, so it isn't tied to one phone.
const wakeUpAlarmID = "00000000-0000-0000-0000-000000000000"

var specificAlarm = regexp.MustCompile(`^"((?:[^"\\]|\\.)*)"\s+"([^"]+)"$`)

func alarmTriggerError(problem string) {
	parserError(problem + "\n\nWrite it like: #trigger alarm stopped\nor: #trigger alarm snoozed wakeUp")
}

// alarmTriggerParams turns what follows "#trigger alarm" into the stored parameters.
func alarmTriggerParams(line string) map[string]any {
	var params = make(map[string]any)
	line = strings.TrimSpace(line)

	var word, rest, _ = strings.Cut(line, " ")
	if slices.Contains(validAlarmEvents, word) {
		// Shortcuts leaves the key out for "Goes Off", the untouched default.
		if word != "goesOff" {
			params["WFAlarmState"] = word
		}
		line = strings.TrimSpace(rest)
	}

	switch {
	case line == "":
	case line == "wakeUp":
		params["WFAlarms"] = map[string]any{"alarmID": wakeUpAlarmID, "cachedDescription": "Wake Up", "isSleepAlarm": true}
	case strings.HasPrefix(line, "\""):
		var found = specificAlarm.FindStringSubmatch(line)
		if found == nil {
			alarmTriggerError("A specific alarm needs the ID from the phone it was picked on, which only an import can write. In code, use any alarm or wakeUp")
		}
		params["WFAlarms"] = map[string]any{"alarmID": found[2], "cachedDescription": strings.ReplaceAll(found[1], `\"`, `"`), "isSleepAlarm": false}
	default:
		alarmTriggerError(fmt.Sprintf("Expected goesOff, snoozed, stopped or wakeUp, got '%s'", line))
	}

	return params
}

// alarmTriggerValue writes stored parameters back as what follows "#trigger alarm", removing the keys it used.
// ok is false when something in them has no Cherri form.
func alarmTriggerValue(params map[string]any) (value string, ok bool) {
	var words []string

	if state, chosen := params["WFAlarmState"]; chosen {
		var name, _ = state.(string)
		if !slices.Contains(validAlarmEvents, name) {
			return "", false
		}
		if name != "goesOff" {
			words = append(words, name)
		}
	}

	if stored, chosen := params["WFAlarms"]; chosen {
		var alarm, isMap = stored.(map[string]any)
		if !isMap {
			return "", false
		}
		var id, _ = alarm["alarmID"].(string)
		var label, _ = alarm["cachedDescription"].(string)
		var sleep, _ = alarm["isSleepAlarm"].(bool)
		switch {
		case sleep && id == wakeUpAlarmID:
			words = append(words, "wakeUp")
		case !sleep && id != "":
			words = append(words, fmt.Sprintf("\"%s\" \"%s\"", strings.ReplaceAll(label, `"`, `\"`), id))
		default:
			return "", false
		}
	}

	delete(params, "WFAlarmState")
	delete(params, "WFAlarms")

	return strings.Join(words, " "), true
}
