// ===================================
// Cherri Sweep Tests
// v0.0.2 BUILD 2026-12-25 13:40
// Compiles every action many ways, imports each result back and compiles it again, and feeds the compiler broken code. Written for the 1.2.0 bug hunt, to catch crashes, freezes and imports that quietly change what an action does.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"encoding/json"
	"fmt"
	"math/rand"
	"regexp"
	"strings"
	"testing"
	"time"

	"howett.net/plist"
)

// ===================================
// HELPERS
// ===================================

// sweepValue is an ordinary value for a parameter, different for each position so a mixed-up argument shows.
func sweepValue(param catalogParam, position int) string {
	switch {
	case param.Qty:
		return fmt.Sprintf("qty(%d, \"%s\")", 7+position, param.Values[0])
	case len(param.Values) > 0:
		return "\"" + param.Values[len(param.Values)-1] + "\""
	case param.App:
		return fmt.Sprintf("\"com.example.app%d\"", position)
	}

	switch param.Type {
	case "rawtext":
		return fmt.Sprintf("'text%dx'", position)
	case "number":
		return fmt.Sprint(40 + position)
	case "float":
		return "0.5"
	case "bool":
		return fmt.Sprint(param.Default != "true")
	case "variable":
		return "@v"
	case "dictionary":
		return "{\"k\": \"v\"}"
	case "array":
		return "[\"monday\"]"
	case "color":
		return "color(0.5, 0.5, 0.5, 1.0)"
	}

	return fmt.Sprintf("\"text%dx\"", position)
}

var sweepUUID = regexp.MustCompile(`[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}`)

// sweepActions lists a shortcut's actions as text that can be compared, without the parts that differ every time.
func sweepActions(t *testing.T, data []byte) (list []string) {
	t.Helper()
	var parsed map[string]any
	if _, err := plist.Unmarshal(data, &parsed); err != nil {
		t.Fatal(err)
	}
	var stored, _ = parsed["WFWorkflowActions"].([]any)
	for _, item := range stored {
		var entry = item.(map[string]any)
		if params, found := entry["WFWorkflowActionParameters"].(map[string]any); found {
			delete(params, "UUID")
			delete(params, "CustomOutputName")
			if len(params) == 0 {
				delete(entry, "WFWorkflowActionParameters")
			}
		}
		var text, _ = json.Marshal(entry)
		list = append(list, sweepUUID.ReplaceAllString(string(text), "UUID"))
	}

	return
}

// ===================================
// EVERY ACTION
// ===================================

func TestCatalogSweepOfEveryAction(t *testing.T) {
	var raw, catalogErr = ActionCatalog()
	if catalogErr != nil {
		t.Fatal(catalogErr)
	}
	var parsed catalog
	if err := json.Unmarshal([]byte(raw), &parsed); err != nil {
		t.Fatal(err)
	}

	var compiled, failed int
	var check = func(code string) {
		var data, err = Compile(code, "S")
		if err != nil {
			// Some values are refused on purpose. A crash never is.
			failed++
			if strings.Contains(err.Error(), "internal compiler error") {
				t.Errorf("crash: %s\n   %.200s", code, err)
			}
			return
		}
		compiled++
		var imported, importErr = Decompile(data, "S")
		if importErr != nil {
			t.Errorf("import: %s\n   %.200s", code, importErr)
			return
		}
		if _, err = Compile(imported, "S"); err != nil {
			t.Errorf("the import doesn't compile: %s\n   %s\n   %.200s", code, imported, err)
		}
	}

	for _, action := range parsed.Actions {
		// embedFile needs a real file.
		if action.Name == "embedFile" {
			continue
		}
		var lastRequired = -1
		for i, param := range action.Params {
			if !param.Optional {
				lastRequired = i
			}
		}
		var call = func(setup string, upTo int, pick func(i int, param catalogParam) string) {
			var written []string
			for i, param := range action.Params[:upTo+1] {
				written = append(written, pick(i, param))
			}
			check("@v = \"hey\"\n" + setup + action.Name + "(" + strings.Join(written, ", ") + ")\n")
		}
		var only = func(chosen int, value string) func(int, catalogParam) string {
			return func(i int, param catalogParam) string {
				if i == chosen {
					return value
				}
				if param.Optional {
					return "nil"
				}
				return sweepValue(param, i)
			}
		}

		call("", lastRequired, only(-1, ""))
		call("", len(action.Params)-1, only(-1, ""))
		call("", len(action.Params)-1, func(i int, param catalogParam) string { return sweepValue(param, i) })
		for i, param := range action.Params {
			call("", max(i, lastRequired), only(i, sweepValue(param, i)))
			if param.Literal || param.App || param.Qty {
				continue
			}
			call("", max(i, lastRequired), only(i, "Ask"))
			if value, simple := map[string]string{"text": `"zed"`, "number": "5", "float": "0.5", "bool": "true", "dictionary": `{"a": 1}`, "variable": "getClipboard()"}[param.Type]; simple {
				call("const c = "+value+"\n", max(i, lastRequired), only(i, "c"))
			}
		}
	}
	if compiled < 2000 {
		t.Errorf("only %d calls compiled, %d didn't", compiled, failed)
	}
	t.Logf("%d calls compiled, imported and compiled again, %d refused", compiled, failed)
}

