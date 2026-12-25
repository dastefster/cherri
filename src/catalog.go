// ===================================
// Cherri Action Catalog
// v0.0.8 BUILD 2026-12-25 13:00
// Exports every standard Cherri action as JSON so the app can build its action picker and parameter help.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"encoding/json"
	"fmt"
	"slices"
	"sort"
	"strings"
)

// ===================================
// CATALOG SHAPE
// ===================================

type catalogParam struct {
	Name     string   `json:"name"`
	Type     string   `json:"type"`
	Values   []string `json:"values,omitempty"`
	Optional bool     `json:"optional,omitempty"`
	Literal  bool     `json:"literal,omitempty"`
	Repeats  bool     `json:"repeats,omitempty"`
	Qty      bool     `json:"qty,omitempty"`
	Default  string   `json:"default,omitempty"`
	// App says that this takes an app, so the form can offer the App Store search.
	App bool `json:"app,omitempty"`
}

type catalogAction struct {
	Name string `json:"name"`
	// The identifier written into a Shortcut's plist (is.workflow.actions.gettext), so the app can name an action it finds in a shortcut file.
	Identifier  string         `json:"identifier,omitempty"`
	Title       string         `json:"title,omitempty"`
	Description string         `json:"description,omitempty"`
	Warning     string         `json:"warning,omitempty"`
	Category    string         `json:"category"`
	Subcategory string         `json:"subcategory,omitempty"`
	Params      []catalogParam `json:"params"`
	Returns     string         `json:"returns,omitempty"`
	MacOnly     bool           `json:"macOnly,omitempty"`
	NonMacOnly  bool           `json:"nonMacOnly,omitempty"`
	MinVersion  float64        `json:"minVersion,omitempty"`
	MaxVersion  float64        `json:"maxVersion,omitempty"`
	// Note is what the person has to pick or set up themselves, because code can't.
	Note string `json:"note,omitempty"`
	// Find describes the filter of a Find action, and FoldedInto names the action a Filter action is listed under.
	Find       *catalogFind `json:"find,omitempty"`
	FoldedInto string       `json:"foldedInto,omitempty"`
}

type catalogCategory struct {
	ID    string `json:"id"`
	Title string `json:"title"`
}

type catalog struct {
	CompilerVersion string            `json:"compilerVersion"`
	Categories      []catalogCategory `json:"categories"`
	Actions         []catalogAction   `json:"actions"`
	Triggers        []catalogTrigger  `json:"triggers"`
	Schedule        catalogSchedule   `json:"schedule"`
	Apps            []catalogApp      `json:"apps"`
}

// ===================================
// CATEGORIES
// ===================================

// Same display names the upstream docs generator uses.
func categoryTitle(id string) string {
	switch id {
	case "pdf":
		return "PDF"
	case "a11y":
		return "Accessibility"
	case "intelligence":
		return "Apple Intelligence"
	case "thirdparty":
		return "Third-Party Apps"
	}
	if id == "" {
		return id
	}

	return strings.ToUpper(id[:1]) + id[1:]
}

// Actions written in Cherri don't record which file they came from when everything is loaded at once, so this
// reads the embedded action files and matches each `action ...` line to a registered action name.
func categoriesFromFiles() map[string]string {
	var result = map[string]string{}
	var entries, dirErr = stdActions.ReadDir("actions")
	if dirErr != nil {
		return result
	}

	for _, entry := range entries {
		if entry.IsDir() || !strings.HasSuffix(entry.Name(), ".cherri") {
			continue
		}
		var category = strings.TrimSuffix(entry.Name(), ".cherri")
		var data, readErr = stdActions.ReadFile("actions/" + entry.Name())
		if readErr != nil {
			continue
		}

		for _, line := range strings.Split(string(data), "\n") {
			if !strings.HasPrefix(line, "action ") {
				continue
			}
			var fields = strings.Fields(line)

			// Toggle sets generate a `set` and a `toggle` action from one line, named after the last word.
			if len(fields) > 2 && fields[1] == "toggleSet" {
				for _, token := range fields[2:] {
					if strings.HasPrefix(token, "'") || token == "mac" || token == "!mac" {
						continue
					}
					if cut := strings.IndexAny(token, "([{"); cut >= 0 {
						token = token[:cut]
					}
					for _, prefix := range []string{"set", "toggle"} {
						if _, registered := actions[prefix+token]; registered {
							result[prefix+token] = category
						}
					}
					break
				}
				continue
			}

			for _, token := range fields[1:] {
				// Quoted tokens are short identifiers, which can coincide with a real action name.
				if strings.HasPrefix(token, "'") {
					continue
				}
				if cut := strings.IndexAny(token, "(:{"); cut >= 0 {
					token = token[:cut]
				}
				if _, registered := actions[token]; registered {
					result[token] = category
					break
				}
			}
		}
	}

	return result
}

// ===================================
// HIDDEN VALUES AND ACTIONS
// ===================================

// Actions the compiler still accepts so older code keeps working, but the picker shouldn't offer. rawAction only exists once something has been compiled, so without this it would come and go.
var hiddenActions = []string{"findEmail", "findMessage", "rawAction"}

// Names the compiler still accepts so older code keeps working, but the picker shouldn't offer.
var hiddenEnumValues = map[string][]string{
	"filesSortBy": {"Creation Date", "Last Modified Date"},
	"contactSortBy": {"Creation Date", "Last Modified Date", "Contact Photo", "Phone Numbers", "Email Addresses",
		"Street Addresses", "URLs", "Relationship to Me", "Notes", "File Size"},
}

