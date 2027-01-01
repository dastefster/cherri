package main

// Find and Filter actions take a `where` clause, which is written to the Shortcut as a content filter:
//
//	const fam = findContacts("Name", "A to Z", 5) where "Group" == "Fam" && "Birthday" isToday
//
// Every stored shape here was read from shortcuts made in the Shortcuts app. To add another Find action, give it a
// contentFilterSpec. Imports of Find actions without one keep their filter as a raw action.

import (
	"fmt"
	"maps"
	"math"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"
)

const (
	contentFilterKey       = "WFContentItemFilter"
	predicateTableType     = "WFContentPredicateTableTemplate"
	linkStateType          = "WFLinkDynamicOptionSubstitutableState"
	sortPropertyKey        = "WFContentItemSortProperty"
	sortOrderKey           = "WFContentItemSortOrder"
	limitEnabledKey        = "WFContentItemLimitEnabled"
	limitNumberKey         = "WFContentItemLimitNumber"
	contentInputKey        = "WFContentItemInputParameter"
	contactHandleStateType = "WFContactHandleSubstitutableState"
	contentLimitDefault    = 5 // What Shortcuts uses when Limit is on and the number was never changed.
)

type filterKind int

const (
	filterText filterKind = iota
	filterPhone
	filterEmail
	filterChoice
	filterBool
	filterDate
	filterTimestamp
	filterSize
	filterRequiredDate
	filterDuration
	filterNumber
	filterTags
	filterClock
	filterRate
	filterLinked
	filterSender
)

// filterLink builds what Shortcuts stores for something picked from the user's own, like a folder, from the name
// written in code. An ID that is the same as the title is one code can't know, so it has to be picked in Shortcuts.
type filterLink func(name string) (title string, id string)

type filterField struct {
	name     string // As the Shortcuts menu shows it.
	property string // As the Shortcut stores it.
	kind     filterKind
}

type filterOperator struct {
	word   string
	code   int
	count  int  // How many values follow the word.
	period bool // A number and a unit follow, like "3 weeks".
}

type filterUnit struct {
	word string
	code int
}

type filterRow struct {
	field    filterField
	operator filterOperator
	values   []actionArgument
	unit     int
	id       string // The ID of a linked item, when code writes it.
	locked   bool   // The row Shortcuts always applies.
}

type contentFilter struct {
	prefix int
	rows   []filterRow
	// then narrows down the results with more filters, one action each. Shortcuts can't match all of some comparisons
	// and any of others in a single filter.
	then []*contentFilter
}

type contentFilterSpec struct {
	find   string // The call for searching everything. Empty when the action only narrows down a list.
	filter string // The call for narrowing down a list.
	fields []filterField
	// sortNames holds the menu names that are stored under another name.
	sortNames map[string]string
	// choiceDefaults are built-in choices Shortcuts stores in lowercase, by property.
	choiceDefaults map[string][]string
	// choices are the only values a property has, by property.
	choices map[string][]string
	// clockUnits adds seconds, minutes and hours to the units of a period.
	clockUnits bool
	// units replaces the units of a period or a duration, by property.
	units map[string][]filterUnit
	// required is the property whose row can't be removed. It applies to every result, even when the other rows match any.
	required string
	// defaultWhere is what Shortcuts uses, but doesn't store, when the filter was never touched.
	defaultWhere string
	// operators replaces the comparisons a property offers, by property.
	operators map[string][]filterOperator
	// links are the properties picked from the user's own, by property.
	links map[string]filterLink
	// intent describes the app behind the action, which Shortcuts stores on the action.
	intent appIntent
	// boundedFirst is the property whose first row is marked that way. Rows added after it offer more comparisons.
	boundedFirst string
	// unsetTrue are the yes or no properties whose row stores no value while it says yes.
	unsetTrue []string
}

func (spec *contentFilterSpec) operatorsFor(field filterField) []filterOperator {
	if operators, found := spec.operators[field.property]; found {
		return operators
	}

	return operatorsFor(field.kind)
}

var textFields = []string{
	"Name", "First Name", "Middle Name", "Last Name", "Nickname", "Prefix", "Suffix", "Phonetic First Name",
	"Phonetic Middle Name", "Phonetic Last Name", "Company", "Job Title", "Department", "Notes", "Street Addresses",
	"URLs", "File Extension", "File Path",
}