// ===================================
// IMPORTS THAT CHANGED THE ACTION
// ===================================

// Each of these once came back from an import as something else, or with something missing.
func TestImportGivesBackTheSameAction(t *testing.T) {
	for _, source := range []string{
		`killApp("com.example.one")`, `quitApp("com.example.one")`, `hideApp("com.example.one")`, `killAllApps()`, `quitAllApps()`,
		`quitAllApps("com.example.one", "com.example.two")`, `splitApps("com.example.one", "com.example.two", "thirdByTwo")`,
		`turnOnAlarm(@v)`, `turnOffAlarm(@v)`, `toggleAlarm(@v)`, `shutdown()`, `reboot()`,
		`toggleBackgroundSounds()`, `toggleMediaBackgroundSounds()`, `setMediaBackgroundSounds(true)`, `toggleAirplaneMode()`, `setAirplaneMode(false)`,
		`newContact("A", "B", "555", "a@example.com", "Co", "Hi", true)`, `labelFile(@v, "blue")`,
		`startTimer(qty(5, "min"))`, `adjustDate("today", "Add", qty(2, "days"))`, `seek(qty(9, "sec"), "Forward By")`,
		`makeQRCode("x", "High", color(1.0, 0.0, 0.0, 1.0))`, `getPDFText(@v, true)`, `craftGetBlocks(4)`,
		`addToReadingList("https://example.com")`, `searchGiphy("cats")`, `getGifs("cats", 2)`,
		`formatTimestamp("today")`, `formatDate("today")`, `formatTime("today")`, `currentLocation()`, `openShortcut("Name")`,
		`calculate("abs(x)", 4)`, `runAppleScript('say "{hi}"')`, `text("nothing reads this")`,
		`setStageManagerMultitasking()`, `sendTapback("Laugh At", @v)`, `markConversationAsRead(@v, true)`, `openMessagesInbox("Unread")`,
		`runPythonistaScript("iCloud/a.py", ["one", "two {@v}"])`, `runPythonistaInlineScript('print({1})')`,
		`splitText("a b", "")`, `joinText(@v, @v)`, `getFileDetail(@v, "Name")`,
		`show('{braces} that are only text')`, `show("a \\ b \"c\" \n d")`, `alert("smile :}", "{")`,
		`rawAction("com.example.App", {"one": "${@v}", "two": "text {@v}", "three": "${ShortcutInput}"})`,
	} {
		var code = "@v = \"hey\"\n" + source + "\n"
		var data = mustCompile(t, code)
		var imported, err = Decompile(data, "S")
		if err != nil {
			t.Errorf("%s: %v", source, err)
			continue
		}
		var before, after = sweepActions(t, data), sweepActions(t, mustCompile(t, imported))
		if strings.Join(before, "\n") != strings.Join(after, "\n") {
			t.Errorf("%s came back as\n%s\nbefore %s\nafter  %s", source, imported, before, after)
		}
	}
}

