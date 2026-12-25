package main

import (
	"encoding/json"
	"fmt"
	"slices"
	"strconv"
	"strings"
)

// The Time of Day trigger.
//
//	#trigger time 14:07 [every [N] day|week|month|year ...]
//	#trigger time sunrise|sunset [15m|30m|45m|1h|2h|3h|4h before|after] [every ...]
//
// A week needs "on" and weekdays, a month needs "on" and either days or a position such as "third thu",
// and a year needs "in" and months, then optionally "on" and a position.

// Shortcuts marks a trigger that stores a clock time with this.
const timeTriggerClientVersion = "5114"

// Foundation's numbers for how often a rule repeats.
var repeatFrequencies = map[string]int{"day": 3, "week": 4, "month": 5, "year": 6}

// How far from sunrise or sunset, and the start of the word each is stored as.
var timeOffsets = map[string]string{
	"15m": "15_mins", "30m": "30_mins", "45m": "45_mins",
	"1h": "1_hour", "2h": "2_hours", "3h": "3_hours", "4h": "4_hours",
}

var weekdayNames = []string{"sun", "mon", "tue", "wed", "thu", "fri", "sat"}
var monthNames = []string{"jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"}

// The "On the..." wheels: which one, then of what.
var dayPositions = []string{"first", "second", "third", "fourth", "fifth", "nextToLast", "last"}
var dayPositionNumbers = []int{1, 2, 3, 4, 5, -2, -1}
var dayGroups = map[string][]string{
	"day":        weekdayNames,
	"weekday":    {"mon", "tue", "wed", "thu", "fri"},
	"weekendDay": {"sun", "sat"},
}

type repeatRule struct {
	unit      string
	interval  int
	weekdays  []string
	monthDays []int
	months    []int
	positions []int
}

// ===================================
// COMPILE
// ===================================

func timeTriggerError(problem string) {
	parserError(problem + "\n\nWrite it like: #trigger time 14:07 every 2 weeks on mon, wed\nor: #trigger time sunset 15m before")
}