var contentFilterSpecs = map[string]*contentFilterSpec{
	"is.workflow.actions.filter.contacts": {
		find:   "findContacts",
		filter: "filterContacts",
		fields: append(namedFields(textFields, filterText),
			filterField{"Group", "Group", filterChoice},
			filterField{"Relationship to Me", "Relationship to Me", filterChoice},
			filterField{"Phone Numbers", "Phone Numbers", filterPhone},
			filterField{"Email Addresses", "Email Addresses", filterEmail},
			filterField{"Birthday", "Birthday", filterDate},
			filterField{"Date Created", "Creation Date", filterTimestamp},
			filterField{"Date Modified", "Last Modified Date", filterTimestamp},
			filterField{"Has Photo", "Has Photo", filterBool},
		),
		sortNames: map[string]string{"Date Created": "Creation Date", "Date Modified": "Last Modified Date"},
		choiceDefaults: map[string][]string{
			"Relationship to Me": {"mother", "father", "parent", "brother", "sister", "son", "daughter", "child",
				"friend", "spouse", "partner", "assistant", "manager", "other"},
		},
	},
	"is.workflow.actions.filter.files": {
		filter: "filterFiles",
		fields: append(namedFields([]string{"Name", "File Extension", "File Path"}, filterText),
			filterField{"File Size", "File Size", filterSize},
			filterField{"Date Created", "Creation Date", filterTimestamp},
			filterField{"Date Modified", "Last Modified Date", filterTimestamp},
		),
		sortNames:  map[string]string{"Date Created": "Creation Date", "Date Modified": "Last Modified Date"},
		clockUnits: true,
	},
	"is.workflow.actions.filter.calendarevents": {
		find:   "findCalendarEvents",
		filter: "filterCalendarEvents",
		fields: append(namedFields([]string{"Name", "Title", "Location", "Notes", "File Extension", "File Path"}, filterText),
			filterField{"Start Date", "Start Date", filterRequiredDate},
			filterField{"End Date", "End Date", filterDate},
			filterField{"Calendar", "Calendar", filterChoice},
			filterField{"My Status", "My Status", filterChoice},
			filterField{"Duration", "Duration", filterDuration},
			filterField{"Number of Attendees", "Number of Attendees", filterNumber},
			filterField{"Is All Day", "Is All Day", filterBool},
			filterField{"Is Canceled", "Canceled", filterBool},
			filterField{"Organizer Is Me", "Organizer Is Me", filterBool},
			filterField{"Has Alarms", "Has Alarms", filterBool},
			filterField{"Date Created", "Creation Date", filterTimestamp},
			filterField{"Date Modified", "Last Modified Date", filterTimestamp},
		),
		sortNames: map[string]string{"Date Created": "Creation Date", "Date Modified": "Last Modified Date"},
		choices: map[string][]string{
			"My Status": {"Accepted", "Completed", "Declined", "Delegated", "In Process", "Pending", "Tentative", "Unknown"},
		},
		clockUnits:   true,
		required:     "Start Date",
		defaultWhere: `"Start Date" inTheNext 7 days`,
	},
	"is.workflow.actions.filter.reminders": {
		find:   "findReminders",
		filter: "filterReminders",
		fields: append(namedFields([]string{"Name", "Title", "Notes", "URL", "File Extension", "File Path"}, filterText),
			filterField{"Tags", "Tags", filterTags},
			filterField{"List", "List", filterChoice},
			filterField{"Priority", "Priority", filterChoice},
			filterField{"Due Date", "Due Date", filterDate},
			filterField{"Completion Date", "Completion Date", filterDate},
			filterField{"Date Created", "Creation Date", filterTimestamp},
			filterField{"Last Modified Date", "Last Modified Date", filterTimestamp},
			filterField{"Is Completed", "Is Completed", filterBool},
			filterField{"Is Flagged", "Is Flagged", filterBool},
			filterField{"Has Subtasks", "Has Subtasks", filterBool},
			filterField{"Has Alarms", "Has Alarms", filterBool},
		),
		sortNames: map[string]string{"Date Created": "Creation Date"},
		choices: map[string][]string{
			"Priority": {"None", "Low", "Medium", "High"},
		},
		units: map[string][]filterUnit{
			"Due Date":           minuteFilterUnits,
			"Creation Date":      clockFilterUnits,
			"Last Modified Date": clockFilterUnits,
		},
	},
	"is.workflow.actions.filter.photos": {
		find:   "findPhotos",
		filter: "filterPhotos",
		fields: append(namedFields([]string{"Name", "File Extension", "File Path"}, filterText),
			filterField{"Album", "Album", filterChoice},
			filterField{"Media Type", "Media Type", filterChoice},
			filterField{"Photo Type", "Photo Type", filterChoice},
			filterField{"Orientation", "Orientation", filterChoice},
			filterField{"Width", "Width", filterNumber},
			filterField{"Height", "Height", filterNumber},
			filterField{"Duration", "Duration", filterDuration},
			filterField{"Frame Rate", "Frame Rate", filterRate},
			filterField{"Date Taken", "Date Taken", filterTimestamp},
			filterField{"Time Taken", "Time Taken", filterClock},
			filterField{"Date Created", "Creation Date", filterTimestamp},
			filterField{"Date Modified", "Last Modified Date", filterTimestamp},
			filterField{"Is a Screenshot", "Is a Screenshot", filterBool},
			filterField{"Is a Screen Recording", "Is a Screen Recording", filterBool},
			filterField{"Is Favorite", "Is Favorite", filterBool},
		),
		sortNames: map[string]string{"Date Created": "Creation Date", "Date Modified": "Last Modified Date"},
		choices: map[string][]string{
			"Media Type": {"Image", "Video", "Audio"},
			"Photo Type": {"Live Photo", "Burst", "Panorama", "HDR"},
			"Orientation": {"Up", "Down", "Left", "Right", "Up Mirrored", "Down Mirrored", "Left Mirrored",
				"Right Mirrored"},
		},
		units: map[string][]filterUnit{
			"Duration":           durationUnits[:3],
			"Time Taken":         clockFilterUnits[:3],
			"Creation Date":      clockFilterUnits,
			"Last Modified Date": clockFilterUnits,
		},
	},
	"is.workflow.actions.filter.notes": {
		find:   "findNotes",
		filter: "filterNotes",
		fields: append(namedFields([]string{"Name", "Body"}, filterText),
			filterField{"Folder", "Folder", filterLinked},
			filterField{"Tags", "Tags", filterLinked},
			filterField{"Creation Date", "Creation Date", filterDate},
			filterField{"Last Modified Date", "Last Modified Date", filterDate},
		),
		// The Notes menus are shorter than other apps': one comparison each for text, and no "on or" for dates.
		operators: map[string][]filterOperator{
			"Name":               containsOperators,
			"Body":               containsOperators,
			"Folder":             isOperators,
			"Tags":               containsOperators,
			"Creation Date":      noteDateOperators,
			"Last Modified Date": noteDateOperators,
		},
		links:      map[string]filterLink{"Folder": noteFolder, "Tags": noteTag},
		clockUnits: true,
		intent: appIntent{
			name:                    "Notes",
			bundleIdentifier:        "com.apple.mobilenotes",
			appIntentIdentifier:     "NoteEntity",
			requiresAppInstallation: true,
		},
	},
	// Mail calls this Find Messages, and so does Messages.
	"com.apple.mobilemail.MailMessageEntity": {
		find:   "findEmails",
		filter: "filterEmails",
		fields: []filterField{
			{"Subject", "subject", filterText},
			{"Body", "body", filterText},
			{"Date Received", "dateReceived", filterDate},
			{"Read", "isRead", filterBool},
		},
		sortNames: map[string]string{"Subject": "subject", "Body": "body", "Date Received": "dateReceived", "Read": "isRead"},
		operators: map[string][]filterOperator{
			"body": tagOperators,
		},
		clockUnits:   true,
		boundedFirst: "dateReceived",
		intent: appIntent{
			name:                    "Mail",
			bundleIdentifier:        "com.apple.mobilemail",
			appIntentIdentifier:     "MailMessageEntity",
			requiresAppInstallation: true,
		},
	},
	"com.apple.MobileSMS.MessageEntity": {
		find:   "findMessages",
		filter: "filterMessages",
		fields: []filterField{
			{"Sender", "author", filterSender},
			{"Subject", "subject", filterText},
			{"Body", "body", filterText},
			{"Date", "date", filterDate},
			{"Is Read", "isRead", filterBool},
		},
		sortNames: map[string]string{"Subject": "subject", "Body": "body", "Date": "date", "Is Read": "isRead"},
		operators: map[string][]filterOperator{
			"author": choiceOperators,
			"body":   tagOperators,
		},
		clockUnits:   true,
		boundedFirst: "date",
		unsetTrue:    []string{"isRead"},
		intent: appIntent{
			name:                    "Messages",
			bundleIdentifier:        "com.apple.MobileSMS",
			appIntentIdentifier:     "MessageEntity",
			requiresAppInstallation: true,
		},
	},
}

// noteFolder is a folder as Shortcuts stores it. Only the default one has the same ID for everyone.
func noteFolder(name string) (string, string) {
	if strings.EqualFold(name, "Notes") {
		return "Notes", "applenotes:folder/DefaultFolder-CloudKit"
	}

	return name, name
}

// noteTag builds a tag's ID, which is its name as typed, capitals included.
func noteTag(name string) (string, string) {
	var tag = strings.TrimPrefix(name, "#")

	return "#" + tag, "applenotes:tag/" + tag
}

// negatedNames are menu entries for the opposite of a yes or no property.
var negatedNames = map[string]string{
	"Has No Photo":              "Has Photo",
	"Not Read":                  "Read",
	"Not Is Read":               "Is Read",
	"Has No Alarms":             "Has Alarms",
	"Is Not All Day":            "Is All Day",
	"Is Not Canceled":           "Is Canceled",
	"Organizer Is Not Me":       "Organizer Is Me",
	"Is Not Completed":          "Is Completed",
	"Is Not Flagged":            "Is Flagged",
	"Has No Subtasks":           "Has Subtasks",
	"Is Not a Screenshot":       "Is a Screenshot",
	"Is Not a Screen Recording": "Is a Screen Recording",
	"Is Not Favorite":           "Is Favorite",
}

var textOperators = []filterOperator{
	{word: "==", code: 4, count: 1},
	{word: "!=", code: 5, count: 1},
	{word: "contains", code: 99, count: 1},
	{word: "!contains", code: 999, count: 1},
	{word: "beginsWith", code: 8, count: 1},
	{word: "endsWith", code: 9, count: 1},
}

