// ===================================
// Cherri Library Wrapper Tests
// v0.0.50 BUILD 2026-12-25 17:49
// Runs upstream's Cherri test files through Compile() and checks errors come back instead of killing the process. Also round-trips Decompile().
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"

	"howett.net/plist"
)

// ===================================
// HELPERS
// ===================================

func looksLikeShortcut(b []byte) bool {
	return strings.HasPrefix(string(b), "<?xml") && strings.Contains(string(b), "WFWorkflowActions")
}

// Files that only make sense next to other files on disk. An app compiles a single text buffer, so these can't apply.
var needsDiskFiles = map[string]string{
	"include.cherri":  "includes a sibling file",
	"includes.cherri": "includes a sibling file",
	"menus.cherri":    "reads an icon from assets/",
}

// ===================================
// TESTS
// ===================================

func TestUpstreamSuite(t *testing.T) {
	var upstream = os.Getenv("CHERRI_UPSTREAM")
	if upstream == "" {
		t.Skip("set CHERRI_UPSTREAM to a Cherri checkout")
	}

	var files, globErr = filepath.Glob(filepath.Join(upstream, "tests", "*.cherri"))
	if globErr != nil || len(files) == 0 {
		t.Fatalf("no test files found under %s", upstream)
	}

	var failed int
	for _, file := range files {
		var base = filepath.Base(file)
		if base == "decomp-expected.cherri" || base == "decomp-me.cherri" {
			continue
		}
		if reason, skip := needsDiskFiles[base]; skip {
			t.Logf("skipping %s: %s", base, reason)
			continue
		}

		var source, readErr = os.ReadFile(file)
		if readErr != nil {
			t.Fatal(readErr)
		}

		var result, compileErr = Compile(string(source), strings.TrimSuffix(base, ".cherri"))
		if compileErr != nil {
			failed++
			t.Errorf("%s failed:\n%s", base, compileErr)
			continue
		}
		if !looksLikeShortcut(result) {
			failed++
			t.Errorf("%s: output does not look like a Shortcut (%d bytes)", base, len(result))
		}
	}

	t.Logf("%d test files, %d failed", len(files), failed)
}

func TestErrorReturnsInsteadOfExiting(t *testing.T) {
	var _, err = Compile("thisActionDoesNotExist(\"x\")\n", "Broken")
	if err == nil {
		t.Fatal("expected an error for an undefined action")
	}
	t.Logf("error text: %s", err)

	// If the process was still alive and clean, compiling again must work.
	var result, goodErr = Compile("alert(\"hi\")\n", "Fine")
	if goodErr != nil || !looksLikeShortcut(result) {
		t.Fatalf("compile after an error failed: %v", goodErr)
	}
}

func TestNoStateLeakBetweenCompiles(t *testing.T) {
	var first = "@name = \"a\"\nalert(\"{@name}\")\n"
	var second = "const n = 5\nshow(\"{n}\")\n"

	for i := 0; i < 3; i++ {
		for _, source := range []string{first, second} {
			var result, err = Compile(source, "Loop")
			if err != nil || !looksLikeShortcut(result) {
				t.Fatalf("round %d failed: %v", i, err)
			}
		}
	}
}

func TestMinimumVersionDoesNotLeakBetweenCompiles(t *testing.T) {
	var line = "alert(\"hi\")\n"
	var clientVersionOf = func(source string) string {
		var result, err = Compile(source, "Version")
		if err != nil {
			t.Fatal(err)
		}
		var text = string(result)
		var at = strings.Index(text, "<key>WFWorkflowClientVersion</key><string>")
		if at < 0 {
			t.Fatal("no client version in the compiled shortcut")
		}
		return strings.SplitN(text[at+len("<key>WFWorkflowClientVersion</key><string>"):], "<", 2)[0]
	}

	var fresh = clientVersionOf(line)
	if old := clientVersionOf("#define version 16\n" + line); old != "900" {
		t.Fatalf("expected '#define version 16' to write 900, got %s", old)
	}
	if after := clientVersionOf(line); after != fresh {
		t.Fatalf("the old minimum version leaked into the next compile: %s instead of %s", after, fresh)
	}
}

func TestNestedLoopsAreNumberedByDepth(t *testing.T) {
	var source = "@list = [\"a\", \"b\"]\n" +
		"repeat i for 2 {\n" +
		"    for item in @list {\n" +
		"        repeat j for 2 {\n" +
		"            show(\"{@i} {@item} {@j}\")\n" +
		"        }\n" +
		"    }\n" +
		"}\n" +
		"for again in @list {\n" +
		"    show(\"{@again}\")\n" +
		"}\n"
	var result, err = Compile(source, "Nested")
	if err != nil {
		t.Fatal(err)
	}
	var text = string(result)
	for _, want := range []string{"Repeat Index", "Repeat Item 2", "Repeat Index 3"} {
		if !strings.Contains(text, "<string>"+want+"</string>") {
			t.Errorf("expected a reference named %q", want)
		}
	}
	// The loop after the nest is back at the top level, so its item is the plain name again.
	if strings.Count(text, "<string>Repeat Item</string>") != 1 {
		t.Errorf("expected the second top-level loop to use the plain 'Repeat Item'")
	}
}

func TestDecompileNumberConditionWithADecimal(t *testing.T) {
	var compiled, err = Compile("@x = 5\nif @x < 5 {\n    alert(\"a\")\n}\n", "Decimal")
	if err != nil {
		t.Fatal(err)
	}
	// Shortcuts stores a typed number in a condition as text, and it can have a decimal part.
	var text = strings.Replace(string(compiled), "<key>WFNumberValue</key><integer>5</integer>", "<key>WFNumberValue</key><string>0.1</string>", 1)
	if text == string(compiled) {
		t.Fatal("the compiled shortcut did not have the number condition this test rewrites")
	}

	var code, decompileErr = Decompile([]byte(text), "Decimal")
	if decompileErr != nil {
		t.Fatalf("a decimal number in a condition should decompile: %v", decompileErr)
	}
	if !strings.Contains(code, "< 0.1") {
		t.Errorf("expected the condition to read '< 0.1', got:\n%s", code)
	}
}

func TestNumberedLoopNamesSurviveAnImport(t *testing.T) {
	var source = "@names = [\"a\", \"b\"]\n@tags = [\"x\", \"y\"]\nfor name in @names {\n    for tag in @tags {\n        repeat count for 2 {\n            show(\"{@name} {@tag} {RepeatIndex3}\")\n        }\n    }\n}\n"
	var compiled, err = Compile(source, "Numbered")
	if err != nil {
		t.Fatalf("the default numbered loop names should compile: %v", err)
	}
	for _, name := range []string{"Repeat Item 2", "Repeat Index 3"} {
		if !strings.Contains(string(compiled), name) {
			t.Errorf("expected the compiled shortcut to refer to %q", name)
		}
	}

	var code, decompileErr = Decompile(compiled, "Numbered")
	if decompileErr != nil {
		t.Fatalf("decompile failed: %v", decompileErr)
	}
	if !strings.Contains(code, "RepeatItem2") || !strings.Contains(code, "RepeatIndex3") {
		t.Errorf("expected the numbered loop names in the decompiled code, got:\n%s", code)
	}
	if strings.Contains(code, "Repeat_") {
		t.Errorf("a numbered loop name was turned into a user variable:\n%s", code)
	}

	if _, err := Compile(code, "Numbered"); err != nil {
		t.Errorf("the decompiled code should compile again: %v\n%s", err, code)
	}
}

func TestGenericItemPropertiesKeepTheirType(t *testing.T) {
	var cases = map[string]string{
		"Name":               "WFItemName",
		"File Size":          "WFFileSizeProperty",
		"File Extension":     "WFFileExtensionProperty",
		"File Path":          "WFFilePath",
		"Creation Date":      "WFFileCreationDate",
		"Last Modified Date": "WFFileModificationDate",
	}
	for property, userInfo := range cases {
		var source = fmt.Sprintf("@entry = getCurrentLocation()\nif @entry['%s'] == \"x\" {\n    show(\"y\")\n}\n", property)
		var compiled, err = Compile(source, "Property")
		if err != nil {
			t.Fatalf("%s: %v", property, err)
		}
		// Shortcuts loses the value's type (shows "Anything", with only the has-any-value
		// comparison) unless the aggrandizement carries the internal key for this property
		// alongside its display name.
		if !strings.Contains(string(compiled), userInfo) {
			t.Errorf("%s: expected the compiled shortcut to carry %q, it only had the display name", property, userInfo)
		}
	}
}

func TestCompilerVersion(t *testing.T) {
	if CompilerVersion() == "" {
		t.Fatal("empty version")
	}
	t.Logf("Cherri %s", CompilerVersion())
}

// ===================================
// DECOMPILE TESTS
// ===================================

func TestDecompileRoundTrip(t *testing.T) {
	var source = "#define name Round Trip\nconst greeting = \"hello\"\nalert(\"{greeting}\", \"Hi\")\n"

	var compiled, compileErr = Compile(source, "Round Trip")
	if compileErr != nil {
		t.Fatalf("compile failed: %v", compileErr)
	}

	var code, decompileErr = Decompile(compiled, "Round Trip")
	if decompileErr != nil {
		t.Fatalf("decompile failed: %v", decompileErr)
	}
	t.Logf("decompiled:\n%s", code)

	if !strings.Contains(code, "alert(") || !strings.Contains(code, "hello") {
		t.Fatalf("decompiled code lost the actions: %s", code)
	}

	// The decompiled code has to compile again, or import would hand the user a broken editor.
	var _, recompileErr = Compile(code, "Round Trip")
	if recompileErr != nil {
		t.Fatalf("decompiled code does not recompile: %v", recompileErr)
	}
}

// The Scriptable Run actions keep their arguments outside the parameter keys, so the importer once dropped the
// script and produced a call that could not compile. Round-trip every optional argument to keep that fixed.
func TestDecompileScriptableRoundTrip(t *testing.T) {
	var source = "#define name Scriptable\n#define mac false\n" +
		"@who = \"Stefan\"\n" +
		"const out = runScriptableInlineScript('const n = args.plainTexts[0];\\nScript.setShortcutOutput(\"it\\'s \" + n);', nil, [\"{@who}\", \"two\"], nil, nil, nil, true, false)\n" +
		"alert(\"{out}\", \"Done\")\n"

	var compiled, compileErr = Compile(source, "Scriptable")
	if compileErr != nil {
		t.Fatalf("compile failed: %v", compileErr)
	}

	var code, decompileErr = Decompile(compiled, "Scriptable")
	if decompileErr != nil {
		t.Fatalf("decompile failed: %v", decompileErr)
	}
	t.Logf("decompiled:\n%s", code)

	if !strings.Contains(code, "Script.setShortcutOutput") || !strings.Contains(code, "plainTexts[0]") {
		t.Fatalf("decompiled code lost the script: %s", code)
	}

	var again, recompileErr = Compile(code, "Scriptable")
	if recompileErr != nil {
		t.Fatalf("decompiled code does not recompile: %v", recompileErr)
	}
	var redecompiled, _ = Decompile(again, "Scriptable")
	if redecompiled != code {
		t.Fatalf("decompile is not stable across a recompile:\n--- first\n%s\n--- second\n%s", code, redecompiled)
	}
}