func offeredValues(enum string) []string {
	return slices.DeleteFunc(slices.Clone(getEnum(enum)), func(value string) bool {
		return slices.Contains(hiddenEnumValues[enum], value)
	})
}

// ===================================
// NOTES
// ===================================

const focusNote = "The Focus has to be set up in Settings, under Focus. Cherri can't check that for you."
const playlistNote = "Cherri can't see your playlists, so type the name exactly as it shows in Music."
const albumNote = "Cherri can't see your albums, so type the name exactly as it shows in Photos."
const shortcutNote = "Cherri can't see your other shortcuts, so type the name exactly as it shows in Shortcuts."

// Most actions that leave something to pick say so in their own description. These are the rest.
var actionNotes = map[string]string{
	"playMusic":       "Pick the music in Shortcuts after you export, or pass it in from another action.",
	"setFocusMode":    focusNote,
	"toggleFocusMode": focusNote,
	"turnFocusOff":    focusNote,
	"addToPlaylist":   playlistNote,
	"savePhoto":       albumNote,
	"removeFromAlbum": albumNote,
	"run":             shortcutNote,
	"openShortcut":    shortcutNote,
}

// macActions are the ones Shortcuts only has on a Mac, though the compiler doesn't say so.
var macActions = []string{"hideApp", "hideAllApps", "quitApp", "quitAllApps", "killApp", "killAllApps"}

// takesApp reports whether a parameter names an app.
func takesApp(action string, name string) bool {
	return strings.HasSuffix(strings.ToLower(name), "appid") || (name == "except" && strings.HasSuffix(action, "AllApps"))
}

// defaultText is a parameter's default in words, for the form to show.
func defaultText(param parameterDefinition) string {
	if param.defaultValue == "\n" {
		return "new line"
	}

	var parts, isList = param.defaultValue.([]actionArgument)
	if !isList {
		return fmt.Sprintf("%v", param.defaultValue)
	}
	if param.validType == Quantity && len(parts) == 2 {
		return fmt.Sprintf("%v %v", parts[0].value, parts[1].value)
	}
	if len(parts) == 4 {
		if fmt.Sprint(parts[0].value) == "0" {
			return "black"
		}
		return "white"
	}

	return ""
}

// ===================================
// EXPORT
// ===================================

// ActionCatalog returns every standard action, with its parameters and allowed values, as a JSON document.
func ActionCatalog() (result string, err error) {
	compileLock.Lock()
	defer compileLock.Unlock()

	var restoreOutput = captureOutput()
	var failure any
	func() {
		defer func() { failure = recover() }()

		prepareArgs("")
		ensureStandardActions()
	}()
	var output = strings.TrimSpace(restoreOutput())
	resetParser()

	if failure != nil {
		return "", fmt.Errorf("could not load actions: %v\n%s", failure, output)
	}

	var fileCategories = categoriesFromFiles()
	var seenCategories = map[string]bool{}
	var list = []catalogAction{}

	for name, def := range actions {
		if slices.Contains(hiddenActions, name) {
			continue
		}
		var category = def.doc.category
		if category == "" {
			category = fileCategories[name]
		}
		if category == "" {
			category = "other"
		}
		seenCategories[category] = true

		var params = []catalogParam{}
		for _, param := range def.parameters {
			var entry = catalogParam{
				Name: param.name,
				Type: string(param.validType),
				// A parameter with a default can be left out too, even where its definition doesn't say so.
				Optional: param.optional || param.defaultValue != nil,
				Literal:  param.literal,
				Repeats:  param.infinite,
				Qty:      param.qty,
				App:      takesApp(name, param.name),
			}
			if param.enum != "" {
				entry.Type = param.enum
				entry.Values = offeredValues(param.enum)
			}
			if param.defaultValue != nil {
				entry.Default = defaultText(param)
			}
			params = append(params, entry)
		}

		var identifier = fullIdentifier(name, def)
		var folded = foldedInto(name, identifier)
		var find = findCatalog(identifier)
		// Only the action that's listed carries the filter, and only if it's one of the spec's two calls.
		if find != nil && (folded != "" || (name != find.Find && name != find.Filter)) {
			find = nil
		}

		list = append(list, catalogAction{
			Name:        name,
			Identifier:  identifier,
			Title:       def.doc.title,
			Description: def.doc.description,
			Warning:     def.doc.warning,
			Category:    category,
			Subcategory: def.doc.subcategory,
			Params:      params,
			Returns:     string(def.outputType),
			MacOnly:     def.macOnly || slices.Contains(macActions, name),
			NonMacOnly:  def.nonMacOnly,
			MinVersion:  def.minVersion,
			MaxVersion:  def.maxVersion,
			Note:        actionNotes[name],
			Find:        find,
			FoldedInto:  folded,
		})
	}

	sort.Slice(list, func(i, j int) bool {
		if list[i].Category != list[j].Category {
			return list[i].Category < list[j].Category
		}
		return list[i].Name < list[j].Name
	})

	var categories = []catalogCategory{}
	for id := range seenCategories {
		categories = append(categories, catalogCategory{ID: id, Title: categoryTitle(id)})
	}
	sort.Slice(categories, func(i, j int) bool { return categories[i].Title < categories[j].Title })

	var encoded, jsonErr = json.Marshal(catalog{
		CompilerVersion: version,
		Categories:      categories,
		Actions:         list,
		Triggers:        triggerCatalog(),
		Schedule:        scheduleOptions(),
		Apps:            shortNameApps(),
	})
	if jsonErr != nil {
		return "", jsonErr
	}

	return string(encoded), nil
}