var choiceOperators = textOperators[:2]

var boolOperators = textOperators[:1]

var isOperators = textOperators[:1]

var containsOperators = textOperators[2:3]

// Tags, and the body of an email, can only be checked for containing something.
var tagOperators = textOperators[2:4]

var dateOperators = []filterOperator{
	{word: "==", code: 4, count: 1},
	{word: "!=", code: 5, count: 1},
	{word: ">", code: 2, count: 1},
	{word: ">=", code: 3, count: 1},
	{word: "<", code: 0, count: 1},
	{word: "<=", code: 1, count: 1},
	{word: "<>", code: 1003, count: 2},
	{word: "isToday", code: 1002},
	{word: "inTheLast", code: 1001, count: 1, period: true},
	{word: "inTheNext", code: 1000, count: 1, period: true},
}

// The Created and Modified menus have no "is in the next".
var timestampOperators = dateOperators[:len(dateOperators)-1]

var noteDateOperators = slices.DeleteFunc(slices.Clone(dateOperators), func(o filterOperator) bool {
	return o.word == ">=" || o.word == "<="
})

// filterUnits are NSCalendarUnit values, which is what Shortcuts stores for a period.
var filterUnits = []filterUnit{
	{"days", 16},
	{"weeks", 8192},
	{"months", 8},
	{"years", 4},
}

// requiredDateOperators are the ones that give the search a range to look in.
var requiredDateOperators = slices.DeleteFunc(slices.Clone(dateOperators), func(o filterOperator) bool {
	return slices.Contains([]string{"!=", ">", ">=", "<", "<="}, o.word)
})

var durationUnits = []filterUnit{{"seconds", 128}, {"minutes", 64}, {"hours", 32}, {"days", 16}}

var clockFilterUnits = append([]filterUnit{{"seconds", 128}, {"minutes", 64}, {"hours", 32}}, filterUnits...)

// Some periods go down to minutes, but not seconds.
var minuteFilterUnits = clockFilterUnits[1:]

// sizeUnits are NSByteCountFormatter unit values.
var sizeUnits = []filterUnit{
	{"bytes", 1},
	{"KB", 2},
	{"MB", 4},
	{"GB", 8},
	{"TB", 16},
	{"PB", 32},
	{"EB", 64},
	{"ZB", 128},
}

var sizeOperators = dateOperators[:6]

// A frame rate can only be above or below something.
var rateOperators = []filterOperator{dateOperators[2], dateOperators[4]}

var handleRegex = regexp.MustCompile(`^([^\s@]+@[^\s@]+|[+*#\p{Zs}\d().\-]*\d[+*#\p{Zs}\d().\-]*)$`)

var dateLayouts = []string{"2006-01-02", "2006-01-02 15:04"}

// clockLayouts are matched after spaces are taken out.
var clockLayouts = []string{"15:04", "3:04PM"}

var bareReferenceRegex = regexp.MustCompile(`^@?[\p{L}_][\p{L}\p{N}_]*(\['[^']*'\])?(\.[A-Za-z]+)?$`)

func namedFields(names []string, kind filterKind) (fields []filterField) {
	for _, name := range names {
		fields = append(fields, filterField{name, name, kind})
	}
	return
}

func operatorsFor(kind filterKind) []filterOperator {
	switch kind {
	case filterChoice:
		return choiceOperators
	case filterBool:
		return boolOperators
	case filterTags:
		return tagOperators
	case filterDate, filterRequiredDate:
		return dateOperators
	case filterTimestamp, filterClock:
		return timestampOperators
	case filterRate:
		return rateOperators
	case filterSize, filterDuration, filterNumber:
		return sizeOperators
	default:
		return textOperators
	}
}

// unitsFor lists the units that can follow a comparison's number, if it takes one.
func unitsFor(spec *contentFilterSpec, field filterField, operator filterOperator) []filterUnit {
	var kind = field.kind
	switch {
	case (kind == filterDuration || operator.period) && spec.units[field.property] != nil:
		return spec.units[field.property]
	case kind == filterSize:
		return sizeUnits
	case kind == filterDuration:
		return durationUnits
	case operator.period && spec.clockUnits:
		return clockFilterUnits
	case operator.period:
		return filterUnits
	}

	return nil
}

/* Parsing */

// collectWhereClause reads the `where` clause that can follow a Find or Filter action call.
func collectWhereClause(call string) *contentFilter {
	var spec, supported = contentFilterSpecs[fullIdentifier(call, actions[call])]
	if !whereAhead() {
		if supported && spec.required != "" {
			parserError(fmt.Sprintf("%s() needs a \"%s\" to search in, like: %s(...) where %s", call, spec.required, call, spec.defaultWhere))
		}
		return nil
	}

	if !supported {
		parserError(fmt.Sprintf("%s() doesn't take a 'where' filter.", call))
	}

	skipInlineWhitespace()
	advanceTimes(len("where"))

	var filter = &contentFilter{prefix: -1}
	var group *contentFilter
	var groups []*contentFilter
	for {
		skipWhitespace()
		if char == '(' {
			if spec.required != "" && group != nil {
				parserError("A filter can only have one group in parentheses.")
			}
			group = collectFilterGroup(spec)
			groups = append(groups, group)
		} else {
			filter.rows = append(filter.rows, collectFilterRow(spec))
		}
		if !collectFilterJoin(spec, filter, false) {
			break
		}
	}
	if spec.required == "" && len(groups) > 0 {
		filter = splitFilter(spec, filter, groups)
	}
	if filter.prefix == -1 {
		filter.prefix = conditionFilterPrefixes[And]
	}
	if spec.required != "" {
		return requiredFilter(spec, filter, group)
	}

	return filter
}

// splitFilter sorts out a filter with parentheses. Groups that match the same way as what's around them just join in.
// A group with || next to comparisons with && becomes a filter of its own, which narrows down what the first one found.
func splitFilter(spec *contentFilterSpec, filter *contentFilter, groups []*contentFilter) *contentFilter {
	for _, group := range groups {
		switch {
		case filter.prefix == -1:
			// The parentheses are around the whole filter.
			filter.rows = append(filter.rows, group.rows...)
			filter.prefix = group.prefix
		case group.prefix == -1 || group.prefix == filter.prefix:
			filter.rows = append(filter.rows, group.rows...)
		case filter.prefix == conditionFilterPrefixes[And] && spec.filter != "":
			filter.then = append(filter.then, group)
		default:
			parserError("Shortcuts can't match either one thing or several things together, like (a && b) || c. Use a separate search for each side.")
		}
	}
	if len(filter.rows) == 0 {
		var first = filter.then[0]
		first.then = filter.then[1:]
		return first
	}

	return filter
}

// collectFilterGroup reads the comparisons in parentheses.
func collectFilterGroup(spec *contentFilterSpec) *contentFilter {
	advance()
	var group = &contentFilter{prefix: -1}
	for {
		skipWhitespace()
		if char == '(' {
			parserError("A filter can't have parentheses inside parentheses.")
		}
		group.rows = append(group.rows, collectFilterRow(spec))
		if !collectFilterJoin(spec, group, true) {
			break
		}
	}
	skipWhitespace()
	if char != ')' {
		parserError("Expected && or || and another comparison, or a closing parenthesis.")
	}
	advance()

	return group
}