// timeTriggerParams turns what follows "#trigger time" into the stored parameters.
func timeTriggerParams(line string) map[string]any {
	var words = strings.Fields(strings.ReplaceAll(line, ",", " "))
	var peek = func() string {
		if len(words) == 0 {
			return ""
		}
		return words[0]
	}
	var next = func() string {
		var word = peek()
		if word != "" {
			words = words[1:]
		}
		return word
	}

	var params = make(map[string]any)
	var first = next()
	var sunEvent = first == "sunrise" || first == "sunset"
	if sunEvent {
		params["WFTimeEvent"] = first
		if stored, ok := timeOffsets[peek()]; ok {
			var offset = next()
			var direction = next()
			if direction != "before" && direction != "after" {
				timeTriggerError(fmt.Sprintf("Expected 'before' or 'after' following '%s'", offset))
			}
			params["WFTimeOffset"] = stored + "_" + direction
		} else if left := peek(); left != "" && left != "every" {
			timeTriggerError(fmt.Sprintf("Expected 15m, 30m, 45m, 1h, 2h, 3h, 4h or 'every', got '%s'", left))
		}
	} else {
		var meridiem = strings.ToLower(peek())
		if meridiem == "am" || meridiem == "pm" {
			next()
		} else {
			meridiem = ""
		}
		params["WFTimeComponents"] = clockTime(first, meridiem, timeTriggerError)
	}

	var rule = repeatRule{unit: "day", interval: 1}
	if peek() != "" {
		if word := next(); word != "every" {
			timeTriggerError(fmt.Sprintf("Expected 'every', got '%s'", word))
		}

		var word = next()
		if number, err := strconv.Atoi(word); err == nil {
			if number < 1 {
				timeTriggerError("A repeat has to be every 1 or more")
			}
			rule.interval = number
			word = next()
		}
		rule.unit = strings.TrimSuffix(word, "s")
		if repeatFrequencies[rule.unit] == 0 {
			timeTriggerError(fmt.Sprintf("Expected day, week, month or year, got '%s'", word))
		}

		// "On the third thu" and the like.
		var position = func() {
			var chosen = next()
			var index = slices.Index(dayPositions, chosen)
			if index < 0 {
				timeTriggerError(fmt.Sprintf("Expected one of %s, got '%s'", strings.Join(dayPositions, ", "), chosen))
			}
			var kind = next()
			var days, grouped = dayGroups[kind]
			if !grouped {
				if !slices.Contains(weekdayNames, kind) {
					timeTriggerError(fmt.Sprintf("Expected day, weekday, weekendDay or one of %s, got '%s'", strings.Join(weekdayNames, ", "), kind))
				}
				days = []string{kind}
			}
			rule.positions = []int{dayPositionNumbers[index]}
			rule.weekdays = days
		}

		switch rule.unit {
		case "week":
			if next() != "on" {
				timeTriggerError("A weekly repeat needs its days, such as: every week on mon, fri")
			}
			for slices.Contains(weekdayNames, peek()) {
				rule.weekdays = append(rule.weekdays, next())
			}
			if len(rule.weekdays) == 0 {
				timeTriggerError("Expected weekdays: " + strings.Join(weekdayNames, ", "))
			}
		case "month":
			if next() != "on" {
				timeTriggerError("A monthly repeat needs its day, such as: every month on 1, 15 or: every month on last weekday")
			}
			if slices.Contains(dayPositions, peek()) {
				position()
				break
			}
			for {
				var day, err = strconv.Atoi(peek())
				if err != nil {
					break
				}
				next()
				if day < 1 || day > 31 {
					timeTriggerError(fmt.Sprintf("There is no day %d in a month", day))
				}
				rule.monthDays = append(rule.monthDays, day)
			}
			if len(rule.monthDays) == 0 {
				timeTriggerError("Expected days of the month from 1 to 31")
			}
		case "year":
			if next() != "in" {
				timeTriggerError("A yearly repeat needs its months, such as: every year in mar, jul")
			}
			for slices.Contains(monthNames, peek()) {
				rule.months = append(rule.months, slices.Index(monthNames, next())+1)
			}
			if len(rule.months) == 0 {
				timeTriggerError("Expected months: " + strings.Join(monthNames, ", "))
			}
			if peek() == "on" {
				next()
				position()
			}
		}

		if left := peek(); left != "" {
			timeTriggerError(fmt.Sprintf("Didn't expect '%s'", left))
		}
	}

	// Sunrise and sunset store no rule for the plain daily repeat. A clock time always does.
	if !sunEvent || rule.unit != "day" || rule.interval != 1 {
		params["WFRecurrence"] = rule.stored()
	}

	return params
}

// clockTime reads "14:07", or "2:07" with am or pm either attached or as the next word.
func clockTime(word string, meridiem string, fail func(string)) map[string]any {
	var clock = strings.ToLower(word)
	for _, suffix := range []string{"am", "pm"} {
		if trimmed, ok := strings.CutSuffix(clock, suffix); ok {
			clock = trimmed
			meridiem = suffix
		}
	}

	var hourText, minuteText, found = strings.Cut(clock, ":")
	var hour, hourErr = strconv.Atoi(hourText)
	var minute, minuteErr = strconv.Atoi(minuteText)
	if !found || hourErr != nil || minuteErr != nil || len(minuteText) != 2 || minute < 0 || minute > 59 {
		fail(fmt.Sprintf("Expected a time, sunrise or sunset, got '%s'", word))
	}

	if meridiem == "" {
		if hour < 0 || hour > 23 {
			fail(fmt.Sprintf("Invalid hour in '%s'", word))
		}
	} else {
		if hour < 1 || hour > 12 {
			fail(fmt.Sprintf("Invalid hour in '%s %s'", word, meridiem))
		}
		hour %= 12
		if meridiem == "pm" {
			hour += 12
		}
	}

	return map[string]any{"hour": hour, "minute": minute}
}