// Decompiling a shortcut with an action the compiler doesn't know loads an extra action file. That used to leave
// its enums behind, so the next import of the same kind failed with "Duplicate enumeration".
func TestDecompileRepeatedUnknownAction(t *testing.T) {
	var unknown = []byte(`<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>WFWorkflowActions</key><array><dict>
<key>WFWorkflowActionIdentifier</key><string>AsheKube.app.a-Shell.ExecuteCommandIntent</string>
<key>WFWorkflowActionParameters</key><dict><key>UUID</key><string>5D879823-DF04-43BC-A34A-F582298CE7EF</string></dict>
</dict></array>
<key>WFWorkflowClientVersion</key><string>5037.111</string>
<key>WFWorkflowIcon</key><dict><key>WFWorkflowIconGlyphNumber</key><integer>61440</integer><key>WFWorkflowIconStartColor</key><integer>946986751</integer></dict>
<key>WFWorkflowMinimumClientVersion</key><integer>900</integer>
<key>WFWorkflowTypes</key><array/>
</dict></plist>`)

	for i := 0; i < 4; i++ {
		var code, err = Decompile(unknown, "Execute Command")
		if err != nil {
			t.Fatalf("import %d failed: %v", i+1, err)
		}
		if !strings.Contains(code, "ExecuteCommandIntent") {
			t.Fatalf("import %d lost the action: %s", i+1, code)
		}
	}

	// Compiling afterwards must still work with the state restored.
	if _, err := Compile("#define name After\nalert(\"x\")\n", "After"); err != nil {
		t.Fatalf("compile after repeated imports failed: %v", err)
	}
}

// The Shortcuts app gives every output the name of its action, so imports are full of outputs with the same name.
// Cherri can't redefine a constant, so each one needs its own name or the import won't compile.
func TestDecompileDuplicateOutputNames(t *testing.T) {
	var action = func(text string, uuid string) string {
		return `<dict><key>WFWorkflowActionIdentifier</key><string>is.workflow.actions.gettext</string>` +
			`<key>WFWorkflowActionParameters</key><dict><key>WFTextActionText</key><string>` + text + `</string>` +
			`<key>UUID</key><string>` + uuid + `</string><key>CustomOutputName</key><string>Text</string></dict></dict>`
	}
	var plist = []byte(`<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>` +
		`<key>WFWorkflowActions</key><array>` +
		action("one", "11111111-1111-1111-1111-111111111111") +
		action("two", "22222222-2222-2222-2222-222222222222") +
		action("three", "33333333-3333-3333-3333-333333333333") +
		`</array><key>WFWorkflowClientVersion</key><string>5037.111</string>` +
		`<key>WFWorkflowIcon</key><dict><key>WFWorkflowIconGlyphNumber</key><integer>61440</integer><key>WFWorkflowIconStartColor</key><integer>946986751</integer></dict>` +
		`<key>WFWorkflowMinimumClientVersion</key><integer>900</integer><key>WFWorkflowTypes</key><array/></dict></plist>`)

	var code, err = Decompile(plist, "Dupes")
	if err != nil {
		t.Fatalf("decompile failed: %v", err)
	}
	t.Logf("decompiled:\n%s", code)

	if strings.Count(code, "const Text =") > 1 {
		t.Fatalf("the same constant name was written more than once:\n%s", code)
	}
	if _, err := Compile(code, "Dupes"); err != nil {
		t.Fatalf("decompiled code does not recompile: %v", err)
	}
}

// Text with quotes in it, with and without variables, was escaped twice so every quote became \\" and the imported
// code wouldn't parse. Round-trip the shape that broke a real shortcut: a JSON blob built around a variable.
func TestDecompileTextWithQuotes(t *testing.T) {
	var source = "#define name Quotes\n@who = \"Stef\"\n" +
		"const json = \"{\\n  \\\"mode\\\": \\\"share\\\",\\n  \\\"who\\\": \\\"{@who}\\\"\\n}\"\n" +
		"const plain = \"\\\"quoted\\\"\"\n" +
		"alert(\"{json}{plain}\", \"Quotes\")\n"

	var compiled, compileErr = Compile(source, "Quotes")
	if compileErr != nil {
		t.Fatalf("compile failed: %v", compileErr)
	}

	var code, decompileErr = Decompile(compiled, "Quotes")
	if decompileErr != nil {
		t.Fatalf("decompile failed: %v", decompileErr)
	}
	t.Logf("decompiled:\n%s", code)

	if strings.Contains(code, "\\\\\"") {
		t.Fatalf("quotes were escaped twice:\n%s", code)
	}

	var again, recompileErr = Compile(code, "Quotes")
	if recompileErr != nil {
		t.Fatalf("decompiled code does not recompile: %v", recompileErr)
	}
	var redecompiled, _ = Decompile(again, "Quotes")
	if redecompiled != code {
		t.Fatalf("decompile is not stable across a recompile:\n--- first\n%s\n--- second\n%s", code, redecompiled)
	}
}

func TestDecompileRejectsGarbageAndSigned(t *testing.T) {
	if _, err := Decompile([]byte("nope"), "x"); err == nil {
		t.Fatal("expected an error for too-short input")
	}
	if _, err := Decompile([]byte("AEA1\x00\x00\x00\x00\x00\x00\x00\x00"), "x"); err == nil {
		t.Fatal("expected an error for a signed Shortcut")
	}
}

func TestDecompileUpstreamShortcuts(t *testing.T) {
	var files, _ = filepath.Glob("../../cherri-src/tests/*_unsigned.shortcut")
	if len(files) == 0 {
		t.Skip("no sample shortcuts found")
	}

	var passed, failed int
	for _, file := range files {
		var data, readErr = os.ReadFile(file)
		if readErr != nil {
			continue
		}

		var code, err = Decompile(data, "Sample")
		if err != nil {
			failed++
			t.Logf("FAIL %s: %.160s", filepath.Base(file), strings.ReplaceAll(err.Error(), "\n", " "))
			continue
		}

		passed++
		_ = code
	}
	t.Logf("decompiled %d of %d sample shortcuts", passed, passed+failed)
}

// References embedded in text (a control flow result, the repeat index) used to decompile to names that were never
// declared: the attachment structs read their ranges with the wrong plist keys, so nothing inside text was
// registered, and an If result declared by position drifted once any other group went unnamed.
func TestDecompileTextReferences(t *testing.T) {
	var source = "#define name Refs\n@n = 3\n" +
		"repeat i for 2 {\n    @n += 1\n}\n" +
		"const picked = if @n > 2 {\n    text(\"big\")\n} else {\n    text(\"small\")\n}\n" +
		"repeat i for 2 {\n    alert(\"{picked} {RepeatIndex}\", \"Refs\")\n}\n"

	var compiled, compileErr = Compile(source, "Refs")
	if compileErr != nil {
		t.Fatalf("compile failed: %v", compileErr)
	}

	var code, decompileErr = Decompile(compiled, "Refs")
	if decompileErr != nil {
		t.Fatalf("decompile failed: %v", decompileErr)
	}
	t.Logf("decompiled:\n%s", code)

	if !strings.Contains(code, "= if ") {
		t.Fatalf("the If result referenced later was not declared as a constant:\n%s", code)
	}
	if !strings.Contains(code, "text(\"big\")") || !strings.Contains(code, "text(\"small\")") {
		t.Fatalf("a branch result was dropped:\n%s", code)
	}
	if strings.Contains(code, "@RepeatIndex") {
		t.Fatalf("Repeat Index was written as a user variable:\n%s", code)
	}

	if _, recompileErr := Compile(code, "Refs"); recompileErr != nil {
		t.Fatalf("decompiled code does not recompile: %v\n%s", recompileErr, code)
	}
}

// The descriptor that says which app an action belongs to must stay a plain dictionary through a decompile and
// recompile. It used to come back as "" (and later as a dictionary field value), which Shortcuts and Apple's own
// signing tool reject.
func TestRawActionAppIntentDescriptorRoundTrip(t *testing.T) {
	var source = "#define name Descriptor\n" +
		"const active = rawAction(\"com.sindresorhus.Actions.IsCallActive\", {\n" +
		"\t\"AppIntentDescriptor\": {\n" +
		"\t\t\"AppIntentIdentifier\": \"IsCallActive\",\n" +
		"\t\t\"BundleIdentifier\": \"com.sindresorhus.Actions\",\n" +
		"\t\t\"Name\": \"Actions\",\n" +
		"\t\t\"TeamIdentifier\": \"YG56YK5RN5\"\n" +
		"\t}\n})\n"

	var compiled, compileErr = Compile(source, "Descriptor")
	if compileErr != nil {
		t.Fatalf("compile failed: %v", compileErr)
	}
	if !strings.Contains(string(compiled), "<string>com.sindresorhus.Actions.IsCallActive</string>") {
		t.Fatalf("a raw action assigned to a constant lost its identifier:\n%s", compiled)
	}
	if strings.Contains(string(compiled), "WFDictionaryFieldValueItems") {
		t.Fatalf("descriptor was written as a dictionary field value:\n%s", compiled)
	}

	var code, decompileErr = Decompile(compiled, "Descriptor")
	if decompileErr != nil {
		t.Fatalf("decompile failed: %v", decompileErr)
	}
	if strings.Contains(code, "\"AppIntentDescriptor\": \"\"") || !strings.Contains(code, "\"AppIntentIdentifier\": \"IsCallActive\"") {
		t.Fatalf("descriptor was lost on decompile:\n%s", code)
	}

	var again, recompileErr = Compile(code, "Descriptor")
	if recompileErr != nil {
		t.Fatalf("decompiled code does not recompile: %v\n%s", recompileErr, code)
	}
	if strings.Contains(string(again), "WFDictionaryFieldValueItems") || !strings.Contains(string(again), "<key>AppIntentIdentifier</key>") {
		t.Fatalf("descriptor did not survive the round trip:\n%s", again)
	}
}

func TestWholeNumbersForFloatParameters(t *testing.T) {
	// AI-written code leans on whole numbers for slider-style parameters: mute, full brightness, and so on.
	for _, source := range []string{
		"setVolume(0)\n",
		"setVolume(1)\n",
		"setBrightness(0)\n",
		"setVolume(0.5)\n",
		"const level = 1\nsetVolume(level)\n",
		"menu \"Mode\" {\nitem \"Sleep\":\n    setVolume(0)\n    setBrightness(0)\n}\n",
	} {
		var result, err = Compile(source, "Whole")
		if err != nil || !looksLikeShortcut(result) {
			t.Fatalf("%q failed to compile: %v", source, err)
		}

		// The importer decompiles what the compiler writes, so the round trip has to survive too.
		var code, decompErr = Decompile(result, "Whole")
		if decompErr != nil {
			t.Fatalf("%q failed to decompile: %v", source, decompErr)
		}
		if _, recompileErr := Compile(code, "Whole"); recompileErr != nil {
			t.Fatalf("%q did not recompile after a round trip: %v\n%s", source, recompileErr, code)
		}
	}
}

func TestLogStepTitleAndDeviceDetails(t *testing.T) {
	// Title and Include Device Details came after Log Step shipped, so every older form has to keep compiling too.
	for _, source := range []string{
		"log(\"plain\")\n",
		"log(\"with a level\", \"warning\")\n",
		"log(\"with a title\", \"info\", \"Step 3\")\n",
		"log(\"with details\", \"error\", \"Step 3\", true)\n",
		"log(\"details off\", \"info\", \"Step 3\", false)\n",
	} {
		var result, err = Compile(source, "LogStep")
		if err != nil || !looksLikeShortcut(result) {
			t.Fatalf("%q failed to compile: %v", source, err)
		}

		var code, decompErr = Decompile(result, "LogStep")
		if decompErr != nil {
			t.Fatalf("%q failed to decompile: %v", source, decompErr)
		}
		if _, recompileErr := Compile(code, "LogStep"); recompileErr != nil {
			t.Fatalf("%q did not recompile after a round trip: %v\n%s", source, recompileErr, code)
		}
	}

	// The new keys must reach the shortcut under the names the app's intent reads.
	var result, _ = Compile("log(\"hi\", \"info\", \"Step 3\", true)\n", "LogStep")
	for _, key := range []string{"<key>title</key>", "<key>includeDeviceDetails</key>"} {
		if !strings.Contains(string(result), key) {
			t.Fatalf("compiled Log Step is missing %s:\n%s", key, result)
		}
	}
}

