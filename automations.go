// Modified for Cherri Shortcuts by Stefan Hottel. First changed on 2026-10-15, last changed on 2027-01-01.

package main

import (
	"fmt"
	"maps"
	"math"
	"slices"
	"strconv"
	"strings"
)

type AutomationTrigger struct {
	WFTriggerIdentifier           string
	WFTriggerSerializedParameters map[string]any
	WFTriggerUUID                 string
	WFTriggerMinimumClientVersion string `plist:"WFTriggerMinimumClientVersion,omitempty"`
}

var automationTriggers []AutomationTrigger

var triggerIdentifiers = map[string]string{
	"bluetooth":    "WFBluetoothTrigger",
	"wifi":         "WFWifiTrigger",
	"stageManager": "WFStageManagerTrigger",
	"display":      "WFExternalDisplayTrigger",
	"screenshot":   "WFScreenshotTrigger",
	"battery":      "WFBatteryLevelTrigger",
	"charging":     "WFPlugInTrigger",
	"carplay":      "WFCarPlayConnectionTrigger",
	"lowPower":     "WFLowPowerModeTrigger",
	"airplane":     "WFAirplaneModeTrigger",
	"focus":        "WFUserFocusActivityTrigger",
	"time":         "WFTimeOfDayTrigger",
	"alarm":        "WFAlarmTrigger",
	"sleep":        "WFSleepTrigger",
	"arrive":       "WFArriveLocationTrigger",
	"leave":        "WFLeaveLocationTrigger",
	"email":        "WFEmailTrigger",
	"message":      "WFMessageTrigger",
	"nfc":          "WFNFCTrigger",
	"keyboard":     "WFKeyboardTrigger",
	"app":          "WFAppInFocusTrigger",
	"wallet":       "WFWalletTransactionTrigger",
	"notification": "WFNotificationTrigger",
	"sound":        "WFSoundRecognitionTrigger",
}

var validScreenshotLocations = []string{"photos", "files", "clipboard"}
var validStageManagerTypes = []string{"on", "off", "both"}
var validWifiConnectionTypes = []string{"joined", "disconnected", "both"}
var validConnectionTypes = []string{"connect", "disconnect", "both"}
var validBatteryComparisons = []string{"equals", "risesAbove", "fallsBelow"}

// batteryComparisons maps Cherri's words to the stored values. "equals" is the default and is not written.
var batteryComparisons = map[string]string{"risesAbove": "rises_above", "fallsBelow": "falls_below"}

// Used by the triggers that fire when a setting turns on, turns off, or either.
var validStateTypes = []string{"on", "off", "both"}

// What a Focus trigger fires on. Shortcuts leaves the key out when it is "enable", which is what an untouched trigger does.
var validFocusEvents = []string{"enable", "disable", "both"}

// The Focus modes Cherri knows, by the name Shortcuts shows, with the identifier each is stored under.
var triggerFocusModes = map[string]string{
	"Do Not Disturb":       "com.apple.donotdisturb.mode.default",
	"Personal":             "com.apple.focus.personal-time",
	"Driving":              "com.apple.donotdisturb.mode.driving",
	"Study":                "com.apple.donotdisturb.mode.graduationcapfill",
	"Reduce Interruptions": "com.apple.focus.reduce-interruptions",
	"Sleep":                "com.apple.sleep.sleep-mode",
	"Work":                 "com.apple.focus.work",
	"Fitness":              "com.apple.donotdisturb.mode.workout",
	"Gaming":               "com.apple.focus.gaming",
	"Mindfulness":          "com.apple.focus.mindfulness",
	"Reading":              "com.apple.focus.reading",
}

func checkTriggerIdentifier(identifier string) {
	if triggerIdentifiers[identifier] == "" {
		var list = makeKeyList("Available triggers:", triggerIdentifiers, identifier)
		parserError(fmt.Sprintf("Invalid trigger identifier '%s'\n\n%s", identifier, list))
	}
}

// bareTriggers is what "#trigger name" with nothing after it writes: the choice Shortcuts starts with.
// Triggers not listed here need a setting.
// The words for the Sleep trigger's events. Shortcuts leaves the key out for the first, "Wind Down Begins".
var validSleepEvents = []string{"windDown", "bedtime", "wakeUp"}

var sleepEvents = map[string]string{"windDown": "wind_down", "bedtime": "bedtime", "wakeUp": "wake_up"}