// stored is the rule the way Shortcuts saves it, which is Foundation's Calendar.RecurrenceRule.
func (rule repeatRule) stored() map[string]any {
	var weekdays = []map[string]any{}
	for _, name := range weekdayNames {
		if slices.Contains(rule.weekdays, name) {
			weekdays = append(weekdays, map[string]any{"every": name})
		}
	}

	var months = []map[string]any{}
	for _, month := range sortedUnique(rule.months) {
		months = append(months, map[string]any{"index": month, "isLeapMonth": false})
	}

	return map[string]any{
		"calendar":           repeatCalendar(),
		"daysOfTheMonth":     sortedUnique(rule.monthDays),
		"daysOfTheYear":      []int{},
		"frequency":          repeatFrequencies[rule.unit],
		"hours":              []int{},
		"interval":           rule.interval,
		"matchingPolicy":     "nextTimePreservingSmallerComponents",
		"minutes":            []int{},
		"months":             months,
		"repeatedTimePolicy": "first",
		"seconds":            []int{},
		"setPositions":       append([]int{}, rule.positions...),
		"weekdays":           weekdays,
		"weeks":              []int{},
	}
}

func sortedUnique(numbers []int) []int {
	var sorted = append([]int{}, numbers...)
	slices.Sort(sorted)
	return slices.Compact(sorted)
}

// repeatCalendar is the calendar saved with a rule. Its time zone is the one the rule runs in, so it has to be
// this device's. Foundation refuses a calendar without all of these.
func repeatCalendar() []byte {
	var zone = deviceTimeZone()
	if zone == "" {
		parserError("Couldn't read this device's time zone, which a Time of Day trigger needs")
	}

	var calendar, err = json.Marshal(map[string]any{
		"current":                1,
		"identifier":             "gregorian",
		"timeZone":               map[string]string{"identifier": zone},
		"firstWeekday":           1,
		"minimumDaysInFirstWeek": 1,
	})
	if err != nil {
		parserError(err.Error())
	}

	return calendar
}

// ===================================
// DECOMPILE
// ===================================

// timeTriggerValue writes stored parameters back as what follows "#trigger time", removing the keys it used.
// It returns "" when something in them has no Cherri word.
func timeTriggerValue(params map[string]any) string {
	var event, _ = params["WFTimeEvent"].(string)
	var value string

	switch event {
	case "", "time":
		var components, ok = params["WFTimeComponents"].(map[string]any)
		if !ok {
			return ""
		}
		var hour, hourOK = plistInt(components["hour"])
		var minute, minuteOK = plistInt(components["minute"])
		if !hourOK || !minuteOK {
			return ""
		}
		value = fmt.Sprintf("%02d:%02d", hour, minute)
	case "sunrise", "sunset":
		value = event
		if stored, chosen := params["WFTimeOffset"].(string); chosen {
			var found string
			for word, start := range timeOffsets {
				for _, direction := range []string{"before", "after"} {
					if stored == start+"_"+direction {
						found = word + " " + direction
					}
				}
			}
			if found == "" {
				return ""
			}
			value += " " + found
		}
	default:
		return ""
	}

	if stored, repeats := params["WFRecurrence"]; repeats {
		var words, ok = repeatWords(stored)
		if !ok {
			return ""
		}
		value += words
	}

	// A sunrise or sunset trigger can still carry a clock time picked before the switch. It does nothing.
	for _, key := range []string{"WFTimeEvent", "WFTimeComponents", "WFTimeOffset", "WFRecurrence"} {
		delete(params, key)
	}

	return value
}