func TestLogIf(t *testing.T) {
	// Every form has to compile and survive the compile, decompile, recompile trip the importer relies on.
	for _, source := range []string{
		"logIf(\"abc\", \"is\", \"abc\", \"Matched\")\n",
		"logIf(\"abc\", \"contains\", \"b\", \"Yes\", \"No\")\n",
		"logIf(\"abc\", \"hasAnyValue\", \"\", \"Has a value\", \"Empty\")\n",
		"logIf(\"abc\", \"doesNotHaveAnyValue\", \"\", \"Empty\")\n",
		"logIf(\"abc\", \"beginsWith\", \"A\", \"Yes\", \"No\", \"success\", \"warning\", false, \"Hit\", \"Miss\", true)\n",
		"const text = \"abc\"\nlogIf(text, \"endsWith\", \"c\", \"Yes\")\n",
		"logIf(\"abc\", \"isNot\", \"abd\", \"Different\")\nlogIf(\"abc\", \"doesNotContain\", \"z\", \"Clean\")\n",
	} {
		var result, err = Compile(source, "LogIf")
		if err != nil || !looksLikeShortcut(result) {
			t.Fatalf("%q failed to compile: %v", source, err)
		}

		var code, decompErr = Decompile(result, "LogIf")
		if decompErr != nil {
			t.Fatalf("%q failed to decompile: %v", source, decompErr)
		}
		if !strings.Contains(code, "logIf(") {
			t.Fatalf("%q did not decompile back to logIf:\n%s", source, code)
		}
		if _, recompileErr := Compile(code, "LogIf"); recompileErr != nil {
			t.Fatalf("%q did not recompile after a round trip: %v\n%s", source, recompileErr, code)
		}
	}

	// The keys must reach the shortcut under the names the app's intent reads.
	var full, fullErr = Compile("logIf(\"abc\", \"contains\", \"b\", \"Yes\", \"No\", \"success\", \"error\", false, \"Hit\", \"Miss\", true)\n", "LogIf")
	if fullErr != nil {
		t.Fatalf("full form failed to compile: %v", fullErr)
	}
	for _, expected := range []string{
		"<string>com.dastefster.CherriApp.LogIfIntent</string>",
		"<key>input</key>", "<key>condition</key>", "<key>comparisonValue</key>", "<key>caseSensitive</key>",
		"<key>thenMessages</key>", "<key>thenLevel</key>", "<key>thenTitle</key>",
		"<key>otherwiseMessages</key>", "<key>otherwiseLevel</key>", "<key>otherwiseTitle</key>",
		"<key>includeDeviceDetails</key>",
	} {
		if !strings.Contains(string(full), expected) {
			t.Fatalf("compiled Log If is missing %s:\n%s", expected, full)
		}
	}

	// A condition the app doesn't have must be refused here, not silently saved into a shortcut that then does nothing.
	if _, err := Compile("logIf(\"abc\", \"bogus\", \"b\", \"Yes\")\n", "LogIf"); err == nil {
		t.Fatal("an unknown condition compiled")
	}

	// Attachments is the last, optional parameter, one list for both sides. A variable from an earlier action goes in as the files, and leaving it out writes no key.
	var withFiles, filesErr = Compile("@photos = getLatestPhotos(2)\nlogIf(\"abc\", \"is\", \"abc\", \"Matched\", \"Missed\", \"info\", \"info\", true, \"\", \"\", false, @photos)\n", "LogIf")
	if filesErr != nil {
		t.Fatalf("attachments form failed to compile: %v", filesErr)
	}
	if !strings.Contains(string(withFiles), "<key>attachments</key>") {
		t.Fatalf("attachments never reached the shortcut:\n%s", withFiles)
	}
	var filesCode, filesDecompErr = Decompile(withFiles, "LogIf")
	if filesDecompErr != nil {
		t.Fatalf("attachments form failed to decompile: %v", filesDecompErr)
	}
	if _, recompileErr := Compile(filesCode, "LogIf"); recompileErr != nil {
		t.Fatalf("attachments form did not recompile after a round trip: %v\n%s", recompileErr, filesCode)
	}
	if strings.Contains(string(full), "<key>attachments</key>") {
		t.Fatalf("an omitted attachments parameter was written anyway:\n%s", full)
	}

	// Without the second set of messages, no otherwise key is written: that side logs nothing.
	var short, shortErr = Compile("logIf(\"abc\", \"is\", \"abc\", \"Matched\")\n", "LogIf")
	if shortErr != nil {
		t.Fatalf("short form failed to compile: %v", shortErr)
	}
	if strings.Contains(string(short), "<key>otherwiseMessages</key>") {
		t.Fatalf("an omitted otherwise side was written anyway:\n%s", short)
	}
}

func TestLogStepAttachments(t *testing.T) {
	// Attachments is the last, optional parameter, so every older form has to keep compiling, and a variable from an earlier action goes in as the files.
	for _, source := range []string{
		"@photos = getLatestPhotos(2)\nlog(\"Latest photos\", \"info\", \"Photos\", false, @photos)\n",
		"@photos = getLatestPhotos(1)\nlog(\"Just the photo\", \"info\", \"\", false, @photos)\n",
		"log(\"No files\", \"info\", \"Plain\", true)\n",
	} {
		var result, err = Compile(source, "LogAttach")
		if err != nil || !looksLikeShortcut(result) {
			t.Fatalf("%q failed to compile: %v", source, err)
		}

		var code, decompErr = Decompile(result, "LogAttach")
		if decompErr != nil {
			t.Fatalf("%q failed to decompile: %v", source, decompErr)
		}
		if _, recompileErr := Compile(code, "LogAttach"); recompileErr != nil {
			t.Fatalf("%q did not recompile after a round trip: %v\n%s", source, recompileErr, code)
		}
	}

	var withFiles, err = Compile("@photos = getLatestPhotos(2)\nlog(\"Latest photos\", \"info\", \"Photos\", false, @photos)\n", "LogAttach")
	if err != nil {
		t.Fatalf("compile failed: %v", err)
	}
	if !strings.Contains(string(withFiles), "<key>attachments</key>") {
		t.Fatalf("attachments never reached the shortcut:\n%s", withFiles)
	}

	var without, plainErr = Compile("log(\"No files\")\n", "LogAttach")
	if plainErr != nil {
		t.Fatalf("compile failed: %v", plainErr)
	}
	if strings.Contains(string(without), "<key>attachments</key>") {
		t.Fatalf("an omitted attachments parameter was written anyway:\n%s", without)
	}
}

// A trigger from one compile must never show up in the next one. The app keeps one compiler running, so triggers that
// were not cleared piled up across compiles and came back after the editor was cleared.
func TestTriggersDoNotCarryOverBetweenCompiles(t *testing.T) {
	var count = func(out []byte) int { return strings.Count(string(out), "<key>WFTriggerIdentifier</key>") }

	var first, firstErr = Compile("#trigger screenshot photos\n\nalert(\"one\")\n", "Shortcut")
	if firstErr != nil || count(first) != 1 {
		t.Fatalf("first compile: err=%v triggers=%d, want 1", firstErr, count(first))
	}

	var second, secondErr = Compile("#trigger bluetooth connect\n\nalert(\"two\")\n", "Shortcut")
	if secondErr != nil || count(second) != 1 || strings.Contains(string(second), "WFScreenshotTrigger") {
		t.Fatalf("second compile: err=%v triggers=%d, want only the Bluetooth trigger", secondErr, count(second))
	}

	var third, thirdErr = Compile("#trigger bluetooth connect\n\nalert(\"two\")\n", "Shortcut")
	if thirdErr != nil || count(third) != 1 {
		t.Fatalf("same code twice: err=%v triggers=%d, want 1", thirdErr, count(third))
	}

	var none, noneErr = Compile("alert(\"three\")\n", "Shortcut")
	if noneErr != nil || count(none) != 0 {
		t.Fatalf("code with no trigger: err=%v triggers=%d, want 0", noneErr, count(none))
	}
}

// ===================================
// TRIGGERS SURVIVE AN IMPORT
// ===================================

// Importing used to drop every automation trigger without a word, because the decompiler never read them.
func TestTriggersSurviveAnImport(t *testing.T) {
	var lines = []string{
		"#trigger screenshot photos, clipboard",
		"#trigger battery 20",
		"#trigger stageManager both",
		"#trigger wifi disconnected",
		"#trigger bluetooth disconnect",
		"#trigger display both",
		"#trigger charging connect",
		"#trigger carplay both",
		"#trigger carplay disconnect",
		"#trigger lowPower off",
		"#trigger airplane on",
		"#trigger arrive",
		"#trigger arrive 16:00 to 21:00",
		"#trigger leave",
		"#trigger leave 06:30 to 08:30",
		"#trigger email",
		"#trigger email sender \"a@example.com\"",
		"#trigger email subject \"hello there\"",
		"#trigger email sender \"a@example.com\" subject \"hi\" account \"work\" \"11111111-2222-3333-4444-555555555555\" recipient \"b@example.com\"",
		"#trigger email sender \"a@example.com\", \"b@example.com\"",
		"#trigger email subject \"hi\" sender \"a@example.com\", \"b@example.com\" recipient \"c@example.com\"",
		"#trigger nfc",
		"#trigger wallet",
		"#trigger wallet category food, shopping, travel, services, entertainment, health, transportation",
		"#trigger wallet category health",
		"#trigger wallet card \"One\" \"abc=\", \"Two\" \"def=\" category travel",
		"#trigger wallet merchant \"Pay\"",
		"#trigger wallet merchant \"Apple\", \"Pay\"",
		"#trigger wallet merchant \"Shop\" \"mapsBrand-1\", \"Pay\"",
		"#trigger notification",
		"#trigger notification \"com.apple.shortcuts\"",
		"#trigger notification \"com.sindresorhus.Actions\", \"com.apple.weather\" title \"TitleTest\" subtitle \"SubTest\" message \"MsgTest\"",
		"#trigger notification title \"Title filter only test\"",
		"#trigger sound",
		"#trigger sound dog",
		"#trigger sound appliance, babyCrying, fireAlarm, doorbell, cough, kettle, smokeAlarm, cat, carHorn, waterRunning, dog, shouting, siren, glassBreaking, doorKnock",
		"#trigger app",
		"#trigger app closed",
		"#trigger app \"com.anthropic.claude\" opened",
		"#trigger app \"com.apple.MobileAddressBook\", \"com.sindresorhus.Actions\" closed",
		"#trigger app \"md.obsidian\" both",
		"#trigger keyboard connect",
		"#trigger keyboard disconnect",
		"#trigger keyboard both",
		"#trigger message",
		"#trigger message sender \"+1 555 555 0100\"",
		"#trigger message sender \"+1 555 555 0100\", \"a@example.com\"",
		"#trigger message contains \"hello, there\"",
		"#trigger message sender \"+1 555 555 0100\" contains \"hi\"",
		"#trigger message contains \"hi\" sender \"+1 555 555 0100\", \"+1 555 555 0101\"",
		"#trigger sleep",
		"#trigger sleep bedtime",
		"#trigger sleep wakeUp",
		"#trigger alarm",
		"#trigger alarm stopped",
		"#trigger alarm wakeUp",
		"#trigger alarm snoozed wakeUp",
		"#trigger alarm stopped \"7:00 AM\" \"11111111-2222-3333-4444-555555555555\"",
		"#trigger time",
		"#trigger time 14:07",
		"#trigger time sunset 15m before",
		"#trigger time sunrise 1h after every 2 days",
		"#trigger time 14:07 every 3 weeks on mon, wed, fri",
		"#trigger time 14:07 every month on 9, 19",
		"#trigger time 14:07 every month on third thu",
		"#trigger time 14:07 every 5 years in mar, jul on last weekday",
	}

	for _, line := range lines {
		var compiled, compileErr = Compile(line+"\n\nalert(\"hi\")\n", "Shortcut")
		if compileErr != nil {
			t.Fatalf("%s: compile: %v", line, compileErr)
		}

		var decompiled, decompileErr = Decompile(compiled, "Shortcut")
		if decompileErr != nil {
			t.Fatalf("%s: decompile: %v", line, decompileErr)
		}
		if !strings.Contains(decompiled, line+"\n") {
			t.Errorf("%s: trigger missing from the import:\n%s", line, decompiled)
		}

		var again, againErr = Compile(decompiled, "Shortcut")
		if againErr != nil || strings.Count(string(again), "<key>WFTriggerIdentifier</key>") != 1 {
			t.Errorf("%s: recompiling the import: err=%v\n%s", line, againErr, decompiled)
		}
	}

	var none, noneErr = Decompile(mustCompile(t, "alert(\"hi\")\n"), "Shortcut")
	if noneErr != nil || strings.Contains(none, "#trigger") {
		t.Errorf("no trigger in, got: err=%v\n%s", noneErr, none)
	}
}

