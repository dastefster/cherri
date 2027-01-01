// ===================================
// Cherri Sweep Tests
// v0.0.5 BUILD 2027-01-01 01:47
// Compiles every action many ways, imports each result back and compiles it again, and feeds the compiler broken code. Written for the 1.2.0 bug hunt, to catch crashes, freezes and imports that quietly change what an action does.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"encoding/json"
	"fmt"
	"html"
	"math/rand"
	"regexp"
	"slices"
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

// A name that only starts like color(...), qty(...), true, false or nil used to be read as one of them.
func TestNamesThatStartLikeAValue(t *testing.T) {
	for _, name := range []string{"colors", "color", "colorful", "qtyList", "qty", "trueList", "falsePositives", "nilly", "true_one", "false2"} {
		for _, use := range []string{"chooseFromList(%s)", "show(\"{%s}\")", "@copy = %s", "for item in %s {\n\tnothing()\n}"} {
			var code = "const " + name + " = list(\"Red\", \"Green\")\n" + fmt.Sprintf(use, name) + "\n"
			var plain = strings.ReplaceAll(code, name, "shades")
			var got, want = sweepActions(t, mustCompile(t, code)), sweepActions(t, mustCompile(t, plain))
			if strings.Join(got, "\n") != strings.ReplaceAll(strings.Join(want, "\n"), "shades", name) {
				t.Errorf("%s compiled differently from the same code with another name:\n%s\n%s", code, got, want)
			}
		}
	}

	for source, expected := range map[string]string{
		`makeQRCode("x", "High", color(1.0, 0.0, 0.0, 1.0))`: "WFQRForegroundColor",
		`startTimer(qty(5, "min"))`:                          "<string>min</string>",
		`setWifi(true)`:                                      "<true/>",
		`setWifi(false)`:                                     "<false/>",
		`alert("a", nil)`:                                    "WFAlertActionMessage",
	} {
		if data := string(mustCompile(t, source+"\n")); !strings.Contains(data, expected) {
			t.Errorf("%s: expected %q in\n%s", source, expected, data)
		}
	}
}

// The same mistake with the words that start a statement.
func TestFunctionsThatStartLikeAKeyword(t *testing.T) {
	for _, name := range []string{"iffy", "ifAny", "menuPick", "itemize", "constant", "repeatIt", "forward"} {
		var source = "function " + name + "(text a): text {\n\toutput(\"{@a}\")\n}\n" + name + "(\"x\")\nconst r = " + name + "(\"y\")\nshow(\"{r}\")\n"
		if _, err := Compile(source, "S"); err != nil {
			t.Errorf("%s: %.200s", name, err)
		}
	}
	for _, source := range []string{
		"const menuItems = list(\"a\")\n@copy = menuItems\nshow(\"{@copy}\")\n",
		"@n = 3\nconst picked = if @n > 2 {\n\ttext(\"big\")\n} else {\n\ttext(\"small\")\n}\nshow(\"{picked}\")\n",
		"menu \"Pick\" {\n\titem \"One\":\n\t\talert(\"1\")\n}\n",
	} {
		if _, err := Compile(source, "S"); err != nil {
			t.Errorf("%s: %.200s", source, err)
		}
	}
}

// Loop Forever and Auto Size stayed on whatever the call said, so the numbers did nothing. Seen on a phone.
func TestMakeGIFTurnsOffLoopForeverAndAutoSize(t *testing.T) {
	for call, expected := range map[string][2]bool{
		`makeGIF(@v)`:                         {true, true},
		`makeGIF(@v, "0.3", 1)`:               {false, true},
		`makeGIF(@v, "0.3", nil, "100")`:      {true, false},
		`makeGIF(@v, nil, nil, nil, "100")`:   {true, false},
		`makeGIF(@v, "0.3", 1, "100", "100")`: {false, false},
		`makeGIF(@v, "0.3", nil, nil, nil)`:   {true, true},
	} {
		var source = "@v = \"hey\"\n" + call + "\n"
		var data = mustCompile(t, source)
		var imported, err = Decompile(data, "S")
		if err != nil {
			t.Fatal(err)
		}
		for _, code := range []string{source, imported} {
			var found = strings.Join(sweepActions(t, mustCompile(t, code)), "\n")
			for i, key := range []string{"LoopEnabled", "AutoSize"} {
				if want := fmt.Sprintf(`"WFMakeGIFAction%s":%v`, key, expected[i]); !strings.Contains(found, want) {
					t.Errorf("%s: expected %s in\n%s", code, want, found)
				}
			}
		}
	}
}

// Shortcuts' own default is 0.2 seconds, as seen on a phone. Listed as 0.3, an import dropped a 0.3 that was really there and the GIF sped up.
func TestMakeGIFKeepsItsDelay(t *testing.T) {
	for _, delay := range []string{"0.2", "0.3", "1"} {
		var imported, err = Decompile(mustCompile(t, "@v = \"hey\"\nmakeGIF(@v, \""+delay+"\")\n"), "S")
		if err != nil {
			t.Fatal(err)
		}
		var found = strings.Join(sweepActions(t, mustCompile(t, imported)), "\n")
		if delay != "0.2" && !strings.Contains(found, `"WFMakeGIFActionDelayTime":"`+delay+`"`) {
			t.Errorf("%s was lost:\n%s\n%s", delay, imported, found)
		}
	}
}