// repeatWords writes a stored rule back as " every ...", or "" for the plain daily repeat.
func repeatWords(stored any) (string, bool) {
	var rule, ok = stored.(map[string]any)
	if !ok {
		return "", false
	}
	for _, key := range []string{"daysOfTheYear", "weeks", "hours", "minutes", "seconds"} {
		if list, _ := rule[key].([]any); len(list) > 0 {
			return "", false
		}
	}

	var frequency, frequencyOK = plistInt(rule["frequency"])
	var interval, intervalOK = plistInt(rule["interval"])
	if !intervalOK {
		interval = 1
	}

	var unit string
	for name, number := range repeatFrequencies {
		if frequencyOK && number == frequency {
			unit = name
		}
	}
	if unit == "" || interval < 1 {
		return "", false
	}

	var weekdays []string
	var list, _ = rule["weekdays"].([]any)
	for _, item := range list {
		var day, _ = item.(map[string]any)
		var name, _ = day["every"].(string)
		if len(day) != 1 || !slices.Contains(weekdayNames, name) {
			return "", false
		}
		weekdays = append(weekdays, name)
	}

	var monthDays, monthDaysOK = plistInts(rule["daysOfTheMonth"])
	var positions, positionsOK = plistInts(rule["setPositions"])
	if !monthDaysOK || !positionsOK {
		return "", false
	}

	var months []string
	list, _ = rule["months"].([]any)
	for _, item := range list {
		var month, _ = item.(map[string]any)
		var index, indexOK = plistInt(month["index"])
		var leap, _ = month["isLeapMonth"].(bool)
		if !indexOK || leap || index < 1 || index > 12 {
			return "", false
		}
		months = append(months, monthNames[index-1])
	}

	var every = " every " + unit
	if interval != 1 {
		every = fmt.Sprintf(" every %d %ss", interval, unit)
	}

	// The "On the..." wheels, when used.
	var position string
	if len(positions) > 0 {
		var index = slices.Index(dayPositionNumbers, positions[0])
		var kind = dayKind(weekdays)
		if len(positions) != 1 || index < 0 || kind == "" {
			return "", false
		}
		position = dayPositions[index] + " " + kind
	}

	switch unit {
	case "day":
		if len(weekdays)+len(monthDays)+len(months)+len(positions) > 0 {
			return "", false
		}
		if interval == 1 {
			return "", true
		}
		return every, true
	case "week":
		if len(weekdays) == 0 || len(monthDays)+len(months)+len(positions) > 0 {
			return "", false
		}
		return every + " on " + strings.Join(weekdays, ", "), true
	case "month":
		if len(months) > 0 {
			return "", false
		}
		if position != "" && len(monthDays) == 0 {
			return every + " on " + position, true
		}
		if position != "" || len(weekdays) > 0 || len(monthDays) == 0 {
			return "", false
		}
		var days []string
		for _, day := range monthDays {
			days = append(days, strconv.Itoa(day))
		}
		return every + " on " + strings.Join(days, ", "), true
	default:
		if len(months) == 0 || len(monthDays) > 0 || (position == "" && len(weekdays) > 0) {
			return "", false
		}
		every += " in " + strings.Join(months, ", ")
		if position != "" {
			every += " on " + position
		}
		return every, true
	}
}

// dayKind names the second wheel's choice from the weekdays it stored.
func dayKind(weekdays []string) string {
	if len(weekdays) == 1 {
		return weekdays[0]
	}
	for name, days := range dayGroups {
		if len(days) == len(weekdays) && !slices.ContainsFunc(days, func(day string) bool { return !slices.Contains(weekdays, day) }) {
			return name
		}
	}
	return ""
}

// plistInt reads a number however the plist decoder typed it.
func plistInt(value any) (int, bool) {
	switch number := value.(type) {
	case uint64:
		return int(number), true
	case int64:
		return int(number), true
	case int:
		return number, true
	case float64:
		return int(number), number == float64(int(number))
	}
	return 0, false
}

func plistInts(value any) ([]int, bool) {
	var list, _ = value.([]any)
	var numbers []int
	for _, item := range list {
		var number, ok = plistInt(item)
		if !ok {
			return nil, false
		}
		numbers = append(numbers, number)
	}
	return numbers, true
}