func TestImportKeepsWhatWasPickedOnAVariable(t *testing.T) {
	for _, source := range []string{
		"@c = getClipboard()\nsetClipboard(@c['Name'])\n",
		"const c = getClipboard()\n@y = c['Name']\nshow(\"{@y}\")\n",
		"const d = getClipboard()\nshow(\"{d.dictionary}\")\n",
		"const d = getClipboard()\nshow(\"{d['File Size'].text}\")\n",
	} {
		var data = mustCompile(t, source)
		var imported, err = Decompile(data, "S")
		if err != nil {
			t.Fatal(err)
		}
		if strings.Count(string(data), "Aggrandizement") != strings.Count(string(mustCompile(t, imported)), "Aggrandizement") {
			t.Errorf("lost on import:\n%s\n%s", source, imported)
		}
	}
}

// Text nothing reads used to be dropped and end up in the next variable instead.
func TestUnreadTextStaysOutOfTheNextVariable(t *testing.T) {
	var imported, err = Decompile(mustCompile(t, "text(\"junk\")\n@a = \"real\"\n@b = @a\n"), "S")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, "text(\"junk\")") || !strings.Contains(imported, "@b = @a") {
		t.Errorf("got:\n%s", imported)
	}
}

// ===================================
// WHAT THE COMPILER WRITES
// ===================================

func TestActionsWriteEveryArgument(t *testing.T) {
	for source, expected := range map[string]string{
		`splitApps("com.example.one", "com.example.two")`:         "com.example.two",
		`getFileDetail(@v, "Name")`:                               "<key>WFInput</key>",
		`alert("smile :}")`:                                       "smile :}",
		`openCustomXCallbackURL("a://b", nil, nil, "err")`:        "WFXCallbackCustomCallbackEnabled",
		`splitText("a b", "")`:                                    "Every Character",
		`containsText("abc", @v)`:                                 "VariableName",
		`containsText("abc", "b")`:                                "<string>b</string>",
		`emailAddress("{@v}")`:                                    "VariableName",
		`newContact("A", "B", "{@v}", "a@example.com", "C", "D")`: "VariableName",
	} {
		if data := string(mustCompile(t, "@v = \"hey\"\n"+source+"\n")); !strings.Contains(data, expected) {
			t.Errorf("%s: expected %q in\n%s", source, expected, data)
		}
	}
}

func TestMistakesSayWhatIsWrong(t *testing.T) {
	for source, expected := range map[string]string{
		`emailAddress("me{@v}@example.com")`:           "can't sit inside other text",
		`phoneNumber("555", @v)`:                       "only allows one variable",
		`rawAction("com.example.App", getClipboard())`: "written out as a dictionary",
		`updateContact(@v, @v, "x")`:                   "can't be a variable",
		`getFileFromFolder(Ask, "x")`:                  "can't take a variable here",
		`startTimer(qty(5))`:                           "amount and a unit",
		`makeQRCode("x", nil, color(1.0))`:             "four decimal numbers",
		"@":                                            "needs a name",
		"@n = 5 + \"x\"":                               "in a calculation",
		"if 3 && @v == \"a\" {\n\tnothing()\n}":        "first part of a condition",
	} {
		var _, err = Compile("@v = \"hey\"\n"+source+"\n", "S")
		if err == nil || !strings.Contains(err.Error(), expected) {
			t.Errorf("%s: expected %q, got %v", source, expected, err)
		}
	}
}

// ===================================
// BROKEN CODE
// ===================================