// requiredFilter puts the row Shortcuts always applies first. The prefix only covers the rows after it, which can
// compare the same property again in any way.
func requiredFilter(spec *contentFilterSpec, filter *contentFilter, group *contentFilter) *contentFilter {
	var isRequired = func(row filterRow) bool { return row.field.property == spec.required }
	var lockedIdx = slices.IndexFunc(filter.rows, func(row filterRow) bool {
		return isRequired(row) && boundsSearch(row.operator.code)
	})
	if lockedIdx == -1 {
		if group != nil && slices.ContainsFunc(group.rows, isRequired) {
			parserError(fmt.Sprintf("\"%s\" always applies, so it goes outside the parentheses. %s", spec.required, requiredFilterHint(spec)))
		}
		if i := slices.IndexFunc(filter.rows, isRequired); i != -1 {
			parserError(fmt.Sprintf("'%s' doesn't work with the \"%s\" that always applies. Use one of: %s",
				filter.rows[i].operator.word, spec.required, operatorWords(requiredDateOperators)))
		}
		parserError(fmt.Sprintf("This filter needs \"%s\", like: where %s", spec.required, spec.defaultWhere))
	}
	var locked = filter.rows[lockedIdx]
	locked.locked = true
	var result = &contentFilter{prefix: conditionFilterPrefixes[And], rows: []filterRow{locked}}
	var others = slices.Delete(slices.Clone(filter.rows), lockedIdx, lockedIdx+1)
	if group != nil {
		if group.prefix == conditionFilterPrefixes[Or] {
			if len(others) > 0 {
				parserError(fmt.Sprintf("Next to a group with '||', the only other comparison can be the \"%s\" that always applies.", spec.required))
			}
			result.prefix = group.prefix
		}
		others = append(others, group.rows...)
	}
	result.rows = append(result.rows, others...)

	return result
}

// boundsSearch reports whether a comparison gives a search a range to look in, which a first date row has to.
func boundsSearch(code int) bool {
	return slices.ContainsFunc(requiredDateOperators, func(o filterOperator) bool { return o.code == code })
}

func operatorWords(operators []filterOperator) string {
	var words []string
	for _, o := range operators {
		words = append(words, o.word)
	}

	return strings.Join(words, " ")
}

func requiredFilterHint(spec *contentFilterSpec) string {
	return fmt.Sprintf(`Write it like: where %s && ("Title" contains "a" || "Title" contains "b")`, spec.defaultWhere)
}

// whereAhead reports whether the word `where` follows on the same line.
func whereAhead() bool {
	var i = idx
	for i < len(chars) && (chars[i] == ' ' || chars[i] == '\t') {
		i++
	}
	var end = i + len("where")
	if i < 0 || end >= len(chars) || string(chars[i:end]) != "where" {
		return false
	}

	return chars[end] == ' ' || chars[end] == '\t' || chars[end] == '\n' || chars[end] == '"'
}

// collectFilterJoin reads the && or || before another comparison, which may be on the next line.
func collectFilterJoin(spec *contentFilterSpec, filter *contentFilter, grouped bool) bool {
	var savedIdx, savedChar, savedLine, savedLineChar = idx, char, lineIdx, lineCharIdx
	skipWhitespace()

	var join tokenType
	switch {
	case char == '&' && next(1) == '&':
		join = And
	case char == '|' && next(1) == '|':
		join = Or
	default:
		idx, char, lineIdx, lineCharIdx = savedIdx, savedChar, savedLine, savedLineChar
		return false
	}

	if join == Or && spec.required != "" && !grouped {
		parserError(fmt.Sprintf("\"%s\" always applies, so '||' has to go in parentheses. %s", spec.required, requiredFilterHint(spec)))
	}
	var prefix = conditionFilterPrefixes[join]
	if filter.prefix != -1 && filter.prefix != prefix {
		parserError("A filter matches either all of its comparisons or any of them, so '&&' and '||' can't be mixed. Put the ones joined by '||' in parentheses.")
	}
	filter.prefix = prefix
	advanceTimes(2)

	return true
}

func collectFilterWord() string {
	var word strings.Builder
	for char != -1 && !strings.ContainsRune(" \t\n{),", char) {
		word.WriteRune(char)
		advance()
	}

	return word.String()
}

func collectFilterRow(spec *contentFilterSpec) filterRow {
	if char != '"' {
		parserError(`Expected a property name in quotes, like: where "Name" contains "Sam"`)
	}
	advance()
	var name = collectString()

	var fieldIdx = slices.IndexFunc(spec.fields, func(f filterField) bool { return f.name == name || f.property == name })
	if fieldIdx == -1 {
		var names []string
		for _, f := range spec.fields {
			names = append(names, f.name)
		}
		var hint string
		if positive, negated := negatedNames[name]; negated && slices.ContainsFunc(spec.fields, func(f filterField) bool { return f.name == positive }) {
			hint = fmt.Sprintf("Write it as \"%s\" == false. ", positive)
		}
		parserError(fmt.Sprintf("'%s' can't be filtered on. %sChoose one of: %s", name, hint, strings.Join(names, ", ")))
	}
	var row = filterRow{field: spec.fields[fieldIdx]}

	skipInlineWhitespace()
	var word = collectFilterWord()
	var operators = spec.operatorsFor(row.field)
	var operatorIdx = slices.IndexFunc(operators, func(o filterOperator) bool { return o.word == word })
	if operatorIdx == -1 {
		parserError(fmt.Sprintf("'%s' doesn't work with \"%s\". Use one of: %s", word, row.field.name, operatorWords(operators)))
	}
	row.operator = operators[operatorIdx]

	for i := 0; i < row.operator.count; i++ {
		row.values = append(row.values, collectFilterValue(row))
	}
	if choices, limited := spec.choices[row.field.property]; limited {
		var choice = row.values[0].value.(string)
		var choiceIdx = slices.IndexFunc(choices, func(c string) bool { return strings.EqualFold(c, choice) })
		if choiceIdx == -1 {
			parserError(fmt.Sprintf("'%s' isn't a \"%s\". Choose one of: %s", choice, row.field.name, strings.Join(choices, ", ")))
		}
		row.values[0].value = choices[choiceIdx]
	}
	if row.field.kind == filterLinked {
		var written = row.values[0].value.(string)
		if strings.TrimSpace(strings.TrimPrefix(written, "#")) == "" {
			parserError(fmt.Sprintf("\"%s\" needs a name.", row.field.name))
		}
		if row.field.property == "Tags" && strings.ContainsAny(written, " \t") {
			parserError(fmt.Sprintf("'%s' isn't a tag. Tags can't have spaces in them.", written))
		}
		row.id = collectLinkID(row)
	}

	if units := unitsFor(spec, row.field, row.operator); units != nil {
		skipInlineWhitespace()
		var unit = collectFilterWord()
		var words []string
		for _, u := range units {
			words = append(words, u.word)
			if strings.EqualFold(unit, u.word) || strings.EqualFold(unit+"s", u.word) {
				row.unit = u.code
			}
		}
		if row.unit == 0 {
			parserError(fmt.Sprintf("Expected a unit (%s), got '%s'.", strings.Join(words, ", "), unit))
		}
	}

	return row
}

// collectLinkID reads the optional ID after a folder or tag name. An import writes it when the name isn't enough.
func collectLinkID(row filterRow) string {
	skipInlineWhitespace()
	if char != '"' && char != '\'' {
		return ""
	}

	return collectFilterValue(row).value.(string)
}

