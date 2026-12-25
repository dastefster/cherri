// ===================================
// Cherri AI Prompt Tests
// v0.0.1 BUILD 2026-12-25 14:19
// Keeps the AI instruction doc (CherriAIPrompt.swift) true. The triggers, Find fields, app names, action list and enums in it are written from the compiler's own catalog, and every example in it has to compile. Run with UPDATE_AI_PROMPT=1 to rewrite those lists after a compiler change.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"encoding/json"
	"fmt"
	"os"
	"regexp"
	"slices"
	"sort"
	"strings"
	"testing"
)

// ===================================
// THE DOC
// ===================================

const promptPath = "../../CherriApp/CherriApp/CherriAIPrompt.swift"
const promptStart = "static let text = #\"\"\"\n"
const promptEnd = "\n\"\"\"#"

func readPrompt(t *testing.T) (file string, text string) {
	t.Helper()
	var data, err = os.ReadFile(promptPath)
	if err != nil {
		t.Skip("the app's source isn't next to this build")
	}
	file = string(data)
	var start = strings.Index(file, promptStart)
	var end = strings.LastIndex(file, promptEnd)
	if start == -1 || end < start {
		t.Fatal("can't find the prompt text")
	}

	return file, file[start+len(promptStart) : end]
}

func promptCatalog(t *testing.T) (result catalog) {
	t.Helper()
	var data, err = ActionCatalog()
	if err == nil {
		err = json.Unmarshal([]byte(data), &result)
	}
	if err != nil {
		t.Fatal(err)
	}

	return
}

// ===================================
// WRITTEN LISTS
// ===================================

// taughtActions are the ones worth teaching: on an iPhone, current, and part of iOS itself.
func taughtActions(list catalog) (taught []catalogAction) {
	for _, action := range list.Actions {
		var retired = action.MaxVersion > 0 && action.MaxVersion < 27
		if retired || action.MacOnly || action.Category == "thirdparty" || action.Subcategory == "Craft" {
			continue
		}
		taught = append(taught, action)
	}
	sort.Slice(taught, func(i, j int) bool { return taught[i].Name < taught[j].Name })

	return
}

func isFindCall(name string) bool {
	for _, spec := range contentFilterSpecs {
		if name == spec.find || name == spec.filter {
			return true
		}
	}

	return false
}

func actionLines(list catalog) (lines []string) {
	for _, action := range taughtActions(list) {
		var params []string
		for _, param := range action.Params {
			var kind, mark = param.Type, ""
			switch {
			case param.Qty:
				kind = "qty(number, " + param.Type + ")"
			case isFindCall(action.Name) && strings.HasSuffix(param.Type, "SortBy"):
				kind = "sortField"
			case isFindCall(action.Name) && param.Values != nil:
				kind = "sortOrder"
			}
			if param.Optional {
				mark = "?"
			}
			params = append(params, kind+" "+mark+param.Name)
		}
		var line = action.Name + "(" + strings.Join(params, ", ") + ")"
		if isFindCall(action.Name) {
			line += " where ..."
		}
		if action.Returns != "" {
			line += ": " + action.Returns
		}
		lines = append(lines, line)
	}

	return
}

func enumLines(list catalog) (lines []string) {
	var enums = map[string][]string{}
	for _, action := range taughtActions(list) {
		if isFindCall(action.Name) {
			continue
		}
		for _, param := range action.Params {
			if param.Values != nil {
				enums[param.Type] = param.Values
			}
		}
	}
	for name, values := range enums {
		lines = append(lines, name+": "+strings.Join(values, " | "))
	}
	sort.Strings(lines)

	return
}

func appLines(list catalog) []string {
	var names []string
	for _, app := range list.Apps {
		names = append(names, app.Name)
	}
	sort.Strings(names)

	return []string{strings.Join(names, " | ")}
}

// ===================================
// WRITTEN TRIGGERS
// ===================================

// What the person has to pick by hand for each trigger, in the words of a TODO comment.
var promptPicks = map[string]string{
	"alarm":        "one specific alarm",
	"arrive":       "the place",
	"leave":        "the place",
	"nfc":          "the tag",
	"wallet":       "a card, or any other merchant",
	"app":          "an app that isn't in APP NAMES",
	"notification": "an app that isn't in APP NAMES",
	"sound":        "a sound that isn't listed",
	"email":        "one mail account",
}

// Summaries that read better to a model than the picker's own.
var promptSummaries = map[string]string{
	"battery":      "runs when the battery level equals, rises above or falls below that percent. Any number from 0 to 100 goes where 20 is.",
	"email":        "runs when an email comes in that matches every part you write.",
	"message":      "runs when a text message comes in that matches every part you write.",
	"notification": "runs when an app sends a notification that matches every part you write.",
	"nfc":          "runs when an NFC tag is tapped.",
}

func words(options []catalogOption) string {
	var list []string
	for _, option := range options {
		if option.Value != "" {
			list = append(list, option.Value)
		}
	}

	return strings.Join(list, "|")
}

