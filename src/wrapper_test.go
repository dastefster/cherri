// ===================================
// Cherri Library Wrapper Tests
// v0.0.9 BUILD 2026-10-25 06:40
// Runs upstream's Cherri test files through Compile() and checks errors come back instead of killing the process. Also round-trips Decompile().
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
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