// collectFilterValue reads one value of a comparison and checks it suits the property.
func collectFilterValue(row filterRow) actionArgument {
	skipInlineWhitespace()

	var valueType tokenType
	var value any
	switch {
	case char == -1 || char == '\n' || char == '{':
		parserError(fmt.Sprintf("\"%s\" %s needs a value to compare against.", row.field.name, row.operator.word))
	case char == '"':
		collectStringValue(&valueType, &value)
	case char == '\'':
		advance()
		valueType = RawString
		value = collectRawString()
	case intChar(char):
		var word = collectFilterWord()
		if row.field.kind == filterRate {
			var rate, rateErr = strconv.ParseFloat(word, 64)
			if rateErr != nil {
				parserError(fmt.Sprintf("Expected a number, got '%s'.", word))
			}
			valueType, value = Float, rate
			break
		}
		var number, convErr = strconv.Atoi(word)
		if convErr != nil && row.field.kind == filterSize {
			parserError(fmt.Sprintf("Expected a whole number, a space and a unit, like 50 MB. Got '%s'.", word))
		}
		if convErr != nil {
			parserError(fmt.Sprintf("Expected a whole number, got '%s'.", word))
		}
		valueType, value = Integer, number
	case tokenAhead(True):
		valueType, value = Bool, true
	case tokenAhead(False):
		valueType, value = Bool, false
	default:
		var variable = char == '@'
		if variable {
			advance()
		}
		// A reference ends at the next space, line end or closing parenthesis, whichever comes first.
		var until = ' '
		for i := idx; i < len(chars) && chars[i] != ' '; i++ {
			if chars[i] == '\n' || chars[i] == ')' {
				until = chars[i]
				break
			}
		}
		collectReference(&valueType, &value, &until, variable)
	}

	checkFilterValue(row, valueType, value)

	return actionArgument{valueType: valueType, value: value}
}

func checkFilterValue(row filterRow, valueType tokenType, value any) {
	var name = row.field.name
	if row.operator.period {
		if valueType != Integer {
			parserError(fmt.Sprintf("%s needs a typed number, like: %s 3 weeks", row.operator.word, row.operator.word))
		}
		return
	}

	var isText = valueType == String || valueType == RawString
	switch row.field.kind {
	case filterSize:
		if valueType != Integer {
			parserError(fmt.Sprintf("\"%s\" needs a typed size, like: 50 MB", name))
		}
	case filterDuration:
		if valueType != Integer {
			parserError(fmt.Sprintf("\"%s\" needs a typed length, like: 30 minutes", name))
		}
	case filterNumber:
		if valueType != Integer {
			parserError(fmt.Sprintf("\"%s\" needs a typed whole number.", name))
		}
	case filterRate:
		if valueType != Float {
			parserError(fmt.Sprintf("\"%s\" needs a typed number, like: 29.97", name))
		}
	case filterClock:
		if valueType == Variable {
			return
		}
		if isText {
			if _, ok := parseFilterClock(value.(string)); ok {
				return
			}
		}
		parserError(fmt.Sprintf("\"%s\" needs a date variable or a time written as \"6:30 PM\" or \"18:30\".", name))
	case filterBool:
		if valueType != Bool {
			parserError(fmt.Sprintf("\"%s\" is compared with true or false.", name))
		}
	case filterChoice:
		if !isText || (valueType == String && strings.Contains(value.(string), "{")) {
			parserError(fmt.Sprintf("\"%s\" needs its choice typed out in quotes.", name))
		}
	case filterLinked:
		if !isText || (valueType == String && strings.Contains(value.(string), "{")) {
			parserError(fmt.Sprintf("\"%s\" needs its name typed out in quotes. Shortcuts can't take a variable there.", name))
		}
	case filterSender:
		if !isText || !isHandle(value.(string)) {
			parserError(fmt.Sprintf("\"%s\" needs a phone number or email address typed out in quotes.", name))
		}
	case filterDate, filterTimestamp, filterRequiredDate:
		if valueType == Variable {
			return
		}
		if isText {
			if _, ok := parseFilterDate(value.(string)); ok {
				return
			}
		}
		parserError(fmt.Sprintf("\"%s\" needs a date variable or a date written as \"2027-04-14\".", name))
	default:
		if !isText && valueType != Variable {
			parserError(fmt.Sprintf("\"%s\" needs text in quotes or a variable.", name))
		}
	}
}

func parseFilterDate(text string) (date time.Time, ok bool) {
	for _, layout := range dateLayouts {
		if parsed, err := time.ParseInLocation(layout, text, time.Local); err == nil {
			return parsed, true
		}
	}

	return
}

// parseFilterClock reads a time of day. Shortcuts stores it as a full date, using the day the time was picked.
func parseFilterClock(text string) (date time.Time, ok bool) {
	text = strings.ToUpper(strings.ReplaceAll(text, " ", ""))
	for _, layout := range clockLayouts {
		if clock, err := time.Parse(layout, text); err == nil {
			var today = time.Now().In(time.Local)
			return time.Date(today.Year(), today.Month(), today.Day(), clock.Hour(), clock.Minute(), 0, 0, time.Local), true
		}
	}

	return
}

/* Generating */

// addContentFilter writes what a Find action's parameters can't express one for one.
func addContentFilter(params map[string]any) {
	var spec, found = contentFilterSpecs[getFullActionIdentifier()]
	// A raw action is written exactly as given.
	if !found || (currentAction.identifier != spec.find && currentAction.identifier != spec.filter) {
		return
	}

	if sortBy, isText := params[sortPropertyKey].(string); isText {
		if stored, renamed := spec.sortNames[sortBy]; renamed {
			params[sortPropertyKey] = stored
		}
		// A random sort has no order.
		if sortBy == "Random" {
			delete(params, sortOrderKey)
		}
	}
	if spec.intent != emptyAppIntent {
		maps.Copy(params, appIntentDescriptor(spec.intent))
	}
	// Without this the number is kept but Limit stays off.
	if _, limited := params[limitNumberKey]; limited {
		params[limitEnabledKey] = true
	}
	if currentAction.filter != nil {
		var filter = currentAction.filter
		for _, then := range filter.then {
			params[contentInputKey] = addFilterStep(spec, filter, params)
			filter = then
		}
		addPickNote(spec, filter)
		params[contentFilterKey] = makeContentFilter(spec, filter)
	}
}

// addFilterStep adds an action that does the first part of a filter, and returns its results for the next one.
// Sorting and the limit are left to the last action, or the limit would cut off results the next part still has to see.
func addFilterStep(spec *contentFilterSpec, filter *contentFilter, params map[string]any) WFTextTokenAttachment {
	addPickNote(spec, filter)

	const outputName = "Matches"
	var salt = fmt.Sprintf("%s%d", outputName, len(shortcut.WFWorkflowActions))
	var stepUUID = createUUID(&salt)

	var step = maps.Clone(params)
	for _, key := range []string{sortPropertyKey, sortOrderKey, limitEnabledKey, limitNumberKey} {
		delete(step, key)
	}
	step[contentFilterKey] = makeContentFilter(spec, filter)
	step["CustomOutputName"] = outputName
	step[UUID] = stepUUID
	addAction(getFullActionIdentifier(), step)

	return WFTextTokenAttachment{
		Value:               Value{OutputName: outputName, OutputUUID: stepUUID, Type: "ActionOutput"},
		WFSerializationType: "WFTextTokenAttachment",
	}
}