var bareTriggers = map[string]map[string]any{
	"airplane":     {},
	"alarm":        {},
	"battery":      {},
	"bluetooth":    {"WFBluetoothConnectionType": "connect"},
	"carplay":      {"WFCarPlayConnectionType": "connect"},
	"charging":     {},
	"keyboard":     {},
	"app":          {},
	"wallet":       {},
	"notification": {},
	"sound":        {"WFSounds": []any{}},
	"lowPower":     {},
	"sleep":        {},
	// Neither has a place yet, so Shortcuts shows them dimmed until one is picked.
	"arrive":  {},
	"leave":   {},
	"email":   {},
	"message": {},
	// Has no tag yet, so it waits for one to be picked in Shortcuts.
	"nfc": {},
	// Has no time yet, so Shortcuts shows it dimmed until one is picked.
	"time": {},
	// Unlike the others, Shortcuts writes this default out.
	"screenshot": {"ScreenshotLocations": validScreenshotLocations},
	"wifi":       {},
}

func collectTrigger() {
	blankTrailingComments()
	dropListBrackets()

	if !strings.Contains(strings.TrimSpace(lookAheadUntil('\n')), " ") {
		var collectIdentifier = strings.TrimSpace(collectUntil('\n'))
		checkTriggerIdentifier(collectIdentifier)

		params, hasDefault := bareTriggers[collectIdentifier]
		if !hasDefault {
			parserError("Expected trigger parameter(s), got only identifier")
		}
		addTrigger(collectIdentifier, maps.Clone(params))
		return
	}

	var collectIdentifier = collectUntil(' ')
	if collectIdentifier == "" {
		parserError("Expected trigger identifier")
	}
	checkTriggerIdentifier(collectIdentifier)

	advance()

	var triggerParams = make(map[string]any)
	switch collectIdentifier {
	case "time":
		triggerParams = timeTriggerParams(strings.TrimSpace(collectUntil('\n')))
	case "alarm":
		triggerParams = alarmTriggerParams(collectUntil('\n'))
	case "nfc":
		parserError("The tag can't be set in code, pick it in Shortcuts.\n\nWrite it like: #trigger nfc")
	case "sound":
		triggerParams = soundTriggerParams(collectUntil('\n'))
	case "notification":
		triggerParams = notificationTriggerParams(collectUntil('\n'))
	case "wallet":
		triggerParams = walletTriggerParams(collectUntil('\n'))
	case "app":
		triggerParams = appTriggerParams(collectUntil('\n'))
	case "email", "message":
		triggerParams = conditionTriggerParams(collectIdentifier, collectUntil('\n'))
	case "arrive", "leave":
		triggerParams = locationTriggerParams(collectIdentifier, collectUntil('\n'))
	case "sleep":
		var list = valueList{name: "sleep event", list: &validSleepEvents}
		if event := list.parse('\n'); event != "windDown" {
			triggerParams["WFSleepMode"] = sleepEvents[event]
		}
	case "screenshot":
		var list = valueList{name: "screenshot location", list: &validScreenshotLocations}
		// One location is stored as plain text and several as a list.
		if locations := list.parseList('\n'); len(locations) == 1 {
			triggerParams["ScreenshotLocations"] = locations[0]
		} else {
			triggerParams["ScreenshotLocations"] = locations
		}
	case "battery":
		// A percentage, then optionally which way it crosses: #trigger battery 20 fallsBelow
		batteryLevel, comparison, _ := strings.Cut(strings.TrimSpace(collectUntil('\n')), " ")
		var batteryLevelFloat, err = strconv.ParseFloat(batteryLevel, 64)
		if err != nil {
			parserError("Invalid battery level: " + batteryLevel)
		}
		// Shortcuts leaves both keys out for its untouched default, "equals 50%".
		if batteryLevelFloat != 50 {
			// -0.01 is to Compensate for battery level being required to be an actual decimal value.
			triggerParams["WFBatteryLevel"] = batteryLevelFloat - 0.01
		}
		if comparison = strings.TrimSpace(comparison); comparison != "" {
			var list = valueList{name: "battery comparison", list: &validBatteryComparisons}
			list.validate(&comparison)
			if stored, ok := batteryComparisons[comparison]; ok {
				triggerParams["WFBatteryLevelComparison"] = stored
			}
		}
	case "stageManager":
		var list = valueList{name: "stage manager type", list: &validStageManagerTypes}
		triggerParams["WFStageManagerType"] = list.parse('\n')
	case "wifi":
		// The connection type, then optionally "afterInterruption" and the networks by name:
		// #trigger wifi joined afterInterruption "Home", "Work". No names means any network.
		var line = strings.TrimSpace(collectUntil('\n'))
		typeName, rest, _ := strings.Cut(line, " ")
		if option, remaining, _ := strings.Cut(strings.TrimSpace(rest), " "); option == "afterInterruption" {
			triggerParams["WFRunAfterConnectionInterruption"] = true
			line = typeName + " " + remaining
		}
		var connectionType, networks = splitTriggerDevices(line, `#trigger wifi joined "Home", "Work"`)
		var list = valueList{name: "wifi connection type", list: &validWifiConnectionTypes}
		list.validate(&connectionType)
		// Shortcuts leaves the key out for "joined", the untouched default.
		if connectionType != "joined" {
			triggerParams["WFConnectionType"] = connectionType
		}
		// One network is stored as plain text and several as a list.
		switch len(networks) {
		case 0:
		case 1:
			triggerParams["WFNetworks"] = networks[0]
		default:
			triggerParams["WFNetworks"] = networks
		}
	case "bluetooth":
		// The connection type, then optionally the devices by name: #trigger bluetooth disconnect "JBL Vibe Beam 2", "Car"
		var connectionType, devices = splitTriggerDevices(collectUntil('\n'), `#trigger bluetooth connect "Device One", "Device Two"`)
		var list = valueList{name: "bluetooth connection type", list: &validConnectionTypes}
		list.validate(&connectionType)
		triggerParams["WFBluetoothConnectionType"] = connectionType
		// Shortcuts stores one device as plain text and several as a list.
		switch len(devices) {
		case 0:
		case 1:
			triggerParams["WFSelectedDevices"] = devices[0]
		default:
			triggerParams["WFSelectedDevices"] = devices
		}
	case "display":
		var list = valueList{name: "display connection type", list: &validConnectionTypes}
		triggerParams["WFConnectionType"] = list.parse('\n')
	case "charging", "keyboard":
		var list = valueList{name: collectIdentifier + " connection type", list: &validConnectionTypes}
		// Shortcuts leaves the key out for "connect", the untouched default, the same way it does for Focus "enable".
		if state := list.parse('\n'); state != "connect" {
			triggerParams["WFConnectionType"] = state
		}
	case "focus":
		// The Focus mode in quotes, then optionally what it fires on: #trigger focus "Driving" both
		var mode, event = splitFocusLine(collectUntil('\n'))
		var modes = valueList{name: "focus mode", plural: "focus modes", mapList: &triggerFocusModes}
		modes.validate(&mode)
		var events = valueList{name: "focus event", list: &validFocusEvents}
		events.validate(&event)
		triggerParams["WFFocusMode"] = map[string]any{"DisplayString": mode, "Identifier": triggerFocusModes[mode]}
		if event != "enable" {
			triggerParams["WFFocusEvent"] = event
		}
	case "carplay":
		var list = valueList{name: "carplay connection type", list: &validConnectionTypes}
		triggerParams["WFCarPlayConnectionType"] = list.parse('\n')
	case "lowPower":
		var list = valueList{name: "low power mode type", list: &validStateTypes}
		// Shortcuts leaves the key out for "on", the untouched default, the same way it does for Focus "enable".
		if state := list.parse('\n'); state != "on" {
			triggerParams["WFLowPowerModeType"] = state
		}
	case "airplane":
		var list = valueList{name: "airplane mode type", list: &validStateTypes}
		if state := list.parse('\n'); state != "on" {
			triggerParams["WFAirplaneModeType"] = state
		}
	}

	addTrigger(collectIdentifier, triggerParams)
}