// A Bluetooth automation as Shortcuts exports it, with a setting Cherri has never seen and a trigger type it doesn't know.
func TestImportKeepsWhatItCannotExpressAsAComment(t *testing.T) {
	var plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>WFWorkflowActions</key><array><dict><key>WFWorkflowActionIdentifier</key><string>is.workflow.actions.alert</string><key>WFWorkflowActionParameters</key><dict><key>WFAlertActionMessage</key><string>hi</string></dict></dict></array>
<key>WFWorkflowTriggers</key><array>
<dict><key>WFTriggerIdentifier</key><string>WFBluetoothTrigger</string><key>WFTriggerSerializedParameters</key><dict><key>WFSelectedDevices</key><string>JBL Vibe Beam 2</string><key>WFSomethingNew</key><string>x</string></dict><key>WFTriggerUUID</key><string>11111111-1111-1111-1111-111111111111</string></dict>
<dict><key>WFTriggerIdentifier</key><string>WFSomeFutureTrigger</string><key>WFTriggerSerializedParameters</key><dict/><key>WFTriggerUUID</key><string>22222222-2222-2222-2222-222222222222</string></dict>
</array></dict></plist>`

	var decompiled, err = Decompile([]byte(plist), "Shortcut")
	if err != nil {
		t.Fatalf("decompile: %v", err)
	}
	for _, want := range []string{"#trigger bluetooth connect \"JBL Vibe Beam 2\"\n", "WFSomethingNew = x", "WFSomeFutureTrigger"} {
		if !strings.Contains(decompiled, want) {
			t.Errorf("import is missing %q:\n%s", want, decompiled)
		}
	}
}

func mustCompile(t *testing.T, source string) []byte {
	var out, err = Compile(source, "Shortcut")
	if err != nil {
		t.Fatalf("compile: %v", err)
	}
	return out
}

// ===================================
// BLUETOOTH DEVICES
// ===================================

// The shapes below come from real exports: one device is stored as plain text, several as a list.
func TestBluetoothTriggerDevices(t *testing.T) {
	var single = mustCompile(t, "#trigger bluetooth disconnect \"JBL Vibe Beam 2\"\n\nalert(\"hi\")\n")
	var singleText = string(single)
	if !strings.Contains(singleText, "<key>WFBluetoothConnectionType</key><string>disconnect</string><key>WFSelectedDevices</key><string>JBL Vibe Beam 2</string>") {
		t.Errorf("one device should be plain text:\n%s", singleText)
	}

	var several = mustCompile(t, "#trigger bluetooth both \"JBL Vibe Beam 2\", \"KW-V850BT\"\n\nalert(\"hi\")\n")
	if !strings.Contains(string(several), "<key>WFSelectedDevices</key><array><string>JBL Vibe Beam 2</string><string>KW-V850BT</string></array>") {
		t.Errorf("several devices should be a list:\n%s", several)
	}

	// Names, quotes and a bare trigger all come back the way they were written.
	for _, line := range []string{
		"#trigger bluetooth disconnect \"JBL Vibe Beam 2\"",
		"#trigger bluetooth both \"JBL Vibe Beam 2\", \"KW-V850BT\"",
		"#trigger bluetooth connect \"Stefan's \\\"Pods\\\"\"",
		"#trigger bluetooth connect",
	} {
		var decompiled, err = Decompile(mustCompile(t, line+"\n\nalert(\"hi\")\n"), "Shortcut")
		if err != nil || !strings.Contains(decompiled, line+"\n") {
			t.Errorf("%s: came back as err=%v\n%s", line, err, decompiled)
		}
	}

	for source, want := range map[string]string{
		"#trigger bluetooth connect JBL\n\nalert(\"hi\")\n":         "Expected a quoted name",
		"#trigger bluetooth connect \"JBL\n\nalert(\"hi\")\n":       "Unterminated device name",
		"#trigger bluetooth connect \"A\" \"B\"\n\nalert(\"hi\")\n": "Expected ','",
		"#trigger bluetooth sometimes \"A\"\n\nalert(\"hi\")\n":     "Invalid bluetooth connection type",
	} {
		var _, err = Compile(source, "Shortcut")
		if err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("%q: want an error containing %q, got %v", source, want, err)
		}
	}
}

// Shortcuts lets one shortcut hold several triggers, which run as "or".
func TestSeveralTriggersInOneShortcut(t *testing.T) {
	var source = "#trigger bluetooth disconnect \"JBL Vibe Beam 2\"\n#trigger bluetooth connect \"KW-V850BT\"\n#trigger screenshot photos\n\nalert(\"hi\")\n"
	var out = mustCompile(t, source)
	if got := strings.Count(string(out), "<key>WFTriggerIdentifier</key>"); got != 3 {
		t.Fatalf("want 3 triggers, got %d", got)
	}

	var decompiled, err = Decompile(out, "Shortcut")
	if err != nil {
		t.Fatalf("decompile: %v", err)
	}
	for _, want := range []string{"#trigger bluetooth disconnect \"JBL Vibe Beam 2\"\n", "#trigger bluetooth connect \"KW-V850BT\"\n", "#trigger screenshot photos\n"} {
		if !strings.Contains(decompiled, want) {
			t.Errorf("import is missing %q:\n%s", want, decompiled)
		}
	}
}

// The real batch export had CarPlay as "both", Low Power Mode and Airplane Mode as "off".
func TestImportsTheSimpleBatchTriggers(t *testing.T) {
	var triggers = map[string]string{
		"WFCarPlayConnectionTrigger": "<key>WFCarPlayConnectionType</key><string>both</string>",
		"WFLowPowerModeTrigger":      "<key>WFLowPowerModeType</key><string>off</string>",
		"WFAirplaneModeTrigger":      "<key>WFAirplaneModeType</key><string>off</string>",
	}
	var body strings.Builder
	for identifier, param := range triggers {
		body.WriteString("<dict><key>WFTriggerIdentifier</key><string>" + identifier + "</string><key>WFTriggerSerializedParameters</key><dict>" + param + "</dict><key>WFTriggerUUID</key><string>11111111-1111-1111-1111-111111111111</string></dict>")
	}
	var plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>WFWorkflowActions</key><array><dict><key>WFWorkflowActionIdentifier</key><string>is.workflow.actions.alert</string><key>WFWorkflowActionParameters</key><dict><key>WFAlertActionMessage</key><string>hi</string></dict></dict></array><key>WFWorkflowTriggers</key><array>` + body.String() + `</array></dict></plist>`

	var decompiled, err = Decompile([]byte(plist), "Shortcut")
	if err != nil {
		t.Fatalf("decompile: %v", err)
	}
	for _, want := range []string{"#trigger carplay both\n", "#trigger lowPower off\n", "#trigger airplane off\n"} {
		if !strings.Contains(decompiled, want) {
			t.Errorf("import is missing %q:\n%s", want, decompiled)
		}
	}
}

// Real exports: a fresh Airplane Mode or Low Power Mode trigger has no value key at all, which means "on". Turning off writes "off" and ticking both writes "both".
func TestStateTriggersLeaveOutTheDefault(t *testing.T) {
	for _, trigger := range []struct{ name, key string }{{"airplane", "WFAirplaneModeType"}, {"lowPower", "WFLowPowerModeType"}} {
		for _, state := range []string{"on", "off", "both"} {
			var line = "#trigger " + trigger.name + " " + state
			var compiled = string(mustCompile(t, line+"\n\nalert(\"hi\")\n"))
			var hasKey = strings.Contains(compiled, "<key>"+trigger.key+"</key>")
			if hasKey == (state == "on") {
				t.Errorf("%s: value key present=%v", line, hasKey)
			}
			if state != "on" && !strings.Contains(compiled, "<key>"+trigger.key+"</key><string>"+state+"</string>") {
				t.Errorf("%s: wrong value in:\n%s", line, compiled)
			}

			var decompiled, err = Decompile([]byte(compiled), "Shortcut")
			if err != nil || !strings.Contains(decompiled, line+"\n") {
				t.Errorf("%s: came back as err=%v\n%s", line, err, decompiled)
			}
		}
	}
}

// ===================================
// FOCUS TRIGGER
// ===================================