// Half-typed code reaches the compiler all day long. It has to answer with an error, never crash, and never keep going forever,
// because a compile that doesn't come back leaves the Compile button dead until the app is restarted.
func TestBrokenCodeNeverCrashesOrFreezes(t *testing.T) {
	var programs = []string{
		"#define color red\n@a = 5\n@b = \"x {@a} y\"\nconst c = text(\"hi\")\nif @a > 3 && @b contains \"x\" {\n\talert(\"{@b}\", \"T\")\n} else if @a == 1 {\n\tshow(\"{c}\")\n} else {\n\tnothing()\n}\n",
		"@list = [\"a\", \"b\"]\nfor item in @list {\n\t@x += \"{item}\"\n}\nrepeat i for 3 {\n\tshow(\"{i}\")\n}\nmenu \"Pick\" {\n\titem \"One\":\n\t\talert(\"1\")\n\titem \"Two\":\n\t\talert(\"2\")\n}\n",
		"@d = {\"k\": {\"n\": [1, 2, true]}, \"s\": \"v\"}\nconst v = @d['k']\nshow(\"{@d['s']}\")\nconst n = 5 + 3\nconst m = @a * 2\n",
		"function greet(text name, number ?times = 1): text {\n\toutput(\"Hi {name}\")\n}\nconst r = greet(\"Bob\")\nshow(\"{r}\")\n",
		"const e = findReminders(\"Title\", \"A to Z\", 5) where \"Title\" contains \"cherri\" && \"Is Completed\" == false\nshow(\"{e}\")\n",
		"startTimer(qty(5, \"min\"))\n@t = 'raw {text}'\nrawAction(\"is.workflow.actions.alert\", {\"WFAlertActionMessage\": \"${@t}\"})\n",
		"enum e {\n\t'a',\n\t'b',\n}\naction 'x.y' myAct(text t: 'T', e ?k: 'K' = \"a\") {\n\t\"z\": 1\n}\nmyAct(\"q\", \"b\")\n",
	}
	for _, trigger := range triggerCatalog() {
		programs = append(programs, trigger.Example+"\ncomment('x')\n")
	}
	var pieces = []string{"\"", "'", "{", "}", "(", ")", "[", "]", "@", "#", ",", ":", " ", "\n", "=", "&&", "nil", "Ask", "5", ".", "é", "😀", "\\", "/*", "//", "const ", "if ", "where ", "-"}
	var random = rand.New(rand.NewSource(time.Now().UnixNano()))

	var broken = []string{"const r = greet(\"Bob\"(\"{r}\")\n", programs[3] + "greet(\"Bob\"(\"{r}\")\n", "startTimer(qty(", "comment(-x')", "comment(.x')"}
	for range 4000 {
		var code = []rune(programs[random.Intn(len(programs))])
		var from = random.Intn(len(code))
		var to = min(len(code), from+random.Intn(12))
		var piece = ""
		if random.Intn(2) == 0 {
			piece = pieces[random.Intn(len(pieces))]
		}
		if random.Intn(5) == 0 {
			to = len(code)
		}
		broken = append(broken, string(code[:from])+piece+string(code[to:]))
	}

	for _, code := range broken {
		var answer = make(chan error, 1)
		go func() {
			var _, err = Compile(code, "S")
			answer <- err
		}()
		select {
		case err := <-answer:
			if err != nil && strings.Contains(err.Error(), "internal compiler error") {
				t.Errorf("crash on %q: %.160s", code, err)
			}
		case <-time.After(5 * time.Second):
			t.Fatalf("froze on %q", code)
		}
	}
}

// ===================================
// PLAIN DICTIONARIES
// ===================================

// A place and a Focus come out blank on the phone when written as a dictionary field. Found by running currentLocation().
func TestPlacesAndFocusesAreStoredPlainly(t *testing.T) {
	for _, code := range []string{"currentLocation()", "DNDOn()", "DNDOff()", "toggleDND()"} {
		var include = "#include 'actions/location'\n#include 'actions/settings'\n"
		var parsed map[string]any
		if _, err := plist.Unmarshal(mustCompile(t, include+code+"\n"), &parsed); err != nil {
			t.Fatal(err)
		}
		var entry = parsed["WFWorkflowActions"].([]any)[0].(map[string]any)
		var params = entry["WFWorkflowActionParameters"].(map[string]any)
		for _, key := range []string{"WFLocation", "FocusModes"} {
			if stored, found := params[key].(map[string]any); found && stored["WFSerializationType"] != nil {
				t.Errorf("%s wrapped %s as %v", code, key, stored["WFSerializationType"])
			}
		}
	}
}