func triggerPattern(trigger catalogTrigger, schedule catalogSchedule) string {
	var parts = []string{"#trigger " + trigger.Trigger}
	for _, field := range trigger.Fields {
		var part string
		switch field.Kind {
		case "choice":
			part = words(field.Options)
			if field.Options[0].Value == "" {
				part = "[" + part + "]"
			}
		case "toggle":
			part = "[" + field.Keyword + "]"
		case "lines":
			part = "[\"name\", \"name\"]"
		case "addresses":
			part = "[" + field.Keyword + " \"address\", \"address\"]"
			if field.Phones {
				part = "[" + field.Keyword + " \"number or address\", \"...\"]"
			}
		case "address":
			part = "[" + field.Keyword + " \"address\"]"
		case "text":
			part = "[" + field.Keyword + " \"text\"]"
		case "percent":
			part = "20"
		case "apps":
			part = "[\"app\", \"app\"]"
		case "choices":
			part = words(field.Options)
			if field.Quoted {
				part = "\"" + strings.ReplaceAll(part, "|", "\"|\"") + "\""
			}
			part = strings.TrimSpace(field.Keyword+" "+part) + ", ..."
			part = "[" + part + "]"
		case "timeRange":
			part = "[16:00 to 21:00]"
		case "schedule":
			part = "7:30 AM|sunrise|sunset [" + words(schedule.Offsets) + " before|after] [repeat]"
		}
		parts = append(parts, part)
	}

	return strings.Join(parts, " ")
}

func triggerLines(list catalog) (lines []string) {
	var modes []string
	var focus catalogTrigger
	for _, trigger := range list.Triggers {
		if trigger.Trigger == "focus" {
			if !trigger.Unavailable {
				modes = append(modes, trigger.Fixed)
				focus = trigger
			}
			continue
		}
		var summary = promptSummaries[trigger.ID]
		if summary == "" {
			summary = lowerFirst(trigger.Summary)
		}
		var line = triggerPattern(trigger, list.Schedule) + " : " + summary
		if pick := promptPicks[trigger.ID]; pick != "" {
			line += " TODO: " + pick + "."
		}
		lines = append(lines, line)
	}

	return append(lines, "#trigger focus "+strings.Join(modes, "|")+" "+words(focus.Fields[0].Options)+
		" : runs when that Focus turns on (enable) or off (disable). TODO: any other Focus.")
}

func lowerFirst(text string) string {
	return strings.ToLower(text[:1]) + text[1:]
}

// ===================================
// WRITTEN FIND FIELDS
// ===================================

var findKinds = []struct{ kind, label string }{
	{"text", "text"}, {"choice", "choice"}, {"bool", "yes/no"}, {"date", "date"}, {"clock", "time"},
	{"number", "number"}, {"size", "size"}, {"duration", "duration"}, {"rate", "number"}, {"link", "text"}, {"sender", "choice"},
}

func comparisonWords(field catalogFindField) (list []string) {
	for _, comparison := range field.Comparisons {
		list = append(list, comparison.Word)
	}

	return
}

// usualWords are the comparisons each kind of field has, which the doc explains once.
var usualWords = map[string][]string{
	"text":     {"==", "!=", "contains", "!contains", "beginsWith", "endsWith"},
	"choice":   {"==", "!="},
	"yes/no":   {"=="},
	"date":     {"==", "!=", ">", ">=", "<", "<=", "<>", "isToday", "inTheLast", "inTheNext"},
	"time":     {"==", "!=", ">", ">=", "<", "<=", "<>", "isToday", "inTheLast"},
	"number":   {"==", "!=", ">", ">=", "<", "<="},
	"size":     {"==", "!=", ">", ">=", "<", "<="},
	"duration": {"==", "!=", ">", ">=", "<", "<="},
}

// fieldNote says what's different about a field: its choices, missing comparisons and smallest unit.
func fieldNote(field catalogFindField, label string) string {
	var notes []string
	if len(field.Choices) > 0 {
		notes = append(notes, strings.Join(field.Choices, " | "))
	} else if len(field.Suggestions) > 0 && field.Name != "Folder" {
		notes = append(notes, strings.Join(field.Suggestions, " | "))
	}

	var has = comparisonWords(field)
	var missing []string
	for _, word := range usualWords[label] {
		if !slices.Contains(has, word) {
			missing = append(missing, word)
		}
	}
	switch {
	case len(missing) == 0:
	case len(missing) <= 2:
		notes = append(notes, "no "+strings.Join(missing, " or "))
	default:
		notes = append(notes, "only "+strings.Join(has, " or "))
	}

	for _, comparison := range field.Comparisons {
		if comparison.Word == "inTheLast" && comparison.Units[0] != "seconds" {
			notes = append(notes, "periods in "+comparison.Units[0]+" or longer")
		}
	}
	if len(notes) == 0 {
		return ""
	}

	return " (" + strings.Join(notes, "; ") + ")"
}

