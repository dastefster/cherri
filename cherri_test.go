/*
 * Copyright (c) Cherri
 *
 * Modified for Cherri Shortcuts by Stefan Hottel. First changed on 2026-10-15, last changed on 2026-12-06.
 */

package main

import (
	"fmt"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/electrikmilk/args-parser"
)

var currentTest string

func TestCherri(_ *testing.T) {
	args.Args["no-ansi"] = ""
	args.Args["comments"] = ""
	var files, err = os.ReadDir("tests")
	if err != nil {
		fmt.Println(ansi("FAILED: unable to read tests directory", red))
		panic(err)
	}
	loadStandardActions()
	for _, file := range files {
		if !strings.Contains(file.Name(), ".cherri") || file.Name() == "decomp-expected.cherri" || file.Name() == "decomp-me.cherri" {
			continue
		}
		currentTest = fmt.Sprintf("tests/%s", file.Name())
		os.Args[1] = currentTest
		fmt.Println(ansi(currentTest, underline, bold))

		compile()

		fmt.Println(ansi("✅  PASSED", green, bold))
		fmt.Print("\n")

		resetParser()

		if signFailed {
			fmt.Println(ansi("Using remote service HubSign", cyan, bold))
			for i := 5; i > 0; i-- {
				fmt.Print(ansi(fmt.Sprintf("Respectfully waiting %d second(s) between tests...\r", i), cyan))
				time.Sleep(1 * time.Second)
			}
			fmt.Print("\n")
		}
	}
}

func TestCherriNoSign(t *testing.T) {
	args.Args["skip-sign"] = ""
	TestCherri(t)
}

func TestPackages(t *testing.T) {
	args.Args["no-ansi"] = ""

	if _, statErr := os.Stat("info.plist"); !os.IsNotExist(statErr) {
		var removeErr = os.Remove("info.plist")
		handle(removeErr)
	}

	if _, statErr := os.Stat("./packages"); !os.IsNotExist(statErr) {
		var removeDirErr = os.RemoveAll("./packages")
		handle(removeDirErr)
	}

	args.Args["init"] = "@electrikmilk/package-test"
	initPackage()
	delete(args.Args, "init")

	args.Args["install"] = "https://github.com/electrikmilk/package-example"
	input := []byte("y")
	r, w, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}

	_, err = w.Write(input)
	if err != nil {
		t.Error(err)
	}
	err = w.Close()
	if err != nil {
		panic(err)
	}

	// Restore stdin right after the test.
	defer func(v *os.File) { os.Stdin = v }(os.Stdin)
	os.Stdin = r

	addPackage()
	fmt.Println("You entered:", string(input))
	delete(args.Args, "install")

	listPackage()

	listPackages()

	args.Args["remove"] = "@electrikmilk/package-example"
	removePackage()
	delete(args.Args, "remove")
}

func TestDecomp(t *testing.T) {
	defer resetParser()

	fmt.Println("Decompiling...")
	args.Args["import"] = "tests/decomp-me.plist"
	decompile(importShortcut(args.Value("import")))

	fmt.Println("Comparing to expected...")
	var bytes, readErr = os.ReadFile("tests/decomp-expected.cherri")
	handle(readErr)

	if code.String() != string(bytes) {
		fmt.Println(ansi("Does not match expected!", red, bold))
		t.Fail()
		return
	}
	fmt.Print(ansi("✅  PASSED", green, bold) + "\n\n")
}

// TestRoundTrip decompiles compiler-generated plists to verify the full compile→decompile
// pipeline. The _unsigned.shortcut files are produced by TestCherriNoSign; individual
// sub-tests skip gracefully when the file is absent rather than failing.
//
// Run independently:
//
//	go test -run TestCherriNoSign && go test -run TestRoundTrip
func TestRoundTrip(t *testing.T) {
	args.Args["no-ansi"] = ""

	// Chosen because their plist structures are within the decompiler's action handlers.
	var candidates = []string{
		"tests/calc_unsigned.shortcut",
		"tests/numbers_unsigned.shortcut",
		"tests/repeats_unsigned.shortcut",
		"tests/conditionals_unsigned.shortcut",
		"tests/dictionary_unsigned.shortcut",
		"tests/variables_unsigned.shortcut",
	}

	for _, plistPath := range candidates {
		t.Run(plistPath, func(t *testing.T) {
			defer resetParser()

			if _, statErr := os.Stat(plistPath); os.IsNotExist(statErr) {
				t.Skipf("compile output absent — run TestCherriNoSign first: %s", plistPath)
			}

			// Direct decompiler output to /dev/null so no .cherri files land in
			// tests/, which would be picked up and compiled by TestCherriNoSign.
			args.Args["output"] = os.DevNull
			args.Args["import"] = plistPath
			decompile(importShortcut(args.Value("import")))
			delete(args.Args, "output")

			if code.Len() == 0 {
				t.Errorf("decompile of %s produced empty output", plistPath)
			}
		})
	}
}