func addTrigger(collectIdentifier string, triggerParams map[string]any) {
	var triggerUUID = createUUID(&collectIdentifier)

	var trigger = AutomationTrigger{
		WFTriggerIdentifier:           triggerIdentifiers[collectIdentifier],
		WFTriggerSerializedParameters: triggerParams,
		WFTriggerUUID:                 triggerUUID,
	}
	for key := range triggerParams {
		if strings.HasSuffix(key, "TimeComponents") {
			trigger.WFTriggerMinimumClientVersion = timeTriggerClientVersion
		}
	}
	automationTriggers = append(automationTriggers, trigger)
}

// splitFocusLine splits what follows "#trigger focus" into the quoted mode name and the event word after it.
func splitFocusLine(line string) (mode string, event string) {
	line = strings.TrimSpace(line)
	if !strings.HasPrefix(line, "\"") {
		parserError(fmt.Sprintf("Expected a quoted Focus mode, got '%s'\n\nWrite it like: #trigger focus \"Do Not Disturb\" enable", line))
	}

	var closing = strings.Index(line[1:], "\"")
	if closing < 0 {
		parserError("Unterminated Focus mode, expected a closing '\"'")
	}

	mode = line[1 : closing+1]
	event = strings.TrimSpace(line[closing+2:])
	if event == "" {
		event = "enable"
	}

	return
}

