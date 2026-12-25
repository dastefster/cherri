// ===================================
// Cherri Find Catalog
// v0.0.1 BUILD 2026-12-25 09:10
// Describes the 'where' filter of every Find action for the app's filter builder: fields, comparisons, units, choices and the sort orders that fit. Everything comes from the compiler's own specs, so the menus can't offer what it won't accept.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"slices"
)

// ===================================
// SHAPE
// ===================================

type catalogComparison struct {
	Word  string `json:"word"`
	Title string `json:"title"`
	// How many values follow the word.
	Values int `json:"values,omitempty"`
	// The units that follow the value, if it takes one.
	Units []string `json:"units,omitempty"`
	// Period says that the value is a number of units (3 weeks) instead of a value of the field's own kind.
	Period bool `json:"period,omitempty"`
}

type catalogFindField struct {
	Name string `json:"name"`
	// The menu's name for the opposite of a yes or no field.
	Negated string `json:"negated,omitempty"`
	// text, choice, bool, date, clock, size, duration, number, rate, link or sender.
	Kind        string              `json:"kind"`
	Comparisons []catalogComparison `json:"comparisons"`
	// Choices are the only values there are. Suggestions are the built-in ones, next to the person's own.
	Choices     []string `json:"choices,omitempty"`
	Suggestions []string `json:"suggestions,omitempty"`
	Prompt      string   `json:"prompt,omitempty"`
	Note        string   `json:"note,omitempty"`
}

type catalogFind struct {
	// The call for searching everything, empty when there's only one for narrowing down a list.
	Find   string `json:"find,omitempty"`
	Filter string `json:"filter"`
	// The order each call takes its arguments in: input, sort, order and limit.
	FindArguments   []string `json:"findArguments,omitempty"`
	FilterArguments []string `json:"filterArguments"`
	// Required is the field that every filter starts with, and FirstWords the comparisons it can use there.
	Required   string   `json:"required,omitempty"`
	FirstWords []string `json:"firstWords,omitempty"`
	// Start is the field a new row begins on.
	Start  string              `json:"start"`
	Fields []catalogFindField  `json:"fields"`
	Orders map[string][]string `json:"orders"`
	// Sources are the actions whose result this one can narrow down, so the app can offer those variables first.
	Sources []string `json:"sources"`
}

// ===================================
// MENU ORDER AND WORDING
// ===================================

type findMenu struct {
	start  string
	fields []string
	// exactly lists the date fields whose menu says "is exactly" where the others say "is on".
	exactly []string
	// orders replaces the usual sort orders of a field.
	orders  map[string][]string
	sources []string
}

var ascendingOrders = []string{"Ascending", "Descending"}