func findLines(list catalog) (lines []string) {
	for _, action := range list.Actions {
		if action.Find == nil || action.FoldedInto != "" {
			continue
		}
		var calls = action.Find.Filter
		if action.Find.Find != "" {
			calls = action.Find.Find + " and " + action.Find.Filter
		}
		lines = append(lines, calls)

		var groups = map[string][]string{}
		var labels []string
		for _, kind := range findKinds {
			for _, field := range action.Find.Fields {
				if field.Kind != kind.kind {
					continue
				}
				if !slices.Contains(labels, kind.label) {
					labels = append(labels, kind.label)
				}
				groups[kind.label] = append(groups[kind.label], "\""+field.Name+"\""+fieldNote(field, kind.label))
			}
		}
		for _, label := range labels {
			lines = append(lines, "- "+label+": "+strings.Join(groups[label], ", "))
		}
		for _, param := range action.Params {
			if param.Values != nil {
				lines = append(lines, "- sortBy: "+strings.Join(param.Values, " | "))
				break
			}
		}
	}

	return
}

// ===================================
// KEEPING THEM CURRENT
// ===================================

func TestAIPromptListsMatchTheCompiler(t *testing.T) {
	var file, text = readPrompt(t)
	var list = promptCatalog(t)
	var updated = text
	for _, block := range []struct {
		heading string
		lines   []string
	}{
		{"TRIGGERS (", triggerLines(list)},
		{"FIND FIELDS (", findLines(list)},
		{"APP NAMES (", appLines(list)},
		{"ACTION LIST (", actionLines(list)},
		{"ENUMS (", enumLines(list)},
	} {
		var start = strings.Index(updated, "\n"+block.heading)
		if start == -1 {
			t.Fatalf("the prompt has no %q section", block.heading)
		}
		start += 1 + strings.Index(updated[start+1:], "\n") + 1
		var end = len(updated)
		if gap := strings.Index(updated[start:], "\n\n"); gap != -1 {
			end = start + gap
		}
		var written, expected = strings.TrimSpace(updated[start:end]), strings.Join(block.lines, "\n")
		if written != expected && os.Getenv("UPDATE_AI_PROMPT") == "" {
			t.Errorf("%s...) is out of date. Run this test with UPDATE_AI_PROMPT=1 and bump the prompt's version.", block.heading)
		}
		updated = updated[:start] + expected + updated[end:]
	}

	if updated != text && os.Getenv("UPDATE_AI_PROMPT") != "" {
		if err := os.WriteFile(promptPath, []byte(strings.Replace(file, text, updated, 1)), 0o644); err != nil {
			t.Fatal(err)
		}
		fmt.Printf("rewrote the lists: %d characters\n", len([]rune(updated)))
	}
}

// ===================================
// EXAMPLES AND RULES
// ===================================

func promptExamples(t *testing.T, text string) (examples [][2]string) {
	t.Helper()
	var start, end = strings.Index(text, "\nEXAMPLES"), strings.Index(text, "\nAPP NAMES (")
	if start == -1 || end < start {
		t.Fatal("can't find the examples")
	}
	for _, block := range strings.Split(text[start:end], "\nRequest: ")[1:] {
		var request, code, _ = strings.Cut(block, "\n")
		examples = append(examples, [2]string{request, strings.TrimSpace(code) + "\n"})
	}

	return
}

func TestAIPromptExamplesCompile(t *testing.T) {
	var _, text = readPrompt(t)
	var examples = promptExamples(t, text)
	if len(examples) < 20 {
		t.Fatalf("only found %d examples", len(examples))
	}
	for _, example := range examples {
		if _, err := Compile(example[1], "Example"); err != nil {
			t.Errorf("%q doesn't compile: %v\n%s", example[0], err, example[1])
		}
	}
}

// Every call written in the rules and examples has to be in the action list the model gets.
func TestAIPromptOnlyNamesRealActions(t *testing.T) {
	var _, text = readPrompt(t)
	var taught = map[string]bool{"qty": true}
	for _, action := range taughtActions(promptCatalog(t)) {
		taught[action.Name] = true
	}
	var prose = text[:strings.Index(text, "\nACTION LIST (")]
	for _, call := range regexp.MustCompile(`\b([a-z]\w*)\(`).FindAllStringSubmatch(prose, -1) {
		if !taught[call[1]] {
			t.Errorf("the prompt uses %s(), which isn't in its action list", call[1])
		}
	}
}

// The version in the text ties a saved answer to the doc it was written with.
func TestAIPromptVersionMatchesItsHeader(t *testing.T) {
	var file, text = readPrompt(t)
	var version = regexp.MustCompile(`v\d+\.\d+\.\d+`)
	if header, stamp := version.FindString(file), version.FindString(text); header != stamp {
		t.Errorf("the header says %s and the prompt says %s", header, stamp)
	}
}