// addPickNote goes in ahead of the action it's about, which hasn't been added yet.
func addPickNote(spec *contentFilterSpec, filter *contentFilter) {
	if names := namesToPick(spec, filter); len(names) > 0 {
		addStdAction("comment", map[string]any{"WFCommentActionText": pickNote(names)})
	}
}

// namesToPick lists the folders in a filter whose ID code can't know.
func namesToPick(spec *contentFilterSpec, filter *contentFilter) (names []string) {
	for _, row := range filter.rows {
		if row.field.kind != filterLinked {
			continue
		}
		var title, id = spec.links[row.field.property](row.values[0].value.(string))
		if row.id != "" {
			id = row.id
		}
		if id == title && !slices.Contains(names, title) {
			names = append(names, title)
		}
	}

	return
}

const pickNoteStart = "Set up once: in the action below, tap "

var pickNoteRegex = regexp.MustCompile(`^` + pickNoteStart + `(the|each) folder and pick ".+"\.$`)

func pickNote(names []string) string {
	var which = "the"
	if len(names) > 1 {
		which = "each"
	}

	return fmt.Sprintf("%s%s folder and pick \"%s\".", pickNoteStart, which, strings.Join(names, "\" and \""))
}

// isPickNote reports whether this comment is the note compiling adds again, ahead of the action it was written for.
func isPickNote(comment string) bool {
	if !pickNoteRegex.MatchString(comment) || actionIndex+1 >= len(shortcut.WFWorkflowActions) {
		return false
	}
	var next = peekActions(1)
	var spec, found = contentFilterSpecs[next.WFWorkflowActionIdentifier]
	if !found || spec.links == nil {
		return false
	}
	// An action that is kept raw doesn't get the note back, so its note stays.
	var _, problem = decompContentFind(spec, &next)

	return problem == ""
}

func makeContentFilter(spec *contentFilterSpec, filter *contentFilter) map[string]any {
	var templates = []any{}
	var firstSeen bool
	for _, row := range filter.rows {
		var template = map[string]any{
			"Property":  row.field.property,
			"Operator":  row.operator.code,
			"Removable": true,
			"Values":    makeFilterValues(spec, row),
		}
		if row.locked {
			template["Removable"] = false
			template["Bounded"] = true
		}
		if row.field.property == spec.boundedFirst && !firstSeen {
			firstSeen = true
			if boundsSearch(row.operator.code) {
				template["Bounded"] = true
			}
		}
		templates = append(templates, template)
	}

	return map[string]any{
		"Value": map[string]any{
			"WFActionParameterFilterPrefix":    filter.prefix,
			"WFContentPredicateBoundedDate":    false,
			"WFActionParameterFilterTemplates": templates,
		},
		"WFSerializationType": predicateTableType,
	}
}

func makeFilterValues(spec *contentFilterSpec, row filterRow) map[string]any {
	// The editor stores its unit menu (years) on every row, so match it.
	var values = map[string]any{"Unit": 4}
	if row.operator.period {
		values["Number"] = strconv.Itoa(row.values[0].value.(int))
		values["Unit"] = row.unit
		return values
	}
	if row.field.kind == filterNumber {
		return map[string]any{"Number": strconv.Itoa(row.values[0].value.(int))}
	}
	if row.field.kind == filterRate {
		return map[string]any{"Number": strconv.FormatFloat(row.values[0].value.(float64), 'f', -1, 64)}
	}
	if row.field.kind == filterDuration {
		return map[string]any{"Number": strconv.Itoa(row.values[0].value.(int)), "Unit": row.unit}
	}
	if row.field.kind == filterSize {
		values["Number"] = strconv.Itoa(row.values[0].value.(int))
		values["ByteCountUnit"] = row.unit
		return values
	}

	for i, arg := range row.values {
		switch row.field.kind {
		case filterDate, filterTimestamp, filterRequiredDate, filterClock:
			var key = "Date"
			if i == 1 {
				key = "AnotherDate"
			}
			if arg.valueType == Variable {
				values[key] = variableValue(arg.value.(varValue))
			} else if row.field.kind == filterClock {
				values[key], _ = parseFilterClock(arg.value.(string))
			} else {
				values[key], _ = parseFilterDate(arg.value.(string))
			}
		case filterBool:
			values["Bool"] = arg.value
		case filterSender:
			values["ContactHandle"] = map[string]any{
				"Value":               handleCardValue(arg.value.(string)),
				"WFSerializationType": contactHandleStateType,
			}
		case filterLinked:
			var title, id = spec.links[row.field.property](arg.value.(string))
			if row.id != "" {
				id = row.id
			}
			var label = map[string]any{"key": title}
			values["Enumeration"] = map[string]any{
				"Value":               map[string]any{"title": label, "subtitle": label, "identifier": id},
				"WFSerializationType": linkStateType,
			}
		case filterChoice:
			var choice = arg.value.(string)
			if lower := strings.ToLower(choice); slices.Contains(spec.choiceDefaults[row.field.property], lower) {
				choice = lower
			}
			values["Enumeration"] = map[string]any{
				"Value":               choice,
				"WFSerializationType": "WFStringSubstitutableState",
			}
		case filterPhone:
			values["Phone"] = filterTextValue(arg)
		case filterEmail:
			values["Email"] = filterTextValue(arg)
		default:
			values["String"] = filterTextValue(arg)
		}
	}

	return values
}

func filterTextValue(arg actionArgument) any {
	switch arg.valueType {
	case Variable:
		return attachmentValues(fmt.Sprintf("{%s}", makeVariableReferenceString(arg.value.(varValue))))
	case RawString:
		return arg.value
	default:
		return attachmentValues(arg.value.(string))
	}
}

/* Importing */

// decompContentFind writes a Find or Filter action with its where clause. Anything it can't write back exactly is
// reported as a problem, so the caller can keep the action whole instead of losing part of it.
func decompContentFind(spec *contentFilterSpec, action *ShortcutAction) (code string, problem string) {
	var params = action.WFWorkflowActionParameters
	var known = []string{UUID, "CustomOutputName", contentInputKey, contentFilterKey, sortPropertyKey, sortOrderKey, limitEnabledKey, limitNumberKey}
	if spec.intent != emptyAppIntent {
		known = append(known, appIntentDescriptorKey)
	}
	for key := range params {
		if !slices.Contains(known, key) {
			return "", "it has a setting called " + key
		}
	}

	var call = spec.find
	if call == "" {
		call = spec.filter
	}
	var written = map[string]string{}
	if input, found := params[contentInputKey]; found {
		call = spec.filter
		var reference = decompValue(input)
		if !bareReferenceRegex.MatchString(reference) {
			return "", "its input isn't a variable"
		}
		written[contentInputKey] = reference
	}

	if stored, found := params[sortPropertyKey]; found {
		var name, isText = stored.(string)
		if !isText {
			return "", "its sort property is a variable"
		}
		for menuName, storedName := range spec.sortNames {
			if storedName == name {
				name = menuName
			}
		}
		if !slices.Contains(enumerations[enumerationFor(call, sortPropertyKey)], name) {
			return "", "it sorts by " + name
		}
		written[sortPropertyKey] = strconv.Quote(name)
	}
	// Shortcuts keeps the order left over from an earlier sort. It does nothing without a sort, or with a random one.
	var sorted = written[sortPropertyKey] != "" && written[sortPropertyKey] != strconv.Quote("Random")
	if stored, found := params[sortOrderKey]; found && sorted {
		var name, isText = stored.(string)
		if !isText {
			return "", "its sort order is a variable"
		}
		if !slices.Contains(enumerations[enumerationFor(call, sortOrderKey)], name) {
			return "", "its sort order is " + name
		}
		written[sortOrderKey] = strconv.Quote(name)
	}
	if isTrue(params[limitEnabledKey]) {
		var number, found = params[limitNumberKey]
		if !found {
			written[limitNumberKey] = strconv.Itoa(contentLimitDefault)
		} else if whole, ok := wholeNumber(number); ok {
			written[limitNumberKey] = strconv.Itoa(whole)
		} else if reference := decompValue(number); bareReferenceRegex.MatchString(reference) {
			written[limitNumberKey] = reference
		} else {
			return "", "its limit can't be read"
		}
	}

	// Each call has its own argument order.
	var arguments []string
	var used int
	for i, param := range actions[call].parameters {
		var argument, found = written[param.key]
		if !found {
			argument = "nil"
		}
		arguments = append(arguments, argument)
		if found || !param.optional {
			used = i + 1
		}
	}
	arguments = arguments[:used]
	code = fmt.Sprintf("%s(%s)", call, strings.Join(arguments, ", "))

	if filter, found := params[contentFilterKey]; found {
		var where, filterProblem = decompContentFilter(spec, filter)
		if filterProblem != "" {
			return "", filterProblem
		}
		code += where
	} else if spec.required != "" {
		code += " where " + spec.defaultWhere
	}

	return code, ""
}