// Identifiers and event values below come from real exports of Do Not Disturb, Personal, Driving, Study, Reduce Interruptions, Sleep, Work, Fitness, Gaming, Mindfulness and Reading.
func TestFocusTrigger(t *testing.T) {
	var ids = map[string]string{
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

	for mode, id := range ids {
		for _, event := range []string{"enable", "disable", "both"} {
			var line = "#trigger focus \"" + mode + "\" " + event
			var compiled = mustCompile(t, line+"\n\nalert(\"hi\")\n")
			if !strings.Contains(string(compiled), "<key>Identifier</key><string>"+id+"</string>") {
				t.Errorf("%s: wrong identifier in:\n%s", line, compiled)
			}
			// An untouched Shortcuts trigger has no event key at all, which means "turned on".
			if hasEvent := strings.Contains(string(compiled), "<key>WFFocusEvent</key>"); hasEvent == (event == "enable") {
				t.Errorf("%s: event key present=%v", line, hasEvent)
			}

			var decompiled, err = Decompile(compiled, "Shortcut")
			if err != nil || !strings.Contains(decompiled, line+"\n") {
				t.Errorf("%s: came back as err=%v\n%s", line, err, decompiled)
			}
		}
	}

	var bare, bareErr = Decompile(mustCompile(t, "#trigger focus \"Driving\"\n\nalert(\"hi\")\n"), "Shortcut")
	if bareErr != nil || !strings.Contains(bare, "#trigger focus \"Driving\" enable\n") {
		t.Errorf("no event written: err=%v\n%s", bareErr, bare)
	}

	for source, want := range map[string]string{
		"#trigger focus \"Gym Time\"\n\nalert(\"hi\")\n":      "Invalid focus mode",
		"#trigger focus Driving\n\nalert(\"hi\")\n":           "Expected a quoted Focus mode",
		"#trigger focus \"Driving\" often\n\nalert(\"hi\")\n": "Invalid focus event",
		"#trigger focus \"Driving\n\nalert(\"hi\")\n":         "Unterminated Focus mode",
	} {
		var _, err = Compile(source, "Shortcut")
		if err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("%q: want an error containing %q, got %v", source, want, err)
		}
	}

	// A mode Cherri hasn't been taught (a custom one, say) must stay visible instead of vanishing.
	var plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>WFWorkflowActions</key><array><dict><key>WFWorkflowActionIdentifier</key><string>is.workflow.actions.alert</string><key>WFWorkflowActionParameters</key><dict><key>WFAlertActionMessage</key><string>hi</string></dict></dict></array><key>WFWorkflowTriggers</key><array><dict><key>WFTriggerIdentifier</key><string>WFUserFocusActivityTrigger</string><key>WFTriggerSerializedParameters</key><dict><key>WFFocusMode</key><dict><key>DisplayString</key><string>Gym Time</string><key>Identifier</key><string>com.apple.focus.custom.1234</string></dict></dict><key>WFTriggerUUID</key><string>11111111-1111-1111-1111-111111111111</string></dict></array></dict></plist>`
	var custom, customErr = Decompile([]byte(plist), "Shortcut")
	if customErr != nil || !strings.Contains(custom, "Gym Time") || strings.Contains(custom, "#trigger focus") {
		t.Errorf("unknown Focus mode: err=%v\n%s", customErr, custom)
	}
}

func TestWalletTriggerNeedsAnID(t *testing.T) {
	for _, line := range []string{"#trigger wallet card \"Apple Cash\"", "#trigger wallet merchant \"7-Eleven\""} {
		if _, err := Compile(line+"\nshow(\"x\")\n", "Wallet"); err == nil || !strings.Contains(err.Error(), "in Shortcuts") {
			t.Fatalf("%s: got %v", line, err)
		}
	}
}

// ===================================
// FIND CONTACTS FILTERS
// ===================================

const findContactsSource = `#include 'actions/contacts'

@who = "Sam"
const family = findContacts("Name", "A to Z", 5) where "Group" == "Fam" && "Birthday" isToday
const named = findContacts() where "Name" contains @who
const either = findContacts("Date Modified", "Latest First", 3) where "Phone Numbers" contains "555" || "Relationship to Me" == "Sister" || "Has Photo" == true
const recent = filterContacts(named, "Random") where "First Name" != "Stefan {@who}"
    && "Birthday" inTheLast 3 weeks
    && "Birthday" <> "1990-01-01" "2000-12-31"
    && "Date Created" >= "2026-01-05"
show("{family} {either} {recent}")
`

func TestFindContactsWhere(t *testing.T) {
	var compiled = mustCompile(t, findContactsSource)
	for _, stored := range []string{"WFContentPredicateTableTemplate", "<string>Creation Date</string>", "<string>Last Modified Date</string>", "<string>sister</string>", "<key>WFContentItemLimitEnabled</key>", "<date>1990-01-01T"} {
		if !strings.Contains(string(compiled), stored) {
			t.Errorf("compiled Shortcut is missing %s", stored)
		}
	}

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range []string{
		`where "Group" == "Fam" && "Birthday" isToday`,
		`findContacts() where "Name" contains @who`,
		`"Phone Numbers" contains "555" || "Relationship to Me" == "sister" || "Has Photo" == true`,
		`"Birthday" inTheLast 3 weeks && "Birthday" <> "1990-01-01" "2000-12-31" && "Date Created" >= "2026-01-05"`,
		`"First Name" != "Stefan {@who}"`,
	} {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

func TestFilterFilesWhere(t *testing.T) {
	var compiled = mustCompile(t, `#include 'actions/documents'
@files = getFolderContents(nil)
const old = filterFiles(@files, 3, "Date Modified", "Oldest First") where "File Extension" == "json" && "File Size" > 50 MB && "Date Modified" inTheLast 12 hours
const sorted = filterFiles(@files, nil, "File Size", "Biggest First")
const legacy = filterFiles(@files, 2, "Last Modified Date")
filterFiles(nil)
`)
	for stored, count := range map[string]int{"<key>ByteCountUnit</key>": 1, "<key>WFContentItemLimitEnabled</key>": 2, "<string>Last Modified Date</string>": 3} {
		if found := strings.Count(string(compiled), stored); found != count {
			t.Errorf("expected %s %d times, found %d", stored, count, found)
		}
	}

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range []string{
		`3, "Date Modified", "Oldest First") where "File Extension" == "json" && "File Size" > 50 MB && "Date Modified" inTheLast 12 hours`,
		`nil, "File Size", "Biggest First")`,
		`2, "Date Modified")`,
		"filterFiles(nil)",
	} {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

func TestFindCalendarEventsWhere(t *testing.T) {
	var compiled = mustCompile(t, `#include 'actions/calendar'
@word = "test"
@events = findCalendarEvents("Duration", "Longest First", 3) where "Start Date" <> "2026-12-20" "2026-12-31 08:30" && "Calendar" == "Personal" && "Duration" >= 120 minutes && "My Status" == "pending" && "Number of Attendees" <= 50 && "Is Canceled" == false
const any = findCalendarEvents() where "Start Date" isToday && ("Calendar" == "Personal" || "Has Alarms" == true || "Title" contains @word)
const last = findCalendarEvents() where "Title" contains "a" && "Start Date" inTheLast 12 hours
const narrowed = filterCalendarEvents(@events, "Start Date", "Latest First") where "Start Date" inTheNext 2 weeks
`)
	for stored, count := range map[string]int{"<key>Bounded</key>": 4, "<string>Canceled</string>": 1, "<string>Pending</string>": 1} {
		if found := strings.Count(string(compiled), stored); found != count {
			t.Errorf("expected %s %d times, found %d", stored, count, found)
		}
	}

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range []string{
		`findCalendarEvents("Duration", "Longest First", 3) where "Start Date" <> "2026-12-20" "2026-12-31 08:30" && "Calendar" == "Personal" && "Duration" >= 120 minutes && "My Status" == "Pending" && "Number of Attendees" <= 50 && "Is Canceled" == false`,
		`where "Start Date" isToday && ("Calendar" == "Personal" || "Has Alarms" == true || "Title" contains @word)`,
		`where "Start Date" inTheLast 12 hours && "Title" contains "a"`,
		`"Start Date", "Latest First") where "Start Date" inTheNext 2 weeks`,
	} {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

func TestCalendarSortOrderWords(t *testing.T) {
	var lines = []string{
		`findCalendarEvents("Number of Attendees", "Biggest First") where "Start Date" isToday`,
		`findCalendarEvents("Number of Attendees", "Smallest First") where "Start Date" isToday`,
		`findCalendarEvents("Calendar", "Descending") where "Start Date" isToday`,
		`findCalendarEvents("My Status", "Ascending") where "Start Date" isToday`,
	}
	var source = "#include 'actions/calendar'\n"
	for i, line := range lines {
		source += fmt.Sprintf("const sorted%d = %s\n", i, line)
	}
	var imported, err = Decompile(mustCompile(t, source), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range lines {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

func TestFindRemindersWhere(t *testing.T) {
	var lines = []string{
		`findReminders()`,
		`findReminders("Due Date", "Latest First") where "List" == "Groceries" || "List" != "Work"`,
		`findReminders("Last Modified Date", "Latest First") where "Title" == "a" && "Notes" contains "b" && "URL" == "example.com"`,
		`findReminders("Priority", "Descending", 3) where "Priority" == "Medium" && "Due Date" <> "2026-12-25 04:26" "2026-12-31 04:26"`,
		`findReminders("Date Created", "Oldest First") where "Completion Date" inTheLast 2 weeks && "Tags" !contains "c"`,
		`findReminders("Random") where "Is Completed" == false && "Is Flagged" == true && "Has Subtasks" == true && "Has Alarms" == false`,
		`findReminders("File Path", "Z to A")`,
		`findReminders() where "Due Date" inTheNext 3 hours && "Due Date" inTheLast 30 minutes`,
		`findReminders() where "Date Created" inTheLast 30 seconds && "Last Modified Date" inTheLast 2 hours`,
	}
	var source = "#include 'actions/calendar'\n"
	for i, line := range lines {
		source += fmt.Sprintf("const found%d = %s\n", i, line)
	}
	source += "const narrowed = filterReminders(found0, \"List\", \"Ascending\")\n"

	var imported, err = Decompile(mustCompile(t, source), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range append(lines, `"List", "Ascending")`) {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

func TestFindPhotosWhere(t *testing.T) {
	var lines = []string{
		`findPhotos()`,
		`findPhotos("Date Taken", "Latest First", 5) where "Album" == "Recents" && "Media Type" != "Video" && "Photo Type" == "Live Photo" && "Orientation" == "Up Mirrored" && "Width" == 1024 && "Duration" >= 1 minutes && "Frame Rate" > 30 && "Time Taken" inTheLast 1 hours`,
		`findPhotos("Width", "Smallest First") where "Is a Screenshot" == true || "Is a Screen Recording" == false || "Is Favorite" == true || "Height" < 1024`,
		`findPhotos("Media Type", "Ascending") where "Date Taken" < "2026-12-01 05:18" && "Date Created" inTheLast 2 seconds && "Date Modified" inTheLast 2 years`,
		`findPhotos("Frame Rate", "Biggest First") where "Frame Rate" < 29.97 && "Time Taken" > "6:18 AM" && "Time Taken" <> "12:00 AM" "11:59 PM"`,
		`findPhotos("Random")`,
	}
	var source = "#include 'actions/photos'\n"
	for i, line := range lines {
		source += fmt.Sprintf("const found%d = %s\n", i, line)
	}
	source += "const narrowed = filterPhotos(found0, \"Time Taken\", \"Oldest First\") where \"Time Taken\" == \"18:30\"\n"

	var imported, err = Decompile(mustCompile(t, source), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range append(lines, `"Time Taken", "Oldest First") where "Time Taken" == "6:30 PM"`) {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

func TestFindNotesWhere(t *testing.T) {
	var lines = []string{
		`findNotes()`,
		`findNotes("Creation Date", "Latest First", 5) where "Name" contains "a" && "Body" contains "b" && "Folder" == "Notes" && "Tags" contains "#CherriTest"`,
		`findNotes("Folder", "Descending") where "Creation Date" < "2026-12-01 12:00" || "Creation Date" == "2026-12-01" || "Creation Date" != "2026-12-01" || "Creation Date" > "2026-12-01"`,
		`findNotes("Name", "Ascending") where "Last Modified Date" inTheLast 30 seconds && "Creation Date" inTheNext 2 years && "Last Modified Date" <> "2026-12-01" "2026-12-31"`,
		`findNotes("Random") where "Creation Date" isToday`,
	}
	var source = "#include 'actions/documents'\n"
	for i, line := range lines {
		source += fmt.Sprintf("const found%d = %s\n", i, line)
	}
	source += "const narrowed = filterNotes(found0, \"Last Modified Date\", \"Oldest First\") where \"Tags\" contains \"cherri\"\n"

	var compiled = mustCompile(t, source)
	for _, stored := range []string{
		"<string>applenotes:folder/DefaultFolder-CloudKit</string>",
		"<string>applenotes:tag/CherriTest</string>",
		"<string>applenotes:tag/cherri</string>",
		"<string>WFLinkDynamicOptionSubstitutableState</string>",
		"<string>com.apple.mobilenotes</string>",
		"<string>NoteEntity</string>",
		"<key>ActionRequiresAppInstallation</key>",
	} {
		if !strings.Contains(string(compiled), stored) {
			t.Errorf("compiled shortcut is missing %s", stored)
		}
	}
	if strings.Contains(string(compiled), "is.workflow.actions.comment") {
		t.Error("the default folder doesn't need a note")
	}

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range append(lines, `"Last Modified Date", "Oldest First") where "Tags" contains "#cherri"`) {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
}

// Mail's Find Messages stores its fields under other names than its menu shows.
func TestFindEmailsWhere(t *testing.T) {
	var lines = []string{
		`findEmails()`,
		`findEmails("Date Received", "Latest First", 3) where "Subject" == "a" && "Subject" != "b" && "Subject" contains "c" && "Subject" !contains "d" && "Subject" beginsWith "e" && "Subject" endsWith "f"`,
		`findEmails("Subject", "A to Z") where "Body" contains "a" || "Body" !contains "b" || "Read" == true || "Read" == false`,
		`findEmails("Body", "Ascending") where "Date Received" inTheLast 7 days && "Date Received" inTheNext 2 years && "Date Received" <> "2026-12-01" "2026-12-31"`,
		`findEmails("Read", "Smallest First") where "Date Received" isToday || "Date Received" == "2026-12-26 12:04"`,
		`findEmails("Random")`,
	}
	var source = "#include 'actions/sharing'\n"
	for i, line := range lines {
		source += fmt.Sprintf("const found%d = %s\n", i, line)
	}
	source += "const unread = filterEmails(found0, \"Date Received\") where \"Read\" == false\n"

	var compiled = mustCompile(t, source)
	for _, stored := range []string{
		"<string>dateReceived</string>",
		"<string>isRead</string>",
		"<string>subject</string>",
		"<string>body</string>",
		"<string>MailMessageEntity</string>",
		"<string>com.apple.mobilemail</string>",
		"<key>Bounded</key>",
	} {
		if !strings.Contains(string(compiled), stored) {
			t.Errorf("compiled shortcut is missing %s", stored)
		}
	}

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range append(lines, `"Date Received") where "Read" == false`) {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
	// The old call with one argument still compiles.
	mustCompile(t, "#include 'actions/sharing'\nfindEmail(\"a\")\n")
}

// Messages stores the sender as a contact, and marks only the first Date row as bounded.
func TestFindMessagesWhere(t *testing.T) {
	var lines = []string{
		`findMessages()`,
		`findMessages("Date", "Latest First", 3) where "Sender" == "+15555550100" && "Subject" contains "a" && "Body" !contains "b"`,
		`findMessages("Subject", "Descending") where "Sender" != "sam@example.com" || "Subject" endsWith "c" || "Is Read" == true || "Is Read" == false`,
		`findMessages("Body", "Ascending") where "Date" inTheLast 7 weeks && "Date" <> "2026-12-01" "2026-12-31" && "Date" > "2026-12-15 12:20"`,
		`findMessages("Is Read", "Smallest First") where "Date" <= "2026-12-01"`,
		`findMessages("Random")`,
	}
	var source = "#include 'actions/sharing'\n"
	for i, line := range lines {
		source += fmt.Sprintf("const found%d = %s\n", i, line)
	}
	source += "const today = filterMessages(found0, \"Date\") where \"Date\" isToday\n"

	var compiled = mustCompile(t, source)
	for _, stored := range []string{
		"<string>author</string>",
		"<string>date</string>",
		"<string>isRead</string>",
		"<string>MessageEntity</string>",
		"<string>com.apple.MobileSMS</string>",
		"<string>WFContactHandleSubstitutableState</string>",
		"<string>WFContactFieldValue</string>",
	} {
		if !strings.Contains(string(compiled), stored) {
			t.Errorf("compiled shortcut is missing %s", stored)
		}
	}
	for line, bounded := range map[string]int{lines[3]: 1, lines[4]: 0} {
		var alone = mustCompile(t, "#include 'actions/sharing'\n"+line+"\n")
		if count := strings.Count(string(alone), "<key>Bounded</key>"); count != bounded {
			t.Errorf("%s marks %d rows as bounded, expected %d", line, count, bounded)
		}
	}

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range append(lines, `"Date") where "Date" isToday`) {
		if !strings.Contains(imported, line) {
			t.Errorf("import is missing %s in:\n%s", line, imported)
		}
	}
	mustCompile(t, imported)
	mustCompile(t, "#include 'actions/sharing'\nfindMessage(\"a\")\n")

	// Shortcuts stores no value on a row that says "Is Read".
	var untouched = regexp.MustCompile(`<key>Bool</key>\s*<true/>`).ReplaceAll(mustCompile(t, "#include 'actions/sharing'\nfindMessages() where \"Is Read\" == true\n"), nil)
	var read, readErr = Decompile(untouched, "Shortcut")
	if readErr != nil {
		t.Fatal(readErr)
	}
	if !strings.Contains(read, `findMessages() where "Is Read" == true`) {
		t.Errorf("a row with no value should import as true:\n%s", read)
	}
}

// Every app marks only the first date row. Rows added after it can compare the same date in any way.
func TestFindExtraDateRows(t *testing.T) {
	var unlocked = regexp.MustCompile(`<key>Removable</key>\s*<false/>`)
	for _, check := range []struct {
		line            string
		bounded, locked int
	}{
		{`findEmails() where "Date Received" inTheLast 7 days && "Date Received" > "2026-12-01 12:45"`, 1, 0},
		{`findEmails() where "Date Received" <= "2026-12-01"`, 0, 0},
		{`findCalendarEvents() where "Start Date" inTheNext 7 days && "Start Date" > "2026-12-01"`, 1, 1},
		{`findCalendarEvents() where "Start Date" isToday && ("Start Date" != "2026-12-01" || "Title" contains "a")`, 1, 1},
	} {
		var source = "#include 'actions/sharing'\n#include 'actions/calendar'\n" + check.line + "\n"
		var compiled = mustCompile(t, source)
		if count := strings.Count(string(compiled), "<key>Bounded</key>"); count != check.bounded {
			t.Errorf("%s marks %d rows as bounded, expected %d", check.line, count, check.bounded)
		}
		if count := len(unlocked.FindAll(compiled, -1)); count != check.locked {
			t.Errorf("%s locks %d rows, expected %d", check.line, count, check.locked)
		}
		var imported, err = Decompile(compiled, "Shortcut")
		if err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(imported, check.line) {
			t.Errorf("import is missing %s in:\n%s", check.line, imported)
		}
		mustCompile(t, imported)
	}

	// The comparison that can be locked is, wherever it was written.
	var swapped, err = Decompile(mustCompile(t, "#include 'actions/calendar'\nfindCalendarEvents() where \"Start Date\" > \"2026-12-01\" && \"Start Date\" isToday\n"), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(swapped, `where "Start Date" isToday && "Start Date" > "2026-12-01"`) {
		t.Errorf("expected the locked Start Date first:\n%s", swapped)
	}
}

// A folder other than Notes has to be picked in Shortcuts, and the note saying so must not pile up.
func TestNotesFolderIsLeftToBePicked(t *testing.T) {
	var source = "#include 'actions/documents'\nconst work = findNotes() where \"Folder\" == \"Work\" || \"Folder\" == \"School\"\n"
	var compiled = string(mustCompile(t, source))
	if !strings.Contains(compiled, "tap each folder and pick") || strings.Count(compiled, "is.workflow.actions.comment") != 1 {
		t.Fatalf("expected one note about picking the folders:\n%s", compiled)
	}
	var first = importAgain(t, source)
	if !strings.Contains(first, `"Folder" == "Work" || "Folder" == "School"`) || strings.Contains(first, "Set up once") {
		t.Fatalf("unexpected import:\n%s", first)
	}
	if second := importAgain(t, first); second != first {
		t.Errorf("the second import differs:\n%s\n---\n%s", first, second)
	}

	// Once picked, the folder keeps its ID and needs no note.
	var line = `findNotes() where "Folder" == "Work" "applenotes:folder/0000-AAAA"`
	var picked = mustCompile(t, "#include 'actions/documents'\n"+line+"\n")
	if !strings.Contains(string(picked), "<string>applenotes:folder/0000-AAAA</string>") || strings.Contains(string(picked), "Set up once") {
		t.Fatalf("the picked folder was not kept:\n%s", picked)
	}
	var imported, err = Decompile(picked, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, line) {
		t.Errorf("import lost the folder ID:\n%s", imported)
	}
}

// Shortcuts lets a variable be put where the folder goes. Code can't say that, so the action is kept whole.
func TestImportKeepsAVariableNotesFolder(t *testing.T) {
	var source = `rawAction("is.workflow.actions.filter.notes", {"WFContentItemFilter": {"Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": false, "WFActionParameterFilterTemplates": [{"Operator": 4, "Property": "Folder", "Removable": true, "Values": {"Unit": 4, "Enumeration": {"Value": {"Value": {"Type": "Variable", "VariableName": "x"}, "WFSerializationType": "WFTextTokenAttachment"}, "WFSerializationType": "WFLinkDynamicOptionSubstitutableState"}}}]}, "WFSerializationType": "WFContentPredicateTableTemplate"}})