func TestActionIdentifiers(t *testing.T) {
	args.Args["no-ansi"] = ""
	args.Args["skip-sign"] = ""
	loadStandardActions()

	currentTest = "tests/zz-action-identifiers.cherri"
	os.Args[1] = currentTest

	compile()

	var expected = []string{
		"is.workflow.actions.shortid",
		"is.workflow.actions.two.parts",
		"is.workflow.actions.text.match.getgroup",
		"notion.id.CreatePageIntent",
		"com.apple.facetime.facetime",
	}

	var actual []string
	for _, a := range shortcut.WFWorkflowActions {
		actual = append(actual, a.WFWorkflowActionIdentifier)
	}

	if len(actual) != len(expected) {
		t.Fatalf("Expected %d actions, got %d: %v", len(expected), len(actual), actual)
	}

	for i, ident := range expected {
		if actual[i] != ident {
			t.Errorf("Action %d: got %q, want %q", i, actual[i], ident)
		}
	}

	resetParser()
}

func TestCapitalizeEmptyString(t *testing.T) {
	if got := capitalize(""); got != "" {
		t.Fatalf("expected empty string, got %q", got)
	}
}

func TestDecompileTextPartsKeepsEmptyCustomSeparator(t *testing.T) {
	defer resetParser()
	var arguments = decompTextParts(&ShortcutAction{
		WFWorkflowActionParameters: map[string]any{
			"text":                  "items",
			"WFTextSeparator":       "Custom",
			"WFTextCustomSeparator": "",
		},
	})

	if len(arguments) != 2 || arguments[1] != `""` {
		t.Fatalf("expected empty custom separator argument, got %#v", arguments)
	}
}

// A plain dictionary parameter, like the device Tailscale's Ping keeps, has to survive into the rawAction untouched.
// Shortcuts' wrapped text values still go through the decompiler.
func TestRawParametersKeepPlainEntity(t *testing.T) {
	defer resetParser()
	var entity = map[string]any{
		"identifier": "3204945616648834",
		"title":      map[string]any{"key": "funnel-ingress-node"},
		"subtitle":   map[string]any{"key": "funnel-ingress-node"},
		"symbol":     map[string]any{"systemName": "server.rack"},
	}
	var processed = processRawParameters(map[string]any{
		"UUID":   "ignored",
		"device": entity,
		"text": map[string]any{
			"Value":               map[string]any{"string": "hello"},
			"WFSerializationType": "WFTextTokenString",
		},
	})

	var device, isMap = processed["device"].(map[string]any)
	if !isMap || device["identifier"] != "3204945616648834" {
		t.Fatalf("expected the entity to be kept as a plain map, got %#v", processed["device"])
	}
	if _, isWrapped := processed["text"].(map[string]any); isWrapped {
		t.Fatalf("expected the wrapped text value to be decompiled, got %#v", processed["text"])
	}
	if _, found := processed["UUID"]; found {
		t.Fatalf("expected UUID to be left out of the raw parameters")
	}
}