// enumerationFor is the name of the enumeration a call's argument accepts, by the argument's key.
func enumerationFor(call string, key string) string {
	for _, param := range actions[call].parameters {
		if param.key == key {
			return param.enum
		}
	}
	return ""
}

// filterTable returns the rows of a stored content filter and how they're joined.
func filterTable(filter any) (table map[string]any, rows []any, ok bool) {
	var outer, isMap = filter.(map[string]any)
	if !isMap || outer["WFSerializationType"] != predicateTableType {
		return
	}
	if table, ok = outer["Value"].(map[string]any); !ok {
		return
	}
	rows, _ = table["WFActionParameterFilterTemplates"].([]any)

	return table, rows, true
}

func decompContentFilter(spec *contentFilterSpec, filter any) (where string, problem string) {
	var table, rows, ok = filterTable(filter)
	if !ok {
		return "", "its filter isn't in a form Cherri knows"
	}
	if len(rows) == 0 {
		if spec.required != "" {
			return "", "its filter has no " + spec.required
		}
		return "", ""
	}
	if isTrue(table["WFContentPredicateBoundedDate"]) {
		return "", "its filter is bounded by date"
	}

	var prefix, isNumber = wholeNumber(table["WFActionParameterFilterPrefix"])
	if !isNumber {
		return "", "its filter doesn't say whether to match all or any"
	}

	var lockedIdx = lockedRow(spec, rows)
	var required string
	var comparisons []string
	for i, row := range rows {
		var template, isMap = row.(map[string]any)
		if !isMap {
			return "", "a filter row can't be read"
		}
		var comparison, rowProblem = decompFilterRow(spec, template)
		if rowProblem != "" {
			return "", rowProblem
		}
		if i == lockedIdx {
			if code, _ := wholeNumber(template["Operator"]); !boundsSearch(code) {
				return "", "its " + spec.required + " uses a comparison that can't come first"
			}
			required = comparison
		} else {
			comparisons = append(comparisons, comparison)
		}
	}
	if spec.required != "" {
		if required == "" {
			return "", "its filter has no " + spec.required
		}
		if prefix == conditionFilterPrefixes[Or] && len(comparisons) > 1 {
			return fmt.Sprintf(" where %s && (%s)", required, strings.Join(comparisons, " || ")), ""
		}
		return " where " + strings.Join(append([]string{required}, comparisons...), " && "), ""
	}

	return " where " + strings.Join(comparisons, fmt.Sprintf(" %s ", convertFilterPrefix(prefix))), ""
}

// lockedRow finds the row Shortcuts always applies, or -1 when there's none.
func lockedRow(spec *contentFilterSpec, rows []any) int {
	if spec.required == "" {
		return -1
	}
	var first = -1
	for i, row := range rows {
		var template, _ = row.(map[string]any)
		if template["Property"] != spec.required {
			continue
		}
		if removable, stored := template["Removable"].(bool); stored && !removable {
			return i
		}
		if first == -1 {
			first = i
		}
	}

	return first
}

func decompFilterRow(spec *contentFilterSpec, template map[string]any) (comparison string, problem string) {
	for key := range template {
		if !slices.Contains([]string{"Property", "Operator", "Values", "Removable", "Bounded"}, key) {
			return "", "a filter row has a setting called " + key
		}
	}

	var property, _ = template["Property"].(string)
	var fieldIdx = slices.IndexFunc(spec.fields, func(f filterField) bool { return f.property == property })
	if fieldIdx == -1 {
		return "", "it filters on " + property
	}
	var field = spec.fields[fieldIdx]
	if isTrue(template["Bounded"]) && field.kind != filterRequiredDate && property != spec.boundedFirst {
		return "", field.name + " is bounded by date"
	}

	var code, isNumber = wholeNumber(template["Operator"])
	var operators = spec.operatorsFor(field)
	var operatorIdx = slices.IndexFunc(operators, func(o filterOperator) bool { return o.code == code })
	if !isNumber || operatorIdx == -1 {
		return "", "it uses an unknown comparison on " + field.name
	}
	var operator = operators[operatorIdx]
	comparison = fmt.Sprintf("%q %s", field.name, operator.word)

	var values, _ = template["Values"].(map[string]any)
	var unreadable = "the value for " + field.name + " can't be written in code"

	if units := unitsFor(spec, field, operator); units != nil {
		var unitKey = "Unit"
		if field.kind == filterSize {
			unitKey = "ByteCountUnit"
		}
		var number, ok = wholeNumber(values["Number"])
		var unit, hasUnit = wholeNumber(values[unitKey])
		var unitIdx = slices.IndexFunc(units, func(u filterUnit) bool { return u.code == unit })
		if !ok || !hasUnit || unitIdx == -1 {
			return "", unreadable
		}
		return fmt.Sprintf("%s %d %s", comparison, number, units[unitIdx].word), ""
	}

	if field.kind == filterNumber {
		var number, ok = wholeNumber(values["Number"])
		if !ok {
			return "", unreadable
		}
		return fmt.Sprintf("%s %d", comparison, number), ""
	}

	if field.kind == filterRate {
		var number, isText = values["Number"].(string)
		var rate, err = strconv.ParseFloat(number, 64)
		if !isText || err != nil {
			return "", unreadable
		}
		return fmt.Sprintf("%s %s", comparison, strconv.FormatFloat(rate, 'f', -1, 64)), ""
	}

	if field.kind == filterSender {
		var stored, found = values["ContactHandle"]
		if !found {
			return "", "no value is filled in for " + field.name
		}
		var handle, ok = decompSender(stored)
		if !ok {
			return "", unreadable
		}
		return comparison + " " + quoteTyped(handle), ""
	}

	if field.kind == filterLinked {
		var stored, found = values["Enumeration"]
		if !found {
			return "", "no value is filled in for " + field.name
		}
		var written, ok = decompLink(spec.links[property], stored)
		if !ok {
			return "", unreadable
		}
		return comparison + " " + written, ""
	}

	var keys []string
	switch field.kind {
	case filterDate, filterTimestamp, filterRequiredDate, filterClock:
		keys = []string{"Date", "AnotherDate"}
	case filterBool:
		keys = []string{"Bool"}
	case filterChoice:
		keys = []string{"Enumeration"}
	case filterPhone:
		keys = []string{"Phone"}
	case filterEmail:
		keys = []string{"Email"}
	default:
		keys = []string{"String"}
	}

	if _, found := values["Bool"]; !found && slices.Contains(spec.unsetTrue, property) {
		return comparison + " true", ""
	}

	for i := 0; i < operator.count; i++ {
		var stored, found = values[keys[i]]
		if !found {
			return "", "no value is filled in for " + field.name
		}
		var written, ok = decompFilterValue(field.kind, stored)
		if !ok {
			return "", unreadable
		}
		if choices, limited := spec.choices[property]; limited && !slices.Contains(choices, strings.Trim(written, `"`)) {
			return "", "it filters on an unknown " + field.name
		}
		comparison += " " + written
	}

	return comparison, ""
}