`
	var imported, err = Decompile(mustCompile(t, source), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, "rawAction(") || !strings.Contains(imported, "TODO: Kept as a raw action") {
		t.Fatalf("expected the filter to be kept as a raw action:\n%s", imported)
	}
	mustCompile(t, imported)
}

// An order stored with no sort does nothing, so it isn't written.
func TestImportDropsALeftoverSortOrder(t *testing.T) {
	var source = `rawAction("is.workflow.actions.filter.reminders", {"WFContentItemSortOrder": "Z to A"})`
	var imported, err = Decompile(mustCompile(t, source+"\n"), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, "findReminders()") {
		t.Fatalf("expected a plain findReminders():\n%s", imported)
	}
	mustCompile(t, imported)
}

// Shortcuts stores nothing for an untouched action, but it still only looks at the next 7 days.
func TestImportWritesTheHiddenCalendarRange(t *testing.T) {
	var imported, err = Decompile(mustCompile(t, "rawAction(\"is.workflow.actions.filter.calendarevents\")\n"), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, `findCalendarEvents() where "Start Date" inTheNext 7 days`) {
		t.Fatalf("the default range is missing:\n%s", imported)
	}
	mustCompile(t, imported)
}

func TestTypedDatesUseTheGivenTimeZone(t *testing.T) {
	var previous = time.Local
	defer func() { time.Local = previous }()
	// What Go assumes on an iPhone.
	time.Local = time.UTC

	SetTimeZone("America/New_York")
	SetTimeZone("Nowhere/Nothing")

	var compiled = string(mustCompile(t, "#include 'actions/contacts'\nfindContacts() where \"Birthday\" > \"2026-12-01\"\n"))
	if !strings.Contains(compiled, "<date>2026-12-01T05:00:00Z</date>") {
		t.Errorf("date is not midnight in New York:\n%s", compiled)
	}
}

func TestWhereMistakesAreReported(t *testing.T) {
	for source, expected := range map[string]string{
		`findContacts() where "Name" == "a" && "Company" == "b" || "Notes" == "c"`:                                "can't be mixed",
		`findContacts() where "Shoe Size" == "9"`:                                                                 "can't be filtered on",
		`findContacts() where "Has No Photo" == true`:                                                             "== false",
		`findContacts() where "Group" contains "Fam"`:                                                             "doesn't work with",
		`findContacts() where "Date Created" inTheNext 2 days`:                                                    "doesn't work with",
		`findContacts() where "Birthday" == "tomorrow"`:                                                           "date written as",
		`findContacts() where "Birthday" inTheLast 2 fortnights`:                                                  "Expected a unit (days",
		`findContacts() where "Birthday" inTheLast 2 hours`:                                                       "Expected a unit (days",
		`filterFiles(nil) where "File Size" > 50MB`:                                                               "like 50 MB",
		`filterFiles(nil) where "File Size" contains 5 MB`:                                                        "doesn't work with",
		`alert("hi") where "Name" == "a"`:                                                                         "doesn't take a 'where' filter",
		`findContacts() where ("Name" == "a" && "Company" == "b") || "Notes" == "c"`:                              "either one thing or several things",
		`findCalendarEvents()`:                                                                                    "needs a \"Start Date\"",
		`findCalendarEvents() where "Title" == "a"`:                                                               "This filter needs \"Start Date\"",
		`findCalendarEvents() where "Start Date" isToday || "Title" == "a"`:                                       "in parentheses",
		`findCalendarEvents() where ("Start Date" isToday || "Title" == "a")`:                                     "outside the parentheses",
		`findCalendarEvents() where "Start Date" > "2026-12-01"`:                                                  "doesn't work with",
		`findCalendarEvents() where "Start Date" isToday && "Title" == "a" && ("Notes" == "b" || "Notes" == "c")`: "only other comparison",
		`findCalendarEvents() where "Start Date" isToday && ("Notes" == "b" || "Notes" == "c"`:                    "closing parenthesis",
		`findCalendarEvents() where "Start Date" isToday && "My Status" == "Maybe"`:                               "Choose one of: Accepted",
		`findCalendarEvents() where "Start Date" isToday && "Is Not All Day" == true`:                             "\"Is All Day\" == false",
		`findCalendarEvents() where "Start Date" isToday && "Duration" > 2 weeks`:                                 "Expected a unit (seconds",
		`findReminders() where "Is Not Completed" == true`:                                                        "\"Is Completed\" == false",
		`findReminders() where "Due Date" inTheNext 30 seconds`:                                                   "Expected a unit (minutes",
		`findReminders() where "Completion Date" inTheNext 2 hours`:                                               "Expected a unit (days",
		`findPhotos() where "Frame Rate" == 30`:                                                                   "doesn't work with",
		`findPhotos() where "Frame Rate" > "fast"`:                                                                "typed number",
		`findPhotos() where "Width" > 10.5`:                                                                       "whole number",
		`findPhotos() where "Time Taken" > "2026-12-25"`:                                                          "6:30 PM",
		`findPhotos() where "Time Taken" inTheLast 2 days`:                                                        "Expected a unit (seconds",
		`findPhotos() where "Date Taken" inTheLast 2 hours`:                                                       "Expected a unit (days",
		`findPhotos() where "Date Taken" inTheNext 2 days`:                                                        "doesn't work with",
		`findPhotos() where "Duration" > 2 days`:                                                                  "Expected a unit (seconds",
		`findPhotos() where "Photo Type" == "Portrait"`:                                                           "Choose one of: Live Photo",
		`findPhotos() where "Is Not Favorite" == true`:                                                            "\"Is Favorite\" == false",
		`findReminders() where "Tags" == "a"`:                                                                     "doesn't work with",
		`findReminders() where "Priority" == "Urgent"`:                                                            "Choose one of: None",
		`findNotes() where "Name" == "a"`:                                                                         "doesn't work with",
		`findNotes() where "Tags" !contains "a"`:                                                                  "doesn't work with",
		`findNotes() where "Creation Date" >= "2026-12-01"`:                                                       "doesn't work with",
		`findNotes() where "Folder" == Shortcuts`:                                                                 "Undefined",
		`findNotes() where "Tags" contains "two words"`:                                                           "can't have spaces",
		`findNotes() where "Tags" contains "#"`:                                                                   "needs a name",
		`findEmails() where "Not Read" == true`:                                                                   "== false",
		`findEmails() where "Sender" == "a"`:                                                                      "can't be filtered on",
		`findEmails() where "Body" == "a"`:                                                                        "doesn't work with",
		`findEmails() where "Read" != true`:                                                                       "doesn't work with",
		`findMessages() where "Sender" == "Sam"`:                                                                  "phone number or email",
		`findMessages() where "Sender" contains "555"`:                                                            "doesn't work with",
		`findMessages() where "Body" == "a"`:                                                                      "doesn't work with",
		`findMessages() where "Not Is Read" == true`:                                                              "== false",
	} {
		var _, err = Compile("#include 'actions/contacts'\n#include 'actions/calendar'\n#include 'actions/photos'\n#include 'actions/documents'\n#include 'actions/sharing'\n"+source+"\n", "Shortcut")
		if err == nil || !strings.Contains(err.Error(), expected) {
			t.Errorf("%s: expected an error about %q, got %v", source, expected, err)
		}
	}
}

func TestImportNeverDropsAFilter(t *testing.T) {
	// One has a where clause that can't express this filter, the other has no where clause at all.
	for identifier, bounded := range map[string]string{"filter.files": "true", "filter.windows": "false"} {
		checkFilterIsKept(t, identifier, bounded)
	}
}

func checkFilterIsKept(t *testing.T, identifier string, bounded string) {
	t.Helper()
	var source = `rawAction("is.workflow.actions.` + identifier + `", {"WFContentItemFilter": {"Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": ` + bounded + `, "WFActionParameterFilterTemplates": [{"Operator": 2, "Property": "Creation Date", "Removable": true, "Values": {"Unit": 4, "Date": "2026-01-05T05:00:00Z"}}]}, "WFSerializationType": "WFContentPredicateTableTemplate"}})
