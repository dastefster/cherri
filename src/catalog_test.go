// ===================================
// Cherri Action Catalog Tests
// v0.0.7 BUILD 2026-12-25 07:27
// Checks the catalog export is valid JSON, covers the standard actions, and stays consistent with Compile.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"encoding/json"
	"slices"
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