// The compiler writes a rawAction dictionary as a wrapped dictionary field value with nested items one level shallower
// than Shortcuts does. Importing a shortcut Cherri compiled itself crashed on that, and the entity came back as a string.
func TestRawParametersUnwrapCompiledDictionary(t *testing.T) {
	defer resetParser()
	var text = func(value string) map[string]any {
		return map[string]any{
			"Value":               map[string]any{"string": value},
			"WFSerializationType": "WFTextTokenString",
		}
	}
	var processed = processRawParameters(map[string]any{
		"device": map[string]any{
			"WFSerializationType": "WFDictionaryFieldValue",
			"Value": map[string]any{
				"WFDictionaryFieldValueItems": []any{
					map[string]any{"WFKey": text("identifier"), "WFValue": text("3204945616648834")},
					map[string]any{
						"WFItemType": 1,
						"WFKey":      text("title"),
						"WFValue": map[string]any{
							"WFSerializationType": "WFDictionaryFieldValue",
							"Value": map[string]any{
								"WFDictionaryFieldValueItems": []any{
									map[string]any{"WFKey": text("key"), "WFValue": text("funnel-ingress-node")},
								},
							},
						},
					},
				},
			},
		},
	})

	var device, isMap = processed["device"].(map[string]interface{})
	if !isMap || device["identifier"] != "3204945616648834" {
		t.Fatalf("expected the wrapped dictionary to come back as a map, got %#v", processed["device"])
	}
	var title, titleIsMap = device["title"].(map[string]interface{})
	if !titleIsMap || title["key"] != "funnel-ingress-node" {
		t.Fatalf("expected the nested dictionary to come back as a map, got %#v", device["title"])
	}
}

// Shortcuts only recognizes an app's entity (Tailscale Ping's device) when it is stored as a plain dictionary. Other
// dictionaries in a rawAction still become dictionary fields, because that is what Shortcuts' own actions store.
func TestRawActionKeepsEntityPlainForAppIntents(t *testing.T) {
	defer resetParser()
	var entity = func() map[string]any {
		return map[string]any{
			"identifier": "3204945616648834",
			"title":      map[string]any{"key": "funnel-ingress-node"},
		}
	}

	var appIntent = map[string]any{
		appIntentDescriptorKey: map[string]any{"BundleIdentifier": "io.tailscale.ipn.macsys"},
		"device":               entity(),
	}
	handleRawParams(appIntent)
	var device, isPlain = appIntent["device"].(map[string]any)
	if !isPlain || device["identifier"] != "3204945616648834" {
		t.Fatalf("expected the entity to stay a plain dictionary for an app intent, got %#v", appIntent["device"])
	}

	var builtIn = map[string]any{"WFItems": entity()}
	handleRawParams(builtIn)
	if _, stillPlain := builtIn["WFItems"].(map[string]any); stillPlain {
		t.Fatalf("expected a dictionary on a built-in action to become a dictionary field, got %#v", builtIn["WFItems"])
	}
}

func TestSanitizeIdentifierWhitespaceOnly(t *testing.T) {
	identifier := " "
	sanitizeIdentifier(&identifier)

	if identifier != "" {
		t.Fatalf("expected sanitized identifier to be empty, got %q", identifier)
	}
}

func compile() {
	defer func() {
		if recover() != nil {
			panicDebug(nil)
		}
	}()

	main()
}

func resetParser() {
	lines = []string{}
	chars = []rune{}
	char = -1
	idx = 0
	lineIdx = 0
	lineCharIdx = -1
	controlFlowGroups = map[int]controlFlowGroup{}
	groupingIdx = 0
	variables = map[string]varValue{}
	iconColor = -1263359489
	iconGlyph = 61440
	clientVersion = "900"
	iosVersion = 27.0
	questions = map[string]*question{}
	hasShortcutInputVariables = false
	tabLevel = 0
	definedWorkflowTypes = []string{}
	inputs = []string{}
	outputs = []string{}
	noInput = map[string]any{}
	tokens = []token{}
	included = []string{}
	includes = []include{}
	workflowName = ""
	menus = map[string][]varValue{}
	uuids = map[string]string{}
	functions = map[string]*function{}
	shortcut = Shortcut{}
	actionIndex = 0
	code.Reset()
	varUUIDs = nil
	constUUIDs = nil
	identifierMap = nil
	currentVariableValue = ""
	decompilingText = false
	decompilingDictionary = false
	macDefinition = false
	setMacDefinition = false
	appIds = nil
	pasteables = nil
	usedEnums = nil
	usingFunctions = false
	currentCategory = ""
	repeatItemIndex = 1
	repeatIndexDepth = 1
}