// Shortcuts doesn't save a count or size that's still at its default. The first case is from a real export, the second from its screenshot.
func TestImportedGIFKeepsItsSwitches(t *testing.T) {
	for _, item := range []struct{ source, missing, expected string }{
		{`makeGIF(@v, "0.2", 7)`, `<key>WFMakeGIFActionLoopCount</key>\s*<integer>7</integer>`, `makeGIF(@v, "0.2", 1)`},
		{`makeGIF(@v, "0.2", nil, "9", "9")`, `<key>WFMakeGIFActionManualSize(Width|Height)</key>\s*<string>9</string>`, `makeGIF(@v, "0.2", nil, "500", "500")`},
		{`makeGIF(@v, "0.2", nil, "9", "1000")`, `<key>WFMakeGIFActionManualSizeWidth</key>\s*<string>9</string>`, `makeGIF(@v, "0.2", nil, "500", "1000")`},
	} {
		var data = mustCompile(t, "@v = \"hey\"\n"+item.source+"\n")
		var saved = regexp.MustCompile(item.missing).ReplaceAll(data, nil)
		if len(saved) == len(data) {
			t.Fatalf("nothing was taken out of\n%s", data)
		}
		var imported, err = Decompile(saved, "S")
		if err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(imported, item.expected) {
			t.Errorf("expected %s in\n%s", item.expected, imported)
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
// COMMENTS AND TEXT
// ===================================

// The messages of the alerts a program ends up with, in order, so a test can see that nothing was swallowed or changed.
func alertMessages(t *testing.T, source string) []string {
	t.Helper()
	var messages = []string{}
	for _, match := range regexp.MustCompile(`(?s)<key>WFAlertActionMessage</key>\s*<string>(.*?)</string>`).FindAllSubmatch(mustCompile(t, source), -1) {
		messages = append(messages, html.UnescapeString(string(match[1])))
	}
	return messages
}

func TestCommentsOnlyHideThemselves(t *testing.T) {
	var a, ab = []string{"A"}, []string{"A", "B"}
	for _, item := range []struct {
		source   string
		messages []string
	}{
		{`/* c */ alert("A")`, a},
		{`/* c */alert("A")`, a},
		{`alert("A")/* c */`, a},
		{`alert("A") /* c */`, a},
		{`/* a *//* b */alert("A")`, a},
		{`alert("A")/* c */alert("B")`, ab},
		{"alert(\"A\") // c\nalert(\"B\")", ab},
		{"/*c*/\nalert(\"A\")", a},
		{"/**/alert(\"A\")", a},
		{"alert(\"A\") /**/\nalert(\"B\")", ab},
		{"/***/\nalert(\"A\")", a},
		{"/* c\n   goes on */\nalert(\"A\")", a},
		{"/*/\nalert(\"no\")\n*/\nalert(\"A\")", a},
		{"/* c */\n@x = 1\nalert(\"A\")", a},
		// Right above something that is read before the rest of the code.
		{"/* c */\nfunction foo() {\n\talert(\"A\")\n}\nfoo()", a},
		{"/*\nc\n*/\nfunction foo() {\n\talert(\"A\")\n}\nfoo()", a},
		{"/* c */\ncopy x {\n\talert(\"A\")\n}\npaste x", a},
		{"/* c */\naction 'a.b' bar(text a: 'K')\nbar(\"z\")\nalert(\"A\")", a},
		{"/* c */\nenum e {\n\t'a',\n}\naction 'x.y' act(e k: 'K')\nact(\"a\")\nalert(\"A\")", a},
		// Braces in comments and in text don't close a block.
		{"function foo() {\n\t// it's }\n\talert(\"A\")\n}\nfoo()", a},
		{"function foo() {\n\talert(\"A\") /* } */\n\talert(\"B\") // {\n}\nfoo()", ab},
		{"function foo() {\n\talert(\"}\")\n}\nfoo()", []string{"}"}},
		{"function foo() {\n\t@u = 'https://x.y/}' \n\talert(\"A\") }\nfoo()", a},
		{"copy x {\n\talert(\"A\") // it's }\n}\npaste x", a},
	} {
		if got := alertMessages(t, item.source+"\n"); !slices.Equal(got, item.messages) {
			t.Errorf("%q: expected %q, got %q", item.source, item.messages, got)
		}
	}
}

func TestTextIsNeverReadAsCode(t *testing.T) {
	for source, expected := range map[string]string{
		`alert("https://example.com")`:            "https://example.com",
		`alert("this is not a // comment")`:       "this is not a // comment",
		`alert("/* definitely not a comment */")`: "/* definitely not a comment */",
		`alert('/* raw // text */')`:              "/* raw // text */",
		`alert("hello \"world\"")`:                `hello "world"`,
		`alert("hello \\\"world\\\"")`:            `hello \"world\"`,
		`alert("ends in a slash \\")`:             `ends in a slash \`,
		`alert("quote \" // still text")`:         `quote " // still text`,
		`alert("function foo() {")`:               "function foo() {",
		`alert("#include 'nope'")`:                "#include 'nope'",
	} {
		if got := alertMessages(t, source+"\nalert(\"after\")\n"); !slices.Equal(got, []string{expected, "after"}) {
			t.Errorf("%s: got %q", source, got)
		}
	}
}

func TestDirectivesCanHaveComments(t *testing.T) {
	var plain = string(mustCompile(t, "#define color red\n#define glyph apple\n#trigger wifi joined \"a // b\"\nalert(\"A\")\n"))
	var icon = regexp.MustCompile(`(?s)<key>WFWorkflowIcon</key>\s*<dict>.*?</dict>`)
	for _, source := range []string{
		"#define color red // or blue\n#define glyph apple // c\n#trigger wifi joined \"a // b\" // c\nalert(\"A\")\n",
		"#define color red /* or blue */\n#define glyph apple/* c */\n#trigger wifi joined \"a // b\" /* c */\nalert(\"A\")\n",
		"#define color red /*\nor blue\n*/\n#define glyph apple /* c\n*/\n#trigger wifi joined \"a // b\" /*\nc */\nalert(\"A\")\n",
		"#define color red /* c\n*/ #trigger nope\n#define glyph apple\n#trigger wifi joined \"a // b\"\nalert(\"A\")\n",
	} {
		var compiled, err = Compile(source, "S")
		if strings.Contains(source, "nope") {
			// Something after a closed comment is a statement of its own, and a directive has to start its line.
			if err == nil {
				t.Errorf("%q should be refused", source)
			}
			continue
		}
		if err != nil {
			t.Errorf("%q: %v", source, err)
			continue
		}
		if icon.FindString(string(compiled)) != icon.FindString(plain) || !strings.Contains(string(compiled), "a // b") || !slices.Equal(alertMessages(t, source), []string{"A"}) {
			t.Errorf("%q compiles to something else than the same code without comments", source)
		}
	}
	mustCompile(t, "#trigger nfc // c\nalert(\"A\")\n")
	mustCompile(t, "#define inputs text, url // a, b\nalert(\"A\")\n")
}

// A name is free text, and none of it may be read as code, by the parser or by the passes that look for functions and copies first.
func TestNamesAreFreeText(t *testing.T) {
	for _, name := range []string{"Date/Time", "AC/DC // live", "../x", "/", "a /* b", "Stefan's Thing", "It's Stefan's", "Say \"hi", "copy x {", "function foo() {"} {
		for _, code := range []string{
			"alert(\"A\")",
			"function foo() {\n\talert(\"A\")\n}\nfoo()",
			"copy x {\n\talert(\"A\")\n}\npaste x",
			"action 'a.b' bar(text a: 'K')\nbar(\"z\")\nalert(\"A\")",
		} {
			var compiled, err = Compile("#define name "+name+"\n"+code+"\n", "S")
			if err != nil || !strings.Contains(string(compiled), "WFAlertActionMessage") {
				t.Errorf("%q with %q: %v", name, code, err)
			}
		}
	}
}

// The app compiles the same code again and again without restarting, so nothing it defines may still be there the next time.
func TestCompilingTwiceWorks(t *testing.T) {
	for _, source := range []string{
		"action 'a.b' twice(text a: 'K')\ntwice(\"z\")\n",
		"enum twiceEnum {\n\t'a',\n}\naction 'x.y' twiceAct(twiceEnum k: 'K')\ntwiceAct(\"a\")\n",
		"function twiceFn() {\n\talert(\"A\")\n}\ntwiceFn()\n",
		"copy x {\n\talert(\"A\")\n}\npaste x\n",
	} {
		for round := 1; round <= 3; round++ {
			if _, err := Compile(source, "S"); err != nil {
				t.Errorf("round %d of %q: %v", round, source, err)
			}
		}
	}
	if _, err := Compile("twice(\"z\")\n", "S"); err == nil {
		t.Error("an action from an earlier program still works")
	}
}

func TestUnclosedCommentsAreMistakes(t *testing.T) {
	for source, position := range map[string]string{
		"alert(\"A\")\n/* never closed\nalert(\"B\")\n":     "(2:",
		"/* never closed\nalert(\"B\")\n":                   "(1:",
		"#define color red /* never closed\nalert(\"B\")\n": "(1:",
	} {
		var _, err = Compile(source, "S")
		if err == nil || !strings.Contains(err.Error(), "never closed") || !strings.Contains(err.Error(), position) {
			t.Errorf("%q: got %v", source, err)
		}
	}
}

func TestNothingToRunStillCompiles(t *testing.T) {
	for _, source := range []string{"", "   ", "\n\n", "/* c */", "// c", "#define color red", "#trigger nfc", "/* c */\n#trigger nfc"} {
		if got := alertMessages(t, source); len(got) != 0 {
			t.Errorf("%q: got %q", source, got)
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