// findMenus holds what the compiler has no need for: the order of each menu, and a few of its words.
var findMenus = map[string]findMenu{
	"is.workflow.actions.filter.contacts": {
		start: "Group",
		fields: []string{"Group", "First Name", "Middle Name", "Last Name", "Phone Numbers", "Email Addresses",
			"Street Addresses", "URLs", "Birthday", "Relationship to Me", "Has Photo", "Prefix", "Suffix", "Nickname",
			"Phonetic First Name", "Phonetic Last Name", "Phonetic Middle Name", "Company", "Job Title", "Department",
			"Notes", "File Extension", "File Path", "Date Created", "Date Modified", "Name"},
		sources: []string{"findContacts", "filterContacts", "selectContact", "getContacts"},
	},
	"is.workflow.actions.filter.files": {
		start:   "File Size",
		fields:  []string{"File Size", "File Extension", "File Path", "Date Created", "Date Modified", "Name"},
		sources: []string{"filterFiles", "selectFile", "getFile", "getFileFromFolder", "getFolderContents", "getSelectedFiles"},
	},
	"is.workflow.actions.filter.calendarevents": {
		start: "Calendar",
		fields: []string{"Start Date", "End Date", "Is All Day", "Calendar", "Location", "Has Alarms", "Duration",
			"Is Canceled", "My Status", "Organizer Is Me", "Number of Attendees", "Title", "Notes", "File Extension",
			"File Path", "Date Created", "Date Modified", "Name"},
		exactly: []string{"Start Date", "End Date", "Date Created", "Date Modified"},
		sources: []string{"findCalendarEvents", "filterCalendarEvents"},
	},
	"is.workflow.actions.filter.reminders": {
		start: "List",
		fields: []string{"Title", "Notes", "Due Date", "Priority", "Is Completed", "Is Flagged", "Completion Date",
			"List", "Tags", "URL", "Has Subtasks", "Has Alarms", "File Extension", "File Path", "Date Created",
			"Last Modified Date", "Name"},
		exactly: []string{"Date Created", "Last Modified Date"},
		sources: []string{"findReminders", "filterReminders", "getUpcomingReminders"},
	},
	"is.workflow.actions.filter.photos": {
		start: "Album",
		fields: []string{"Album", "Width", "Height", "Date Taken", "Time Taken", "Media Type", "Photo Type",
			"Is a Screenshot", "Is a Screen Recording", "Duration", "Frame Rate", "Orientation", "Is Favorite",
			"File Extension", "File Path", "Date Created", "Date Modified", "Name"},
		exactly: []string{"Time Taken", "Date Created", "Date Modified"},
		sources: []string{"findPhotos", "filterPhotos", "selectPhotos", "getLatestPhotos", "getLatestScreenshots",
			"getLatestVideos", "getLatestLivePhotos", "getLatestBursts", "getLastImport"},
	},
	"is.workflow.actions.filter.notes": {
		start:   "Name",
		fields:  []string{"Name", "Body", "Folder", "Tags", "Creation Date", "Last Modified Date"},
		exactly: []string{"Creation Date", "Last Modified Date"},
		orders:  map[string][]string{"Name": ascendingOrders},
		sources: []string{"findNotes", "filterNotes"},
	},
	"com.apple.mobilemail.MailMessageEntity": {
		start:   "Date Received",
		fields:  []string{"Date Received", "Subject", "Body", "Read"},
		exactly: []string{"Date Received"},
		orders:  map[string][]string{"Body": ascendingOrders},
		sources: []string{"findEmails", "filterEmails"},
	},
	"com.apple.MobileSMS.MessageEntity": {
		start:   "Date",
		fields:  []string{"Date", "Sender", "Subject", "Body", "Is Read"},
		exactly: []string{"Date"},
		orders:  map[string][]string{"Subject": ascendingOrders, "Body": ascendingOrders},
		sources: []string{"findMessages", "filterMessages"},
	},
}

var textComparisonTitles = map[string]string{
	"==": "is", "!=": "is not", "contains": "contains", "!contains": "does not contain", "beginsWith": "begins with",
	"endsWith": "ends with",
}

var numberComparisonTitles = map[string]string{
	"==": "is", "!=": "is not", ">": "is greater than", ">=": "is greater than or equal to", "<": "is less than",
	"<=": "is less than or equal to",
}

var dateComparisonTitles = map[string]string{
	"==": "is on", "!=": "is not on", ">": "is after", ">=": "is on or after", "<": "is before", "<=": "is on or before",
	"<>": "is between", "isToday": "is today", "inTheLast": "is in the last", "inTheNext": "is in the next",
}

var exactComparisonTitles = map[string]string{"==": "is exactly", "!=": "is not exactly"}

// ownNames are the fields filled from what the person has, which Cherri can't see.
var ownNames = map[string]struct{ prompt, note string }{
	"Group":              {"Group name", "Cherri can't see your groups, so type the name exactly as it shows in Contacts."},
	"Relationship to Me": {"Your own label", ""},
	"Calendar":           {"Calendar name", "Cherri can't see your calendars, so type the name exactly as it shows in Calendar."},
	"List":               {"List name", "Cherri can't see your lists, so type the name exactly as it shows in Reminders."},
	"Album":              {"Album name", "Cherri can't see your albums, so type the name exactly as it shows in Photos."},
	"Folder": {"Folder name", "Only the main Notes folder can be set from code. For any other folder, including Imported Notes, " +
		"tap it in Shortcuts after you export and pick it once."},
	"Tags": {"Tag name", "Type the tag exactly as it shows in Notes, capitals included. A tag that doesn't exist stops the shortcut with an error."},
}

// ===================================
// BUILDING
// ===================================

func findFieldKind(kind filterKind) string {
	switch kind {
	case filterChoice:
		return "choice"
	case filterBool:
		return "bool"
	case filterDate, filterTimestamp, filterRequiredDate:
		return "date"
	case filterClock:
		return "clock"
	case filterSize:
		return "size"
	case filterDuration:
		return "duration"
	case filterNumber:
		return "number"
	case filterRate:
		return "rate"
	case filterLinked:
		return "link"
	case filterSender:
		return "sender"
	default:
		return "text"
	}
}

