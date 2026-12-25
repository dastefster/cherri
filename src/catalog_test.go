// ===================================
// Cherri Action Catalog Tests
// v0.0.9 BUILD 2026-12-25 10:29
// Checks the catalog export is valid JSON, covers the standard actions, and stays consistent with Compile.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"encoding/json"
	"slices"
	"strings"
	"testing"
)

// ===================================
// TESTS
// ===================================

func TestActionCatalog(t *testing.T) {
	var raw, err = ActionCatalog()
	if err != nil {
		t.Fatal(err)
	}

	var parsed catalog
	if jsonErr := json.Unmarshal([]byte(raw), &parsed); jsonErr != nil {
		t.Fatalf("catalog is not valid JSON: %v", jsonErr)
	}
	if len(parsed.Actions) < 300 {
		t.Fatalf("expected hundreds of actions, got %d", len(parsed.Actions))
	}

	var byName = map[string]catalogAction{}
	var uncategorized []string
	for _, action := range parsed.Actions {
		byName[action.Name] = action
		if action.Category == "other" {
			uncategorized = append(uncategorized, action.Name)
		}
	}

	for _, name := range []string{"alert", "getText", "downloadURL"} {
		if _, found := byName[name]; !found {
			t.Errorf("expected action %s in the catalog", name)
		}
	}
	t.Logf("%d actions, %d categories, %d uncategorized, %d bytes", len(parsed.Actions), len(parsed.Categories), len(uncategorized), len(raw))
	if len(uncategorized) > 0 {
		t.Logf("uncategorized: %v", uncategorized)
	}
	t.Logf("alert: %+v", byName["alert"])

	// The app names actions found in a shortcut file by this identifier, so every action needs one.
	var missingIdentifier []string
	for _, action := range parsed.Actions {
		if action.Identifier == "" {
			missingIdentifier = append(missingIdentifier, action.Name)
		}
	}
	if len(missingIdentifier) > 0 {
		t.Errorf("actions without an identifier: %v", missingIdentifier)
	}
	// Cherri's getText is "Get Text from Input" (detect.text); the plain Text action is called text.
	if got := byName["text"].Identifier; got != "is.workflow.actions.gettext" {
		t.Errorf("text identifier = %q, want is.workflow.actions.gettext", got)
	}
	if got := byName["getText"].Identifier; got != "is.workflow.actions.detect.text" {
		t.Errorf("getText identifier = %q, want is.workflow.actions.detect.text", got)
	}
}

// Loading actions for the catalog must not break compiling afterward, in either order.
func TestCatalogHidesOldSortNames(t *testing.T) {
	var document, err = ActionCatalog()
	if err != nil {
		t.Fatal(err)
	}
	var parsed catalog
	if err := json.Unmarshal([]byte(document), &parsed); err != nil {
		t.Fatal(err)
	}
	var checked int
	for _, action := range parsed.Actions {
		if !slices.Contains([]string{"filterFiles", "findContacts", "filterContacts", "findCalendarEvents", "filterCalendarEvents", "findReminders", "filterReminders", "findPhotos", "filterPhotos"}, action.Name) {
			continue
		}
		for _, param := range action.Params {
			if param.Name != "sortBy" {
				continue
			}
			checked++
			if !slices.Contains(param.Values, "Date Created") || slices.Contains(param.Values, "Creation Date") || slices.Contains(param.Values, "Notes") {
				t.Errorf("%s offers the wrong sort names: %v", action.Name, param.Values)
			}
		}
	}
	if checked != 9 {
		t.Errorf("expected to check 9 sort menus, checked %d", checked)
	}
}

// An old call that still compiles stays out of the picker.
func TestCatalogHidesOldActions(t *testing.T) {
	var document, err = ActionCatalog()
	if err != nil {
		t.Fatal(err)
	}
	var parsed catalog
	if err := json.Unmarshal([]byte(document), &parsed); err != nil {
		t.Fatal(err)
	}
	var offered []string
	for _, action := range parsed.Actions {
		offered = append(offered, action.Name)
	}
	if slices.Contains(offered, "findEmail") || !slices.Contains(offered, "findEmails") || !slices.Contains(offered, "filterEmails") {
		t.Error("expected findEmails and filterEmails in the picker, without findEmail")
	}
	if slices.Contains(offered, "findMessage") || !slices.Contains(offered, "findMessages") || !slices.Contains(offered, "filterMessages") {
		t.Error("expected findMessages and filterMessages in the picker, without findMessage")
	}
}