// splitTriggerDevices splits what follows a bluetooth or wifi trigger into the connection type and the quoted names after it.
func splitTriggerDevices(line string, example string) (connectionType string, devices []string) {
	line = strings.TrimSpace(line)
	connectionType, rest, _ := strings.Cut(line, " ")
	rest = strings.TrimSpace(rest)

	for rest != "" {
		if rest[0] != '"' {
			parserError(fmt.Sprintf("Expected a quoted name, got '%s'\n\nWrite names like: %s", rest, example))
		}

		var name strings.Builder
		var closed bool
		var i = 1
		for ; i < len(rest); i++ {
			if rest[i] == '\\' && i+1 < len(rest) && rest[i+1] == '"' {
				name.WriteByte('"')
				i++
				continue
			}
			if rest[i] == '"' {
				closed = true
				break
			}
			name.WriteByte(rest[i])
		}
		if !closed {
			parserError("Unterminated device name, expected a closing '\"'")
		}
		if name.Len() == 0 {
			parserError("Device name is empty")
		}
		devices = append(devices, name.String())

		rest = strings.TrimSpace(rest[i+1:])
		if rest == "" {
			break
		}
		if rest[0] != ',' {
			parserError(fmt.Sprintf("Expected ',' between device names, got '%s'", rest))
		}
		rest = strings.TrimSpace(rest[1:])
		if rest == "" {
			parserError("Expected a device name after ','")
		}
	}

	return
}

func printAutomationsDebug() {
	fmt.Println(ansi("## AUTOMATIONS ##", bold))
	for _, trigger := range automationTriggers {
		fmt.Printf("Identifier: %s\nParams: %v\nUUID: %s\n---", trigger.WFTriggerIdentifier, trigger.WFTriggerSerializedParameters, trigger.WFTriggerUUID)
	}
	fmt.Print("\n\n")
}