`
	var compiled = mustCompile(t, source)
	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, "rawAction(") || !strings.Contains(imported, "TODO: Kept as a raw action") {
		t.Fatalf("expected the filter to be kept as a raw action:\n%s", imported)
	}
	var again = string(mustCompile(t, imported))
	for _, stored := range []string{"<date>2026-01-05T05:00:00Z</date>", "<string>WFContentPredicateTableTemplate</string>", "<integer>2</integer>"} {
		if !strings.Contains(again, stored) {
			t.Errorf("recompiled filter is missing %s", stored)
		}
	}
}

// ===================================
// LOOPS THROUGH IMPORT AND BACK
// ===================================

// importAgain compiles source and reads the result back as code.
func importAgain(t *testing.T, source string) string {
	t.Helper()
	var compiled, err = Compile(source, "Loop")
	if err != nil {
		t.Fatalf("compile: %v\n%s", err, source)
	}
	var code, importErr = Decompile(compiled, "Loop")
	if importErr != nil {
		t.Fatalf("import: %v", importErr)
	}
	return code
}

// A loop used to gain a `_` variable and a nothing() each time it went out and came back, and the second import did not compile.
func TestLoopsSurviveRepeatedImports(t *testing.T) {
	var sources = map[string]string{
		"written here": "@list = \"a\"\nfor _ in @list {\n\trepeat _ for 2 {\n\t\talert(\"in\")\n\t}\n}\nfor found in @list {\n\talert(\"{found}\")\n}\nalert(\"after\")\n",
		// The dictionary read comes first on purpose: it used to leave the importer's position one action behind.
		"made by an earlier compiler": "@dict = {\"key\": \"v\"}\n@val = @dict['key']\nfor _ in @val {\n\t@_ = RepeatItem\n\t@found = RepeatItem\n}\nrepeat _ for 2 {\n\t@_ = RepeatIndex\n}\nnothing()\nnothing()\nalert(\"after\")\n",
	}
	for name, source := range sources {
		var first = importAgain(t, source)
		if strings.Contains(first, "@_") || strings.Contains(first, "nothing()") {
			t.Errorf("%s: the import still carries a loop leftover:\n%s", name, first)
		}
		if second := importAgain(t, first); second != first {
			t.Errorf("%s: the second import differs:\n%s\n---\n%s", name, first, second)
		}
	}
}

func TestImportKeepsAskDefaultAnswer(t *testing.T) {
	var imported, err = Decompile(mustCompile(t, "const name = prompt(\"Name?\", \"Text\", \"Stefan\")\nshow(name)\n"), "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(imported, `"Stefan"`) {
		t.Fatalf("default answer was dropped:\n%s", imported)
	}
	mustCompile(t, imported)
}

// ===================================
// LOOK-ALIKE ACTIONS
// ===================================

// Shortcuts can leave out a value that is still on its default. Several actions then share one identifier with nothing
// to tell them apart, and the importer has to pick the default one, not whichever name sorts first.
func TestImportPrefersTheDefaultAction(t *testing.T) {
	var source = "@c = selectContact()\nconst r = round(3.4, \"Tenths\")\nconfirm(\"Hi\", \"Title\")\n" +
		"updateContact(@c, \"First Name\", \"Sam\")\nconst m = matchText(\"a+\", \"caaat\")\nshow(\"{r} {m}\")\n"
	var defaults = regexp.MustCompile(`<key>(WFAlertActionCancelButtonShown|WFRoundMode|Mode)</key>\s*(<true/>|<false/>|<string>[^<]*</string>)`)
	var compiled = defaults.ReplaceAll(mustCompile(t, source), nil)

	var imported, err = Decompile(compiled, "Shortcut")
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"confirm(\"Hi\"", "updateContact(@c", "round(3.4", "matchText(\"a+\""} {
		if !strings.Contains(imported, want) {
			t.Errorf("import is missing %q:\n%s", want, imported)
		}
	}
}

// ===================================
// ADD, SUBTRACT AND APPEND
// ===================================

// The actions a compiled Shortcut runs, by the end of each identifier, with the operation on a math action.
func actionSteps(t *testing.T, compiled []byte) string {
	t.Helper()
	var shortcut struct {
		WFWorkflowActions []struct {
			WFWorkflowActionIdentifier string
			WFWorkflowActionParameters map[string]any
		}
	}
	if _, err := plist.Unmarshal(compiled, &shortcut); err != nil {
		t.Fatal(err)
	}
	var steps []string
	var made = make(map[string]bool)
	for _, action := range shortcut.WFWorkflowActions {
		var parts = strings.Split(action.WFWorkflowActionIdentifier, ".")
		var step = parts[len(parts)-1]
		if step == "math" {
			step += fmt.Sprint(action.WFWorkflowActionParameters["WFMathOperation"])
		}
		steps = append(steps, step)
		if id, ok := action.WFWorkflowActionParameters["UUID"].(string); ok {
			if made[id] {
				t.Errorf("two actions share the UUID of %s", step)
			}
			made[id] = true
		}
	}
	return strings.Join(steps, " ")
}

// `+=` only added when the right side was a typed whole number. Decimals, variables, loop values and action results
// compiled to a Set Variable that pointed at nothing, so a running total came out as the last value or empty.
func TestModifiersDoTheirMath(t *testing.T) {
	var cases = []struct{ source, steps string }{
		{"@t = 1\n@t += 4.5\n", "number setvariable math+ setvariable"},
		{"@t = 1\n@t += 5\n@t += 5\n", "number setvariable math+ setvariable math+ setvariable"},
		{"@t = 1\n@b = 2\n@t += @b\n", "number setvariable number setvariable math+ setvariable"},
		{"@t = 9\n@t -= 1.5\n", "number setvariable math- setvariable"},
		{"@t = 8\n@b = 2\n@t /= @b\n", "number setvariable number setvariable math÷ setvariable"},
		{"@t = 1\n@a = 2\n@t += @a * 3\n", "number setvariable number setvariable math× math+ setvariable"},
		{"#include 'actions/device'\n@t = 0\nconst b = getBatteryLevel()\n@t += b\n", "number setvariable getbatterylevel math+ setvariable"},
		{"#include 'actions/device'\n@t = 0\n@t += getBatteryLevel()\n", "number setvariable getbatterylevel math+ setvariable"},
		{"@t = 0\nrepeat i for 3 {\n@t += @i\n}\n", "number setvariable count setvariable math+ setvariable nothing count nothing"},
		{"@t = 0\n@l = [1.5, 2]\nfor p in @l {\n@t += @p\n}\n", "number setvariable list setvariable each setvariable math+ setvariable nothing each nothing"},
		{"@s = \"a\"\n@s += 5\n", "gettext setvariable gettext setvariable"},
		{"@s = \"a\"\n@b = \"c\"\n@s += @b\n", "gettext setvariable gettext setvariable gettext setvariable"},
		{"@b = \"x\"\n@l: array\n@l += @b\n", "gettext setvariable appendvariable"},
		{"#include 'actions/device'\n@s = \"a\"\n@s += getBatteryLevel()\n@s += getBatteryLevel()\n", "gettext setvariable getbatterylevel gettext setvariable getbatterylevel gettext setvariable"},
		{"@l: array\n@l += [1, 2]\n", "list appendvariable"},
	}
	for _, each := range cases {
		if got := actionSteps(t, mustCompile(t, each.source)); got != each.steps {
			t.Errorf("%q\n got %s\nwant %s", each.source, got, each.steps)
		}
	}

	for _, source := range []string{"@t = 1\n@t -= \"x\"\n", "@t = 1\n@t += [1]\n", "@l: array\n@l -= 1\n", "@l: array\n@l += qty(1, \"min\")\n"} {
		if _, err := Compile(source, "Example"); err == nil {
			t.Errorf("%q should be an error", source)
		}
	}

	// The right side has to point at the action's output. It used to name a variable that doesn't exist.
	var compiled = string(mustCompile(t, "#include 'actions/device'\n@t = 0\n@t += getBatteryLevel()\n"))
	if !strings.Contains(strings.Join(strings.Fields(compiled), ""), "<key>OutputName</key><string>t_operand</string><key>OutputUUID</key>") {
		t.Error("the operand doesn't point at the action's output")
	}
}

// ===================================
// CALCULATIONS AND CONDITIONS
// ===================================

// A calculation used to lose everything after a variable with a type, the key of a dictionary value, and choked on a
// comment at the end of its line.
func TestCalculationsKeepEverything(t *testing.T) {
	const start = "@n = 4\n@d = {\"k\": 2}\n"
	const before = "number setvariable dictionary setvariable "
	for _, each := range []struct{ line, steps, imported string }{
		{"@t = @n.number + 1", "math+ setvariable", "@t = @n.number + 1"},
		{"@t = @n + @n.number", "math+ setvariable", "@t = @n + @n.number"},
		{"@t = 1 + @d['k']", "math+ setvariable", "@t = 1 + @d['k']"},
		{"@t = @n + 1 // one more", "math+ setvariable", "@t = @n + 1"},
		{"@t = @n // plus + nothing", "setvariable", "@t = @n"},
		{"@t = @n + 1000000", "math+ setvariable", "@t = @n + 1000000"},
		{"@t = -2 - 1", "math- setvariable", "@t = -2 - 1"},
		{"@t = -5 % 2", "calculateexpression setvariable", "@t = -5 % 2"},
		{"@t = (1 + 2)", "calculateexpression setvariable", "@t = (1 + 2)"},
		{"@t = -2", "number setvariable", "@t = -2"},
	} {
		var compiled = mustCompile(t, start+each.line+"\nshow(\"end\")\n")
		if want, got := before+each.steps+" showresult", actionSteps(t, compiled); got != want {
			t.Errorf("%q\n got %s\nwant %s", each.line, got, want)
		}
		var imported, err = Decompile(compiled, "Shortcut")
		if err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(imported, each.imported+"\n") {
			t.Errorf("%q came back as\n%s", each.line, imported)
		}
	}
}

// Importing an If lost the second number of "is between", every date comparison, and Shortcuts' own variables, like
// Current Date and Clipboard.
func TestImportKeepsConditions(t *testing.T) {
	const start = "@n = 4\nconst a = date(\"October 5, 2026\")\nconst b = date(\"October 9, 2026\")\n"
	for _, condition := range []string{
		"@n <> 1 5", "@n > 2 && @n <> -1 5.5", "CurrentDate > a", "CurrentDate <> a b", "a < CurrentDate",
		"CurrentDate > qty(3, \"days\")", "CurrentDate isToday", "Clipboard contains \"x\"",
		"Device['Current Appearance'] == \"Dark\"", "!ShortcutInput",
	} {
		var source = start + "\nif " + condition + " {\n\tshow(\"yes\")\n}\n"
		var imported, err = Decompile(mustCompile(t, source), "Shortcut")
		if err != nil {
			t.Errorf("%s: %v", condition, err)
			continue
		}
		if !strings.Contains(imported, "if "+condition+" {\n") {
			t.Errorf("%s came back as\n%s", condition, imported)
		}
	}

	for _, line := range []string{"@x = CurrentDate", "@x = Clipboard", "@x = Device", "@x = Clipboard.number", "@x = ShortcutInput.text"} {
		var imported, err = Decompile(mustCompile(t, line+"\n"), "Shortcut")
		if err != nil || !strings.Contains(imported, line+"\n") {
			t.Errorf("%s came back as\n%s%v", line, imported, err)
		}
	}
}

// Add to Variable has to stay Add to Variable through an import and a rebuild.
func TestImportKeepsAddToVariable(t *testing.T) {
	for _, source := range []string{
		"@l: array\n@l += \"a\"\n@l += \"b\"\nshow(\"{@l}\")\n",
		"@b = \"x\"\n@l: array\n@l += @b\nshow(\"{@l}\")\n",
		"@l: array\n@l = \"seed\"\n@l += \"b\"\nshow(\"{@l}\")\n",
	} {
		var compiled = mustCompile(t, source)
		var imported, err = Decompile(compiled, "Shortcut")
		if err != nil {
			t.Fatal(err)
		}
		if want, got := actionSteps(t, compiled), actionSteps(t, mustCompile(t, imported)); got != want {
			t.Errorf("%q\n got %s\nwant %s\n%s", source, got, want, imported)
		}
	}
}

// The shape Shortcuts itself writes, from an export of both Claude actions.
func TestClaudeActions(t *testing.T) {
	var code = "analyzePhotoWithClaude()\nconst answer = askClaude(\"hello\")\naskClaude(answer, false)\n"
	var result, err = Compile(code, "Claude")
	if err != nil {
		t.Fatal(err)
	}

	var compiled = string(result)
	for _, wanted := range []string{
		"com.anthropic.claude.ClaudeCameraCaptureIntent",
		"com.anthropic.claude.ClaudeAppIntentsExtension",
		"<string>Q6L2SF6YDW</string>",
		"<key>message</key>",
		"<string>hello</string>",
	} {
		if !strings.Contains(compiled, wanted) {
			t.Errorf("missing %s", wanted)
		}
	}
	// Shortcuts leaves the switch out while it's on, and writes it once it's off.
	if strings.Count(compiled, "<key>ShowWhenRun</key>") != 1 {
		t.Errorf("ShowWhenRun should be written once, for the action that turns it off")
	}

	var back, importError = Decompile(result, "Claude")
	if importError != nil {
		t.Fatal(importError)
	}
	for _, wanted := range []string{"analyzePhotoWithClaude()", "askClaude(\"hello\")", "askClaude(answer, false)"} {
		if !strings.Contains(back, wanted) {
			t.Errorf("import lost %s:\n%s", wanted, back)
		}
	}
	if strings.Contains(back, "rawAction") {
		t.Errorf("imported as a raw action:\n%s", back)
	}
}

// Three mistakes every AI model keeps making when it writes Cherri. Each can only mean one thing, so they build.
func TestForgivesWhatModelsGetWrong(t *testing.T) {
	var uuid = regexp.MustCompile(`[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}`)
	var build = func(code string) string {
		t.Helper()
		var result, err = Compile(code, "x")
		if err != nil {
			t.Fatalf("%v\n%s", err, code)
		}
		return uuid.ReplaceAllString(string(result), "")
	}

	// Written the wrong way, then the right way.
	for _, pair := range [][2]string{
		{`#trigger notification ["calendar"] message "dentist"`, `#trigger notification "calendar" message "dentist"`},
		{`#trigger wifi joined ["Home [5G]", "Work"]`, `#trigger wifi joined "Home [5G]", "Work"`},
		{`#trigger sound [doorbell, dog]`, `#trigger sound doorbell, dog`},
		{`#trigger app ["photos", "camera"] closed`, `#trigger app "photos", "camera" closed`},
		{`#trigger leave [16:00 to 18:00]`, `#trigger leave 16:00 to 18:00`},
		{`#trigger battery 20 [fallsBelow]`, `#trigger battery 20 fallsBelow`},
		{`#trigger bluetooth connect ["Car"] // my car`, `#trigger bluetooth connect "Car"`},
		{`#trigger time 8:00 PM every week on [mon, tue]`, `#trigger time 8:00 PM every week on mon, tue`},
	} {
		if build(pair[0]+"\n\nalert(\"a\")") != build(pair[1]+"\n\nalert(\"a\")") {
			t.Errorf("%s isn't the same as %s", pair[0], pair[1])
		}
	}

	if build("const l = list(\"a\")\nconst n = count(l)\nalert(\"{@n} left\")") != build("const l = list(\"a\")\nconst n = count(l)\nalert(\"{n} left\")") {
		t.Error("{@n} isn't the same as {n} for a constant")
	}
	if _, err := Compile("alert(\"{@nobody}\")", "x"); err == nil {
		t.Error("a name nobody defined has to stay an error")
	}
}