func TestCatalogThenCompile(t *testing.T) {
	if _, err := ActionCatalog(); err != nil {
		t.Fatal(err)
	}
	var out, err = Compile("alert(\"hi\")\n", "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !looksLikeShortcut(out) {
		t.Fatal("compile after catalog did not produce a Shortcut")
	}
	if _, err := ActionCatalog(); err != nil {
		t.Fatalf("catalog after compile failed: %v", err)
	}
}

func TestCatalogIsTheSameAfterACompile(t *testing.T) {
	var before = len(loadCatalog(t).Actions)
	if _, err := Compile("rawAction(\"is.workflow.actions.nothing\")\n", "Shortcut"); err != nil {
		t.Fatal(err)
	}
	if after := len(loadCatalog(t).Actions); after != before {
		t.Fatalf("the picker went from %d to %d actions after a compile", before, after)
	}
}

// ===================================
// TRIGGERS
// ===================================

func loadCatalog(t *testing.T) (parsed catalog) {
	var document, err = ActionCatalog()
	if err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal([]byte(document), &parsed); err != nil {
		t.Fatal(err)
	}

	return
}

// Every trigger the compiler knows is offered, and nothing it doesn't.
func TestCatalogTriggersMatchTheCompiler(t *testing.T) {
	var parsed = loadCatalog(t)
	var offered = map[string]bool{}
	var ids = map[string]bool{}
	for _, trigger := range parsed.Triggers {
		if triggerIdentifiers[trigger.Trigger] == "" {
			t.Errorf("%s isn't a trigger", trigger.Trigger)
		}
		if ids[trigger.ID] {
			t.Errorf("%s is listed twice", trigger.ID)
		}
		ids[trigger.ID] = true
		offered[trigger.Trigger] = true
		if trigger.Title == "" || trigger.Category == "" || trigger.Example == "" || trigger.Summary == "" {
			t.Errorf("%s is missing some of its text", trigger.ID)
		}
		for _, field := range trigger.Fields {
			for _, option := range field.Options {
				// Merchants are names, so they show as they are.
				if option.Title == option.Value && !field.Quoted {
					t.Errorf("%s shows the raw word %q", trigger.ID, option.Value)
				}
			}
			if field.Kind == "choice" && !slices.ContainsFunc(field.Options, func(o catalogOption) bool { return o.Value == field.Default }) {
				t.Errorf("%s starts on %q, which isn't in its menu", trigger.ID, field.Default)
			}
		}
	}
	for name := range triggerIdentifiers {
		// These two only exist on a Mac.
		if name != "stageManager" && name != "display" && !offered[name] {
			t.Errorf("#trigger %s isn't offered", name)
		}
	}
	for mode := range triggerFocusModes {
		if mode != "Study" && !ids["focus."+mode] {
			t.Errorf("the %s Focus isn't offered", mode)
		}
	}
	// The examples are shown to people, so they have to work.
	for _, trigger := range parsed.Triggers {
		if trigger.Unavailable {
			continue
		}
		if _, err := Compile(trigger.Example+"\n\nalert(\"hi\")\n", "Shortcut"); err != nil {
			t.Errorf("%s: %v", trigger.Example, err)
		}
	}
}

func TestCatalogScheduleMatchesTheCompiler(t *testing.T) {
	var schedule = loadCatalog(t).Schedule
	var words = func(options []catalogOption) (list []string) {
		for _, option := range options {
			if option.Title == option.Value {
				t.Errorf("the schedule shows the raw word %q", option.Value)
			}
			list = append(list, option.Value)
		}
		return
	}
	if !slices.Equal(words(schedule.Weekdays), weekdayNames) || !slices.Equal(words(schedule.Months), monthNames) || !slices.Equal(words(schedule.Positions), dayPositions) {
		t.Error("the schedule menus don't match the compiler's words")
	}
	for _, word := range words(schedule.Offsets) {
		if timeOffsets[word] == "" {
			t.Errorf("%s isn't an offset", word)
		}
	}
	for _, word := range words(schedule.Units) {
		if repeatFrequencies[word] == 0 {
			t.Errorf("%s isn't a repeat", word)
		}
	}
	if len(schedule.Offsets) != len(timeOffsets) || len(schedule.Units) != len(repeatFrequencies) || len(schedule.DayKinds) != len(dayGroups)+len(weekdayNames) {
		t.Error("a schedule menu is missing something")
	}
}