// sortOrders are the two ways Shortcuts sorts each kind of field.
func sortOrders(kind string) []string {
	switch kind {
	case "date", "clock":
		return []string{"Latest First", "Oldest First"}
	case "size", "number", "rate", "bool":
		return []string{"Smallest First", "Biggest First"}
	case "duration":
		return []string{"Shortest First", "Longest First"}
	case "choice", "link":
		return ascendingOrders
	default:
		return []string{"A to Z", "Z to A"}
	}
}

func comparisonTitle(kind string, exactly bool, word string) string {
	switch kind {
	case "date", "clock":
		if title, found := exactComparisonTitles[word]; found && exactly {
			return title
		}
		return dateComparisonTitles[word]
	case "size", "duration", "number", "rate":
		return numberComparisonTitles[word]
	default:
		return textComparisonTitles[word]
	}
}

func findField(spec *contentFilterSpec, menu findMenu, field filterField) catalogFindField {
	var entry = catalogFindField{Name: field.name, Kind: findFieldKind(field.kind)}
	for negated, positive := range negatedNames {
		// Mail and Messages word theirs differently, and each only knows its own.
		if positive == field.name && field.kind == filterBool {
			entry.Negated = negated
		}
	}
	for _, operator := range spec.operatorsFor(field) {
		var comparison = catalogComparison{
			Word:   operator.word,
			Title:  comparisonTitle(entry.Kind, slices.Contains(menu.exactly, field.name), operator.word),
			Values: operator.count,
			Period: operator.period,
		}
		for _, unit := range unitsFor(spec, field, operator) {
			comparison.Units = append(comparison.Units, unit.word)
		}
		entry.Comparisons = append(entry.Comparisons, comparison)
	}

	entry.Choices = spec.choices[field.property]
	entry.Suggestions = spec.choiceDefaults[field.property]
	if own, found := ownNames[field.name]; found && entry.Choices == nil {
		entry.Prompt, entry.Note = own.prompt, own.note
	}
	if field.name == "Tags" && field.kind == filterTags {
		// A reminder's tag is only looked for, so a wrong one finds nothing instead of failing.
		entry.Note = "Type the tag as it shows in Reminders."
	}
	if field.name == "Folder" && field.kind == filterLinked {
		entry.Suggestions = []string{"Notes"}
	}
	if field.kind == filterSender {
		entry.Prompt = "Phone number or email"
	}

	return entry
}

// argumentOrder names a call's arguments in the order it takes them.
func argumentOrder(call string) (order []string) {
	var roles = map[string]string{contentInputKey: "input", sortPropertyKey: "sort", sortOrderKey: "order", limitNumberKey: "limit"}
	if call == "" {
		return nil
	}
	for _, param := range actions[call].parameters {
		order = append(order, roles[param.key])
	}

	return
}

func findCatalog(identifier string) *catalogFind {
	var spec, found = contentFilterSpecs[identifier]
	var menu, listed = findMenus[identifier]
	if !found || !listed {
		return nil
	}

	var result = &catalogFind{
		Find:            spec.find,
		Filter:          spec.filter,
		FindArguments:   argumentOrder(spec.find),
		FilterArguments: argumentOrder(spec.filter),
		Required:        spec.required,
		Start:           menu.start,
		Orders:          map[string][]string{},
		Sources:         menu.sources,
	}
	if spec.required != "" {
		for _, operator := range requiredDateOperators {
			result.FirstWords = append(result.FirstWords, operator.word)
		}
	}
	for _, name := range menu.fields {
		var idx = slices.IndexFunc(spec.fields, func(f filterField) bool { return f.name == name })
		if idx == -1 {
			continue
		}
		var field = findField(spec, menu, spec.fields[idx])
		result.Fields = append(result.Fields, field)
		result.Orders[name] = sortOrders(field.Kind)
		if orders, replaced := menu.orders[name]; replaced {
			result.Orders[name] = orders
		}
	}

	return result
}

// foldedInto is the Find action that also stands for this Filter action, so the picker lists the two as one.
func foldedInto(name string, identifier string) string {
	var spec, found = contentFilterSpecs[identifier]
	if !found || spec.find == "" || spec.filter != name {
		return ""
	}

	return spec.find
}