func TestFilterWithParentheses(t *testing.T) {
	var actionsIn = func(code string) []map[string]any {
		t.Helper()
		var result, err = Compile(code, "x")
		if err != nil {
			t.Fatalf("%v\n%s", err, code)
		}
		var shortcut struct {
			WFWorkflowActions []map[string]any
		}
		if _, err = plist.Unmarshal(result, &shortcut); err != nil {
			t.Fatal(err)
		}
		return shortcut.WFWorkflowActions
	}
	var parameters = func(action map[string]any) map[string]any {
		return action["WFWorkflowActionParameters"].(map[string]any)
	}
	var prefixAndRows = func(action map[string]any) (any, int) {
		var value = parameters(action)["WFContentItemFilter"].(map[string]any)["Value"].(map[string]any)
		return value["WFActionParameterFilterPrefix"], len(value["WFActionParameterFilterTemplates"].([]any))
	}

	var found = actionsIn(`const mail = findEmails("Date Received", "Latest First", 3) where "Read" == false && ("Subject" contains "urgent" || "Subject" contains "asap") && "Date Received" isToday
show("{mail}")`)
	if len(found) != 3 {
		t.Fatalf("expected find, filter and show, got %d actions", len(found))
	}
	var first, second = parameters(found[0]), parameters(found[1])
	if prefix, rows := prefixAndRows(found[0]); fmt.Sprint(prefix) != "1" || rows != 2 {
		t.Errorf("the find should match all of 2, got %v of %d", prefix, rows)
	}
	if prefix, rows := prefixAndRows(found[1]); fmt.Sprint(prefix) != "0" || rows != 2 {
		t.Errorf("the filter should match any of 2, got %v of %d", prefix, rows)
	}
	if _, hasInput := first["WFContentItemInputParameter"]; hasInput {
		t.Error("the find has nothing to take in")
	}
	// A limit on the first part would throw away mail the second part still has to look at.
	if first["WFContentItemLimitNumber"] != nil || second["WFContentItemLimitNumber"] == nil || first["WFContentItemSortProperty"] != nil {
		t.Error("the sort and the limit belong to the last action")
	}
	var input = second["WFContentItemInputParameter"].(map[string]any)["Value"].(map[string]any)
	if input["OutputUUID"] != first["UUID"] || first["UUID"] == second["UUID"] || second["CustomOutputName"] != "mail" {
		t.Errorf("the filter doesn't take in what the find found: %v", input)
	}

	// Parentheses that change nothing stay one action.
	for _, code := range []string{
		`findEmails() where ("Read" == false && "Date Received" isToday)`,
		`findEmails() where ("Subject" contains "a" || "Subject" contains "b")`,
		`findEmails() where "Read" == false && ("Date Received" isToday)`,
		`findEmails() where "Subject" contains "a" || ("Subject" contains "b" || "Subject" contains "c")`,
	} {
		if count := len(actionsIn(code)); count != 1 {
			t.Errorf("%d actions for %s", count, code)
		}
	}

	// Two groups, and a list that's only filtered.
	if count := len(actionsIn(`findEmails() where ("Subject" contains "a" || "Subject" contains "b") && ("Body" contains "c" || "Body" contains "d")`)); count != 2 {
		t.Errorf("two groups should be two actions, got %d", count)
	}
	var files = actionsIn(`const folder = selectFolder()
const all = getFolderContents(folder)
const some = filterFiles(all, 3) where "File Size" > 1 MB && ("Name" contains "a" || "Name" contains "b")`)
	if len(files) != 4 {
		t.Fatalf("expected 4 actions, got %d", len(files))
	}
	var taken = parameters(files[2])["WFContentItemInputParameter"].(map[string]any)["Value"].(map[string]any)
	if taken["OutputUUID"] != parameters(files[1])["UUID"] {
		t.Error("the first filter doesn't take in the folder's files")
	}

	for _, code := range []string{
		`findEmails() where ("Read" == false && "Date Received" isToday) || "Subject" contains "a"`,
		`findEmails() where "Read" == false && "Subject" contains "a" || "Subject" contains "b"`,
	} {
		if _, err := Compile(code, "x"); err == nil {
			t.Errorf("should be an error: %s", code)
		}
	}
}

// What comes back from an import has to build again.
func TestSplitFilterSurvivesAnImport(t *testing.T) {
	var result, err = Compile(`const mail = findEmails() where "Read" == false && ("Subject" contains "a" || "Subject" contains "b")`+"\nshow(\"{mail}\")", "x")
	if err != nil {
		t.Fatal(err)
	}
	var code, importError = Decompile(result, "x")
	if importError != nil || strings.Contains(code, "rawAction") || !strings.Contains(code, "filterEmails(") {
		t.Fatalf("%v\n%s", importError, code)
	}
	if _, err = Compile(code, "x"); err != nil {
		t.Fatalf("%v\n%s", err, code)
	}
}