// ===================================
// FIND
// ===================================

func TestCatalogFindMatchesTheCompiler(t *testing.T) {
	var parsed = loadCatalog(t)
	var byName = map[string]catalogAction{}
	for _, action := range parsed.Actions {
		byName[action.Name] = action
	}

	for identifier, spec := range contentFilterSpecs {
		var primary = spec.find
		if primary == "" {
			primary = spec.filter
		}
		var find = byName[primary].Find
		if find == nil {
			t.Errorf("%s has no filter in the catalog", primary)
			continue
		}
		if spec.find != "" && (byName[spec.filter].FoldedInto != spec.find || byName[spec.filter].Find != nil) {
			t.Errorf("%s should be listed as part of %s", spec.filter, spec.find)
		}
		if len(find.Fields) != len(spec.fields) || len(findMenus[identifier].fields) != len(spec.fields) {
			t.Errorf("%s offers %d of its %d fields", primary, len(find.Fields), len(spec.fields))
		}
		if slices.Contains(find.FilterArguments, "") || slices.Contains(find.FindArguments, "") {
			t.Errorf("%s has an argument the app doesn't know", primary)
		}
		if !slices.ContainsFunc(find.Fields, func(f catalogFindField) bool { return f.Name == find.Start }) {
			t.Errorf("%s starts on %q, which isn't a field", primary, find.Start)
		}
		for _, field := range find.Fields {
			if field.Kind == "bool" && field.Negated == "" {
				t.Errorf("%s has no opposite for %s", primary, field.Name)
			}
			for _, comparison := range field.Comparisons {
				if comparison.Title == "" {
					t.Errorf("%s has no words for %s on %s", primary, comparison.Word, field.Name)
				}
			}
		}
		for _, name := range slices.Concat(findMenus[identifier].exactly, []string{find.Start}) {
			if !slices.ContainsFunc(spec.fields, func(f filterField) bool { return f.name == name }) {
				t.Errorf("%s mentions %q, which isn't a field", primary, name)
			}
		}
		for _, source := range find.Sources {
			if _, found := byName[source]; !found {
				t.Errorf("%s takes the result of %s, which isn't an action", primary, source)
			}
		}

		// Every sort has two orders the compiler accepts.
		var sorts, orders []string
		for _, param := range byName[primary].Params {
			if strings.HasPrefix(param.Name, "sortBy") {
				sorts = param.Values
			}
			if param.Name == "sortOrder" || param.Name == "orderBy" {
				orders = param.Values
			}
		}
		if len(sorts) < 2 || len(orders) < 2 {
			t.Errorf("%s has no sort menus", primary)
		}
		for _, sort := range sorts {
			if sort == "Random" {
				continue
			}
			if len(find.Orders[sort]) != 2 {
				t.Errorf("%s has no orders for %s", primary, sort)
			}
			for _, order := range find.Orders[sort] {
				if !slices.Contains(orders, order) {
					t.Errorf("%s can't sort %s by %s", primary, sort, order)
				}
			}
		}
	}
}

// ===================================
// APPS AND NOTES
// ===================================

func TestCatalogAppsAndNotes(t *testing.T) {
	var parsed = loadCatalog(t)
	if len(parsed.Apps) != len(appIds) || len(parsed.Apps) == 0 {
		t.Errorf("expected %d apps, got %d", len(appIds), len(parsed.Apps))
	}
	for _, app := range parsed.Apps {
		if app.Title == app.Name || app.BundleID == "" {
			t.Errorf("%s is missing its title or bundle ID", app.Name)
		}
	}

	var choosers []string
	var noted int
	for _, action := range parsed.Actions {
		if action.Note != "" {
			noted++
		}
		for _, param := range action.Params {
			if param.App {
				choosers = append(choosers, action.Name)
				break
			}
		}
	}
	if !slices.Contains(choosers, "openApp") || !slices.Contains(choosers, "quitApp") {
		t.Errorf("expected openApp and quitApp to take an app, got %v", choosers)
	}
	t.Log("app choosers:", choosers)
	if noted != len(actionNotes) {
		t.Errorf("%d of %d notes belong to an action", noted, len(actionNotes))
	}
}