// decompileTriggers writes the automation triggers stored in a Shortcut back out as #trigger lines, the reverse of collectTrigger.
// Anything it can't express (an unknown trigger, or a setting like the Bluetooth device) is left as a comment so the import never drops it silently.
func decompileTriggers() {
	if len(shortcut.WFWorkflowTriggers) == 0 {
		return
	}

	for _, trigger := range shortcut.WFWorkflowTriggers {
		var name string
		for key, identifier := range triggerIdentifiers {
			if identifier == trigger.WFTriggerIdentifier {
				name = key
			}
		}

		if name == "" {
			newCodeLine(fmt.Sprintf("// Trigger not imported, Cherri doesn't know it yet: %s\n", trigger.WFTriggerIdentifier))
			continue
		}

		var params = maps.Clone(trigger.WFTriggerSerializedParameters)
		var value string
		// Set when nothing after the name is the whole, readable setting.
		var bare bool
		switch name {
		case "time":
			// An untouched trigger has nothing in it.
			if len(params) == 0 {
				bare = true
				break
			}
			value = timeTriggerValue(params)
		case "alarm":
			var words, ok = alarmTriggerValue(params)
			value, bare = words, ok && words == ""
		case "nfc":
			// No export with a tag has been seen, so whatever one stores is named but never copied into code.
			bare = true
			for key := range params {
				params[key] = "pick the tag in Shortcuts"
			}
		case "sound":
			var words, skipped = soundTriggerValue(params)
			value, bare = words, words == ""
			if skipped {
				params["WFSounds"] = "a recorded sound, pick it in Shortcuts"
			}
		case "notification":
			var words, ok = notificationTriggerValue(params)
			value, bare = words, ok && words == ""
		case "wallet":
			var words, ok = walletTriggerValue(params)
			value, bare = words, ok && words == ""
		case "app":
			var words, ok = appTriggerValue(params)
			value, bare = words, ok && words == ""
		case "email", "message":
			var words, skipped = conditionTriggerValue(name, params)
			value, bare = words, words == ""
			for _, property := range skipped {
				params[property] = "couldn't be read"
			}
		case "arrive", "leave":
			value = locationTriggerValue(name, params)
			bare = value == ""
		case "sleep":
			// Picking "Wind Down Begins" again writes it out; untouched, there is no key.
			var stored, chosen = params["WFSleepMode"]
			bare = !chosen || stored == "wind_down"
			for word, mode := range sleepEvents {
				if stored == mode && !bare {
					value = word
				}
			}
			delete(params, "WFSleepMode")
		case "screenshot":
			var locations []string
			switch selected := params["ScreenshotLocations"].(type) {
			case string:
				locations = []string{selected}
			case []any:
				for _, location := range selected {
					locations = append(locations, fmt.Sprint(location))
				}
			}
			delete(params, "ScreenshotLocations")
			// A location Cherri has no word for can't be written back, so don't invent one.
			var unknown = slices.ContainsFunc(locations, func(location string) bool {
				return !slices.Contains(validScreenshotLocations, location)
			})
			if !unknown {
				value = strings.Join(locations, ", ")
			}
		case "focus":
			var identifier string
			var display string
			if mode, ok := params["WFFocusMode"].(map[string]any); ok {
				identifier, _ = mode["Identifier"].(string)
				display, _ = mode["DisplayString"].(string)
			}
			var modeName string
			for known, id := range triggerFocusModes {
				if id == identifier {
					modeName = known
				}
			}
			if modeName == "" {
				newCodeLine(fmt.Sprintf("// Trigger not imported, Cherri doesn't know this Focus mode yet: %s (%s)\n", display, identifier))
				continue
			}
			var event = "enable"
			if chosen, ok := params["WFFocusEvent"].(string); ok && slices.Contains(validFocusEvents, chosen) {
				event = chosen
			}
			delete(params, "WFFocusMode")
			delete(params, "WFFocusEvent")
			value = fmt.Sprintf("\"%s\" %s", modeName, event)
		case "battery":
			// Shortcuts leaves the level out when it is still the default 50%.
			var level = 50.0
			var readable = true
			switch stored := params["WFBatteryLevel"].(type) {
			case nil:
			case float64:
				level = stored
			case uint64:
				level = float64(stored)
			default:
				readable = false
			}
			// The slider saves fractions such as 36.67 for what it shows as 37%.
			value = strconv.Itoa(int(math.Round(level)))
			switch comparison := params["WFBatteryLevelComparison"]; comparison {
			case nil, "equals":
			case "rises_above":
				value += " risesAbove"
			case "falls_below":
				value += " fallsBelow"
			default:
				readable = false
			}
			if !readable {
				value = ""
			}
			delete(params, "WFBatteryLevel")
			delete(params, "WFBatteryLevelComparison")
		default:
			var key, valid = triggerValueKey(name)
			// Shortcuts leaves out the default choice (the first one in each list) instead of writing it.
			value = (*valid)[0]
			if chosen, ok := params[key].(string); ok {
				value = chosen
				// A choice Cherri has no word for can't be written back, so don't invent one.
				if !slices.Contains(*valid, chosen) {
					value = ""
				}
			}
			delete(params, key)
		}

		if value == "" && !bare {
			newCodeLine(fmt.Sprintf("// Trigger not imported, it had no setting Cherri could read: %s\n", name))
			continue
		}

		if name == "wifi" {
			// Off is the toggle's default, so only "on" is written back.
			if on, ok := params["WFRunAfterConnectionInterruption"].(bool); ok {
				if on {
					value += " afterInterruption"
				}
				delete(params, "WFRunAfterConnectionInterruption")
			}
		}

		var namesKey = map[string]string{"bluetooth": "WFSelectedDevices", "wifi": "WFNetworks"}[name]
		if namesKey != "" {
			// One device or network is stored as text and several as a list.
			var devices []string
			switch selected := params[namesKey].(type) {
			case string:
				devices = []string{selected}
			case []any:
				for _, device := range selected {
					devices = append(devices, fmt.Sprint(device))
				}
			}
			delete(params, namesKey)
			for i, device := range devices {
				if i == 0 {
					value += " "
				} else {
					value += ", "
				}
				value += fmt.Sprintf("\"%s\"", strings.ReplaceAll(device, "\"", "\\\""))
			}
		}

		newCodeLine(strings.TrimRight(fmt.Sprintf("#trigger %s %s", name, value), " ") + "\n")

		for key, left := range params {
			newCodeLine(fmt.Sprintf("// Trigger setting not imported (%s): %s = %v\n", name, key, left))
		}
	}

	newCodeLine("\n")
}

// triggerValueKey is the plist key and the list of valid values for the triggers that take a single choice.
func triggerValueKey(name string) (string, *[]string) {
	switch name {
	case "stageManager":
		return "WFStageManagerType", &validStageManagerTypes
	case "wifi":
		return "WFConnectionType", &validWifiConnectionTypes
	case "bluetooth":
		return "WFBluetoothConnectionType", &validConnectionTypes
	case "carplay":
		return "WFCarPlayConnectionType", &validConnectionTypes
	case "lowPower":
		return "WFLowPowerModeType", &validStateTypes
	case "airplane":
		return "WFAirplaneModeType", &validStateTypes
	}
	return "WFConnectionType", &validConnectionTypes
}