// decompLink writes a picked folder or tag by name, followed by its ID when the name doesn't lead to it.
func decompLink(link filterLink, stored any) (written string, ok bool) {
	var state, isMap = stored.(map[string]any)
	if !isMap || state["WFSerializationType"] != linkStateType {
		return "", false
	}
	var value, _ = state["Value"].(map[string]any)
	var title, _ = value["title"].(map[string]any)
	var name, _ = title["key"].(string)
	var id, _ = value["identifier"].(string)
	if name == "" || id == "" {
		return "", false
	}
	written = quoteTyped(name)
	if _, derived := link(name); derived != id {
		written += " " + quoteTyped(id)
	}

	return written, true
}

// isHandle reports whether this is something a message can come from: a phone number or an email address.
func isHandle(text string) bool {
	return handleRegex.MatchString(text)
}

// decompSender reads the phone number or email address a sender row looks for, leaving the rest of the contact's
// card behind.
func decompSender(stored any) (string, bool) {
	var state, _ = stored.(map[string]any)
	if state["WFSerializationType"] != contactHandleStateType {
		return "", false
	}
	var handles, ok = storedContacts(state["Value"], true)
	if !ok || len(handles) != 1 || !isHandle(handles[0]) {
		return "", false
	}

	return handles[0], true
}

// quoteTyped writes typed text as a string. Braces would be read back as a variable, so that text is written raw.
func quoteTyped(text string) string {
	if strings.ContainsAny(text, "{}") {
		return fmt.Sprintf("'%s'", strings.ReplaceAll(text, "'", `\'`))
	}

	return decompValue(text)
}

func decompFilterValue(kind filterKind, stored any) (written string, ok bool) {
	switch kind {
	case filterBool:
		if flag, isBool := stored.(bool); isBool {
			return strconv.FormatBool(flag), true
		}
		var number, isNumber = wholeNumber(stored)
		return strconv.FormatBool(number == 1), isNumber
	case filterChoice:
		var choice, isMap = stored.(map[string]any)
		if !isMap {
			return "", false
		}
		var name, isText = choice["Value"].(string)
		if !isText || strings.ContainsAny(name, "{}") {
			return "", false
		}
		return fmt.Sprintf("\"%s\"", escapeString(name)), true
	case filterDate, filterTimestamp, filterRequiredDate, filterClock:
		if date, isDate := stored.(time.Time); isDate {
			var local = date.In(time.Local)
			if kind == filterClock {
				return fmt.Sprintf("\"%s\"", local.Format("3:04 PM")), true
			}
			var layout = dateLayouts[1]
			if local.Hour() == 0 && local.Minute() == 0 {
				layout = dateLayouts[0]
			}
			return fmt.Sprintf("\"%s\"", local.Format(layout)), true
		}
		var reference = decompValue(stored)
		return reference, bareReferenceRegex.MatchString(reference)
	default:
		if text, isText := stored.(string); isText {
			return quoteTyped(text), true
		}
		written = decompValue(stored)
		var quoted = len(written) > 1 && strings.HasPrefix(written, `"`) && strings.HasSuffix(written, `"`)
		return written, quoted || bareReferenceRegex.MatchString(written)
	}
}

func wholeNumber(value any) (number int, ok bool) {
	switch n := value.(type) {
	case uint64:
		return int(n), true
	case int64:
		return int(n), true
	case int:
		return n, true
	case float64:
		return int(n), n == math.Trunc(n)
	case string:
		var parsed, err = strconv.Atoi(n)
		return parsed, err == nil
	}

	return 0, false
}

func isTrue(value any) bool {
	if flag, isBool := value.(bool); isBool {
		return flag
	}
	var number, ok = wholeNumber(value)

	return ok && number == 1
}

// makeContentFindCode writes an imported Find or Filter action, keeping it whole when code can't express all of it.
func makeContentFindCode(spec *contentFilterSpec, action *ShortcutAction) string {
	if actions[spec.filter] == nil {
		checkMissingStandardInclude(&action.WFWorkflowActionIdentifier, false)
	}

	var call, problem = decompContentFind(spec, action)
	if problem != "" {
		return keptAsRaw(action, problem)
	}
	var name, _, _ = strings.Cut(call, "(")
	writeIncludeFor(name)

	return call
}

/* Keeping what can't be expressed */

// hasFilterRows reports whether an action has a filter that would be lost if it were written without it.
func hasFilterRows(action *ShortcutAction) bool {
	var filter, found = action.WFWorkflowActionParameters[contentFilterKey]
	if !found {
		return false
	}
	var _, rows, ok = filterTable(filter)

	return !ok || len(rows) > 0
}

// keptAsRaw writes an action whole, with a note saying why, when writing it as a call would drop part of its filter.
func keptAsRaw(action *ShortcutAction, reason string) string {
	var advice = "Check this action after compiling."
	// A raw filter keeps pointing at the old actions, and compiling gives them new identifiers.
	if readsActionOutput(action.WFWorkflowActionParameters[contentFilterKey]) {
		advice = "Pick the variables inside its filter again after compiling."
	}
	insertCodeComment(fmt.Sprintf("TODO: Kept as a raw action so its filter isn't lost: %s. %s", reason, advice))
	decompWarning("A filter was kept as a raw action: " + reason)

	return makeRawAction(action)
}

// readsActionOutput reports whether a stored value uses another action's output anywhere inside it.
func readsActionOutput(value any) bool {
	switch v := value.(type) {
	case map[string]any:
		if v["OutputUUID"] != nil {
			return true
		}
		for _, item := range v {
			if readsActionOutput(item) {
				return true
			}
		}
	case []any:
		return slices.ContainsFunc(v, readsActionOutput)
	}

	return false
}

// isPredicateTable reports whether a raw action's parameter is a content filter, which has to stay a plain dictionary.
func isPredicateTable(value any) bool {
	var table, isMap = value.(map[string]any)

	return isMap && table["WFSerializationType"] == predicateTableType
}

// restorePredicateValues puts back what JSON can't carry: dates come through as text and whole numbers as decimals.
func restorePredicateValues(key string, value any) any {
	switch v := value.(type) {
	case map[string]any:
		for k, item := range v {
			v[k] = restorePredicateValues(k, item)
		}
	case []any:
		for i, item := range v {
			v[i] = restorePredicateValues(key, item)
		}
	case float64:
		if v == math.Trunc(v) {
			return int(v)
		}
	case string:
		if key == "Date" || key == "AnotherDate" {
			if date, err := time.Parse(time.RFC3339, v); err == nil {
				return date
			}
		}
	}

	return value
}
