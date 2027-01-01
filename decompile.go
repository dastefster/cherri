/*
 * Copyright (c) Cherri
 *
 * Modified for Cherri Shortcuts by Stefan Hottel. First changed on 2026-10-14, last changed on 2027-01-01.
 */

package main

import (
	"encoding/json"
	"fmt"
	"maps"
	"os"
	"reflect"
	"regexp"
	"slices"
	"sort"
	"strconv"
	"strings"

	"github.com/electrikmilk/args-parser"
	"howett.net/plist"
)

const (
	UUID          = "UUID"
	ShortcutInput = "ShortcutInput"
	Ask           = "Ask"
)

var code strings.Builder
var specialCharsRegex *regexp.Regexp

// controlFlowNames maps a control flow GroupingIdentifier to the constant name its result is referenced by.
var controlFlowNames map[string]string

func decompile(b []byte) {
	var _, marshalIndexedErr = plist.Unmarshal(b, &shortcut)
	handle(marshalIndexedErr)

	variables = make(map[string]varValue)
	uuids = make(map[string]string)
	varOutputNames = make(map[string]string)
	varInputCounts = make(map[string]int)
	includeSources = make(map[string]string)
	includesWritten = make(map[string]bool)
	controlFlowNames = make(map[string]string)

	basename = strings.ReplaceAll(basename, " ", "_")
	outputPath = getOutputPath(basename + ".cherri")
	if args.Using("no-ansi") {
		filePath = basename + ".cherri"
	} else {
		filePath = outputPath
	}

	loadBasicStandardActions()
	resetParse()
	firstChar()

	mapVariables()
	mapSplitActions()
	mapIdentifiers()
	mapControlFlowOutputs()

	defineName()
	decompileIcon()
	decompileTriggers()
	declareAppendedVariables()

	decompileActions()

	if args.Using("debug") {
		printDecompDebug()
	}

	var writeErr = os.WriteFile(outputPath, []byte(code.String()), 0600)
	handle(writeErr)
}

// declareAppendedVariables writes `@name: array` for every variable the Shortcut uses Add to Variable on. Without it
// `+=` on that name reads as arithmetic or joined text when the code is compiled again.
func declareAppendedVariables() {
	var declared = make(map[string]bool)
	for _, action := range shortcut.WFWorkflowActions {
		if action.WFWorkflowActionIdentifier != AppendVariableIdentifier {
			continue
		}
		var name, hasName = action.WFWorkflowActionParameters["WFVariableName"].(string)
		if !hasName {
			continue
		}
		sanitizeIdentifier(&name)
		if name == "" || declared[name] {
			continue
		}
		declared[name] = true
		newCodeLine(fmt.Sprintf("@%s: array\n", name))
	}
}

// mapIdentifiers creates a map of variable identifiers and UUIDs that are assigned throughout the Shortcut.
func mapIdentifiers() {
	for _, action := range shortcut.WFWorkflowActions {
		currentAction.identifier = action.WFWorkflowActionIdentifier
		var params = action.WFWorkflowActionParameters
		if action.WFWorkflowActionIdentifier == SetVariableIdentifier || action.WFWorkflowActionIdentifier == AppendVariableIdentifier {
			continue
		}

		if params["UUID"] != nil && params["CustomOutputName"] != nil {
			mapUUID(params["UUID"].(string), params["CustomOutputName"].(string))
		}

		checkParamIdentifiers(params)
	}
}

// mapControlFlowOutputs records which control flow groups have their result referenced later, keyed by the
// group's GroupingIdentifier. Positional matching drifts out of step as soon as one group is unnamed.
func mapControlFlowOutputs() {
	for _, action := range shortcut.WFWorkflowActions {
		switch action.WFWorkflowActionIdentifier {
		case "is.workflow.actions.conditional", "is.workflow.actions.choosefrommenu", "is.workflow.actions.repeat.count", "is.workflow.actions.repeat.each":
			var params = action.WFWorkflowActionParameters
			var mode, modeOK = params["WFControlFlowMode"].(uint64)
			if !modeOK || mode != endStatement {
				continue
			}

			var endingUUID, uuidOK = params["UUID"].(string)
			var grouping, groupingOK = params["GroupingIdentifier"].(string)
			if !uuidOK || !groupingOK || uuids[endingUUID] == "" {
				continue
			}
			controlFlowNames[grouping] = uuids[endingUUID]
		}
	}
}

// Map out variables in the Shortcut and their UUIDs for later checks.
func mapVariables() {
	for _, action := range shortcut.WFWorkflowActions {
		currentAction.identifier = action.WFWorkflowActionIdentifier
		var params = action.WFWorkflowActionParameters
		if action.WFWorkflowActionIdentifier == SetVariableIdentifier || action.WFWorkflowActionIdentifier == AppendVariableIdentifier {
			var varName, hasVarName = params["WFVariableName"].(string)
			// A variable action with no name has nothing to map, and Shortcuts treats it as a no-op.
			if !hasVarName {
				continue
			}
			sanitizeIdentifier(&varName)
			if _, found := variables[varName]; !found {
				variables[varName] = varValue{}
			}

			if action.WFWorkflowActionParameters["WFInput"] != nil {
				var wfInput WFInput
				mapToStruct(action.WFWorkflowActionParameters["WFInput"], &wfInput)
				if wfInput.Value.OutputUUID != "" {
					varInputCounts[wfInput.Value.OutputUUID]++
					if wfInput.Value.OutputName != "" {
						varOutputNames[wfInput.Value.OutputUUID] = wfInput.Value.OutputName
					}
				}
				if _, found := uuids[wfInput.Value.OutputUUID]; !found {
					varUUIDs = append(varUUIDs, wfInput.Value.OutputUUID)
				}
			}
		}
	}
}

func peekActions(peek int) ShortcutAction {
	return shortcut.WFWorkflowActions[actionIndex+peek]
}

// insertCodeComment creates a comment in the decompiled code.
func insertCodeComment(comment string) {
	newCodeLine(fmt.Sprintf("// %s\n", comment))
}

func checkParamIdentifiers(params map[string]interface{}) {
	for _, value := range params {
		if value == nil || reflect.TypeOf(value).Kind() != reflect.Map {
			continue
		}

		var paramValues = value.(map[string]interface{})
		checkParamValueAttachments(paramValues)

		// Variables compared against in a content filter sit a few levels down.
		if _, rows, ok := filterTable(paramValues); ok {
			for _, row := range rows {
				if template, isMap := row.(map[string]interface{}); isMap {
					if values, isMap := template["Values"].(map[string]interface{}); isMap {
						checkParamIdentifiers(values)
					}
				}
			}
		}

		if _, found := paramValues["Variable"]; found {
			var paramVariable = paramValues["Variable"].(map[string]interface{})
			checkParamValueAttachments(paramVariable)
		}

		if _, found := paramValues["WFConditions"]; found {
			var wfConditions = paramValues["WFConditions"].(map[string]interface{})
			var value = wfConditions["Value"].(map[string]interface{})
			if value["WFActionParameterFilterTemplates"] != nil {
				for _, filtertemplate := range value["WFActionParameterFilterTemplates"].([]interface{}) {
					var paramFilterTemplate = filtertemplate.(map[string]interface{})
					checkParamIdentifiers(paramFilterTemplate["WFInput"].(map[string]interface{}))
				}
			}
		}
	}
}

// checkParamValueAttachments checks for attachments on values to map them.
func checkParamValueAttachments(param map[string]interface{}) {
	if param["Value"] == nil || reflect.TypeOf(param["Value"]).Kind() != reflect.Map {
		return
	}

	var paramValue = param["Value"].(map[string]interface{})

	var inputValue Value
	mapToStruct(paramValue, &inputValue)
	mapValueReference(inputValue)
	checkConstantUUID(inputValue)

	if inputValue.AttachmentsByRange != nil {
		mapAttachmentIdentifiers(inputValue.AttachmentsByRange)
	}
	if inputValue.WFDictionaryFieldValueItems != nil {
		mapDictionaryValueIdentifiers(inputValue.WFDictionaryFieldValueItems)
	}
}

func mapDictionaryValueIdentifiers(items []WFDictionaryFieldValueItem) {
	for _, item := range items {
		if item.WFValue == nil || reflect.TypeOf(item.WFValue).Kind() != reflect.Map {
			continue
		}
		var wfValue = item.WFValue.(map[string]interface{})
		if wfValue["Value"] == nil {
			continue
		}

		checkParamValueAttachments(wfValue)

		var valueKind = reflect.TypeOf(wfValue["Value"]).Kind()
		if valueKind == reflect.Map {
			var valueTwo = wfValue["Value"].(map[string]interface{})
			if valueTwo != nil && valueTwo["Value"] != nil && reflect.TypeOf(valueTwo["Value"]).Kind() == reflect.Map {
				var itemsValue = valueTwo["Value"].(map[string]interface{})
				// A dictionary field set to a variable holds an attachment here instead of items.
				if itemsValue["WFDictionaryFieldValueItems"] == nil {
					continue
				}

				var dictionaryItems []WFDictionaryFieldValueItem
				mapToStruct(itemsValue["WFDictionaryFieldValueItems"], &dictionaryItems)
				mapDictionaryValueIdentifiers(dictionaryItems)
			}
		} else if valueKind == reflect.Slice {
			var dictionaryItems = mapDictionaryItems(wfValue["Value"].([]interface{}))
			mapDictionaryValueIdentifiers(dictionaryItems)
		}
	}
}

func mapDictionaryItems(items []interface{}) (dictionaryItems []WFDictionaryFieldValueItem) {
	for _, value := range items {
		if reflect.TypeOf(value).Kind() != reflect.Map {
			continue
		}

		var dictionaryItem WFDictionaryFieldValueItem
		mapToStruct(value, &dictionaryItem)
		dictionaryItems = append(dictionaryItems, dictionaryItem)
	}
	return
}

// mapAttachmentIdentifiers maps the UUID and output name of an attachment value.
func mapAttachmentIdentifiers(attachments map[string]Value) {
	for _, attachmentValue := range attachments {
		mapValueReference(attachmentValue)
		checkConstantUUID(attachmentValue)
	}
}

func checkConstantUUID(value Value) {
	if value.OutputUUID != "" && value.Type == "ActionOutput" {
		constUUIDs = append(constUUIDs, value.OutputUUID)
	}
}

func mapValueReference(value Value) {
	if value.OutputName == "" || value.OutputUUID == "" {
		return
	}
	mapUUID(value.OutputUUID, value.OutputName)
}

func mapUUID(uuid string, varName string) {
	var outputName string
	if _, found := uuids[uuid]; !found {
		outputName = varName
		sanitizeIdentifier(&outputName)
		uuids[uuid] = checkDuplicateOutputName(outputName)
	}
}

// sanitizeIdentifier strips special characters and replaces dashes with underscores.
func sanitizeIdentifier(identifier *string) {
	if specialCharsRegex == nil {
		specialCharsRegex = regexp.MustCompile("[^a-zA-Z0-9_]+")
	}
	if strings.Contains(*identifier, " ") {
		var words = strings.Split(strings.TrimSpace(*identifier), " ")
		for i, word := range words {
			words[i] = capitalize(word)
		}
		*identifier = strings.Join(words, "")
	}

	*identifier = specialCharsRegex.ReplaceAllString(*identifier, "")
	*identifier = strings.ReplaceAll(*identifier, "-", "_")
}

type actionValue struct {
	identifier string
	definition *actionDefinition
}

var identifierMap map[string][]actionValue

// mapSplitActions creates a map of actions that have been split into a few actions to reduce the number of arguments.
func mapSplitActions() {
	if identifierMap == nil {
		identifierMap = make(map[string][]actionValue)
	}
	for identifier, action := range actions {
		var ident = action.identifier
		if action.identifier == "" {
			ident = identifier
		}
		// Actions written with a full identifier (Writing Tools' Summarize Text and Summarize Key Points) share it, but not a short name,
		// so keyed by the short name each one sat alone, the group was dropped, and the importer took whichever the map reached first.
		if action.overrideIdentifier != "" {
			ident = action.overrideIdentifier
		}

		ident = strings.ToLower(ident)

		var splitActionValue = actionValue{
			identifier: identifier,
			definition: action,
		}
		if identifierMap[ident] != nil && slices.Contains(identifierMap[ident], splitActionValue) {
			continue
		}

		identifierMap[ident] = append(identifierMap[ident], splitActionValue)
	}
	for identifier, actions := range identifierMap {
		if len(actions) < 2 {
			delete(identifierMap, identifier)
			continue
		}
		sort.Slice(actions, func(i, j int) bool {
			return actions[i].identifier < actions[j].identifier
		})
		identifierMap[identifier] = actions
	}
}

// newCodeLine writes s on a new line in the code.
func newCodeLine(s string) {
	if tabLevel > 0 {
		for i := 0; i < tabLevel; i++ {
			code.WriteRune('\t')
		}
	}
	code.WriteString(s)
}

// defineName writes the name of the imported Shortcut to code as a name definition if the basename contains a space.
func defineName() {
	if strings.Contains(basename, " ") {
		newCodeLine(fmt.Sprintf("#define name %s\n", basename))
	}
}

func decompileIcon() {
	var icon = shortcut.WFWorkflowIcon
	var hasIcon = icon.WFWorkflowIconStartColor != iconColor || icon.WFWorkflowIconGlyphNumber != iconGlyph

	if icon.WFWorkflowIconStartColor != iconColor {
		defineColors(icon, colors)
		defineColors(icon, altColors)
	}

	if icon.WFWorkflowIconGlyphNumber != iconGlyph {
		for name, i := range glyphs {
			if icon.WFWorkflowIconGlyphNumber != int64(i) {
				continue
			}

			newCodeLine(fmt.Sprintf("#define glyph %s\n", name))
		}
	}

	if hasIcon {
		newCodeLine("\n")
	}
}

func defineColors(icon ShortcutIcon, colors map[string]int) {
	for name, i := range colors {
		if icon.WFWorkflowIconStartColor != i {
			continue
		}

		newCodeLine(fmt.Sprintf("#define color %s\n", name))
	}
}

var currentVariableValue string

func decompileActions() {
	for index, action := range shortcut.WFWorkflowActions {
		// The position itself rather than a running count: a case that continues would leave peekActions behind.
		actionIndex = index
		switch action.WFWorkflowActionIdentifier {
		case "is.workflow.actions.comment":
			decompComment(&action)
		case "is.workflow.actions.gettext":
			decompTextValue(&action)
		case "is.workflow.actions.number":
			var nonLiteral = decompNumberValue(&action)
			if nonLiteral {
				decompAction(&action)
			}
		case "is.workflow.actions.dictionary":
			decompDictionary(&action)
		case "is.workflow.actions.math":
			if action.WFWorkflowActionParameters["WFMathOperation"] == "…" {
				decompAction(&action)
				continue
			}
			decompBasicExpression(&action)
		case "is.workflow.actions.calculateexpression":
			decompExpression(&action)
		case SetVariableIdentifier, AppendVariableIdentifier:
			decompVariable(&action)
		case "is.workflow.actions.conditional":
			decompConditional(&action)
		case "is.workflow.actions.repeat.count":
			decompRepeat(&action)
		case "is.workflow.actions.repeat.each":
			decompFor(&action)
		case "is.workflow.actions.choosefrommenu":
			decompMenu(&action)
		case "is.workflow.actions.getvalueforkey":
			var dictionaryKey = action.WFWorkflowActionParameters["WFDictionaryKey"]
			// Only a variable can hold @d['key']. A constant of it doesn't compile, so anything else keeps the action.
			if uuid, hasUUID := action.WFWorkflowActionParameters[UUID].(string); dictionaryKey != nil && hasUUID &&
				!slices.Contains(constUUIDs, uuid) && slices.Contains(varUUIDs, uuid) && readsOutputNext(uuid) {
				decompDictionaryGetValue(&action)
				continue
			}
			fallthrough
		default:
			decompAction(&action)
		}
	}
}

var varUUIDs []string
var constUUIDs []string

// varOutputNames is what the Shortcuts app called an action's output, keyed by the action's UUID, and
// varInputCounts is how many Set Variable actions read that output. Both come from the Set Variable inputs.
var varOutputNames map[string]string
var varInputCounts map[string]int

// readsOutputNext reports whether the very next action is the only Set Variable that reads this action's output.
// Only then can the action be written as the variable's value (@name = action()). Otherwise the code would be held
// while other actions run, and overwritten before the variable ever used it.
func readsOutputNext(uuid string) bool {
	if varInputCounts[uuid] != 1 || actionIndex+1 >= len(shortcut.WFWorkflowActions) {
		return false
	}

	var next = peekActions(1)
	if next.WFWorkflowActionIdentifier != SetVariableIdentifier && next.WFWorkflowActionIdentifier != AppendVariableIdentifier {
		return false
	}
	if next.WFWorkflowActionParameters["WFInput"] == nil {
		return false
	}

	var wfInput WFInput
	mapToStruct(next.WFWorkflowActionParameters["WFInput"], &wfInput)

	// With a property or type picked on it (Name of File), the variable holds that and not the action's whole output.
	return wfInput.Value.OutputUUID == uuid && len(wfInput.Value.Aggrandizements) == 0
}

// nameVariableInput gives an output that a Set Variable reads a constant of its own, so the Set Variable can refer
// to it by name. The Shortcuts app doesn't name most outputs, and the decompiler only knew names it had already seen.
func nameVariableInput(uuid string) {
	varUUIDs = slices.DeleteFunc(varUUIDs, func(u string) bool { return u == uuid })

	var name = varOutputNames[uuid]
	if name == "" {
		name = "Output"
	}
	mapUUID(uuid, name)
}

// checkConstantLiteral determines if action should be written out on a new line as a constant and clear the current variable value.
func checkConstantLiteral(action *ShortcutAction) {
	if _, found := action.WFWorkflowActionParameters[UUID]; !found {
		return
	}
	var actionUUID = action.WFWorkflowActionParameters[UUID].(string)
	if slices.Contains(varUUIDs, actionUUID) && !slices.Contains(constUUIDs, actionUUID) {
		if readsOutputNext(actionUUID) {
			return
		}
		nameVariableInput(actionUUID)
	}
	if outputName, found := uuids[actionUUID]; found {
		newCodeLine(fmt.Sprintf("const %s = ", outputName))
		code.WriteString(currentVariableValue)
		code.WriteRune('\n')
		currentVariableValue = ""
	}
}

func makeConstantLiteral(action *ShortcutAction) {
	if _, found := action.WFWorkflowActionParameters[UUID]; !found {
		return
	}
	var actionUUID = action.WFWorkflowActionParameters[UUID].(string)
	if outputName, found := uuids[actionUUID]; found {
		newCodeLine(fmt.Sprintf("const %s = ", outputName))
		code.WriteString(currentVariableValue)
		code.WriteRune('\n')
		currentVariableValue = ""
	}
}

func decompComment(action *ShortcutAction) {
	// A Comment action left empty has no text key at all, so a missing key must read as empty text, not panic.
	commentText, _ := action.WFWorkflowActionParameters["WFCommentActionText"].(string)
	if isPickNote(commentText) {
		return
	}
	if args.Using("comments") {
		// A '//' comment is code-only and never reaches the compiled Shortcut, so the comment action has to be written as
		// comment() to survive a round trip. Quotes need escaping inside a raw string, and line breaks are kept as they are.
		newCodeLine(fmt.Sprintf("comment('%s')\n", strings.ReplaceAll(commentText, "'", "\\'")))
		return
	}

	if strings.Contains(commentText, "\n") {
		newCodeLine("/*\n")
		for _, line := range strings.Split(commentText, "\n") {
			newCodeLine(fmt.Sprintln(line))
		}
		newCodeLine("*/\n")
	} else {
		newCodeLine(fmt.Sprintf("// %s\n\n", commentText))
	}
}

var decompilingText = false

func decompTextValue(action *ShortcutAction) {
	decompilingText = true
	currentVariableValue = fmt.Sprintf("\"%s\"", decompTextContents(action.WFWorkflowActionParameters["WFTextActionText"]))
	if text, isPlain := action.WFWorkflowActionParameters["WFTextActionText"].(string); isPlain && collectInlineVarRegex.MatchString(text) {
		currentVariableValue = rawString(text)
	}
	if (endsBranch() && !hasNamedOutput(action)) || isUnreadOutput(action) {
		// The last action of a branch is that branch's result, even though nothing reads it by name. Dropping it
		// as an unused literal would leave the branch (and the If/Menu result) empty. The last action of a shortcut
		// is the shortcut's result the same way, and text dropped anywhere else ended up in the next variable.
		newCodeLine(fmt.Sprintf("text(%s)\n", currentVariableValue))
		currentVariableValue = ""
	} else {
		checkConstantLiteral(action)
	}
	decompilingText = false
}

// isUnreadOutput reports whether nothing later in the shortcut reads this action's output.
func isUnreadOutput(action *ShortcutAction) bool {
	var actionUUID, found = action.WFWorkflowActionParameters[UUID].(string)
	if !found {
		return true
	}

	return !hasNamedOutput(action) && !slices.Contains(varUUIDs, actionUUID)
}

// keepUnreadOutput writes a number, dictionary or calculation nothing reads as a constant, so it isn't dropped and
// doesn't end up in the next variable.
func keepUnreadOutput(action *ShortcutAction) bool {
	if !isUnreadOutput(action) {
		return false
	}
	if currentVariableValue != "" && currentVariableValue != "nil" {
		var uuid = fmt.Sprintf("unread-%d", actionIndex)
		mapUUID(uuid, "Output")
		newCodeLine(fmt.Sprintf("const %s = %s\n", uuids[uuid], currentVariableValue))
	}
	currentVariableValue = ""

	return true
}

// endsBranch reports whether the current action is the last one before a control flow part or end.
func endsBranch() bool {
	if actionIndex+1 >= len(shortcut.WFWorkflowActions) {
		return false
	}

	var next = peekActions(1)
	switch actionIdentifierEnd(next.WFWorkflowActionIdentifier) {
	case "conditional", "repeat.each", "repeat.count", "choosefrommenu":
		var mode, _ = next.WFWorkflowActionParameters["WFControlFlowMode"].(uint64)
		return mode == endStatement || mode == statementPart
	}

	return false
}

func hasNamedOutput(action *ShortcutAction) bool {
	var actionUUID, found = action.WFWorkflowActionParameters[UUID].(string)
	if !found {
		return false
	}
	var _, named = uuids[actionUUID]

	return named
}

// decompTextContents returns the text of a Text action escaped for a double-quoted string, escaping it exactly once.
// decompValue already escapes plain strings and strings with variables in them, so escaping its result again turned
// every quote into \\" and made the code unparseable. Trimming quotes off the ends would also eat quotes that belong
// to the text, so plain strings are escaped directly instead.
func decompTextContents(value any) string {
	switch text := value.(type) {
	case nil:
		return ""
	case string:
		return escapeString(text)
	case map[string]interface{}:
		var contents = decompValue(text)
		var token = text
		if inner, ok := text["Value"].(map[string]interface{}); ok {
			token = inner
		}
		// A token string with nothing in it to look up comes back as the bare string, still unescaped.
		if token["attachmentsByRange"] == nil && token["Aggrandizements"] == nil {
			return escapeString(contents)
		}

		return contents
	}

	return escapeString(strings.Trim(decompValue(value), "\""))
}

func decompNumberValue(action *ShortcutAction) (nonLiteral bool) {
	var value = action.WFWorkflowActionParameters["WFNumberActionNumber"]
	// A Number action nobody typed anything into has no value key at all, which reads the same as an empty one.
	if value == nil {
		value = ""
	}
	if reflect.TypeOf(value).Kind() == reflect.Map {
		var mapValue = value.(map[string]interface{})
		var Value = mapValue["Value"].(map[string]interface{})
		value = decompValue(value)

		match, _ := regexp.MatchString("[0-9.]", value.(string))
		if !match {
			nonLiteral = true
			return
		}

		if Value["Type"] == "ActionOutput" {
			currentVariableValue = value.(string)
		}
		return
	}

	var number any
	var convErr error
	if reflect.TypeOf(value).Kind() == reflect.String {
		if strings.Contains(value.(string), ".") {
			number, convErr = strconv.ParseFloat(value.(string), 64)
		} else if strings.Contains(value.(string), ",") {
			number, convErr = strconv.ParseFloat(strings.Replace(value.(string), ",", ".", 1), 64)
		} else if value != "" {
			number, convErr = strconv.Atoi(value.(string))
		}
		handle(convErr)
	} else {
		switch v := value.(type) {
		case uint64:
			number = int(v)
		case int64: // Negative.
			number = int(v)
		case float64:
			number = v
		}
	}

	currentVariableValue = decompValue(number)
	if !keepUnreadOutput(action) {
		checkConstantLiteral(action)
	}

	return
}

func decompBasicExpression(action *ShortcutAction) {
	var input = action.WFWorkflowActionParameters["WFInput"]
	var operand = action.WFWorkflowActionParameters["WFMathOperand"]
	var operation = "+"
	if action.WFWorkflowActionParameters["WFMathOperation"] != nil {
		switch action.WFWorkflowActionParameters["WFMathOperation"] {
		case "×":
			operation = "*"
		case "÷":
			operation = "/"
		default:
			operation = action.WFWorkflowActionParameters["WFMathOperation"].(string)
		}
	}
	var expression = strings.Trim(decompValue(input), "\"") + " " + strings.Trim(operation, "\"") + " " + strings.Trim(decompValue(operand), "\"")
	var varRegex = regexp.MustCompile(`{(.*?)}`)
	currentVariableValue = varRegex.ReplaceAllString(expression, "$1")

	if !keepUnreadOutput(action) {
		checkConstantLiteral(action)
	}
}

func decompExpression(action *ShortcutAction) {
	var raw = action.WFWorkflowActionParameters["Input"]
	var expression string
	if s, ok := raw.(string); ok {
		expression = s
	} else {
		// An expression box left empty has no Input key, so only a real value object has anything to read.
		if wrapped, isMap := raw.(map[string]interface{}); isMap {
			expression = strings.Trim(decompValue(wrapped["Value"]), "\"")
		}
	}
	var varRegex = regexp.MustCompile(`{(.*?)}`)
	currentVariableValue = varRegex.ReplaceAllString(expression, "$1")

	if !keepUnreadOutput(action) {
		checkConstantLiteral(action)
	}
}

func decompVariable(action *ShortcutAction) {
	var variableName, hasVariableName = action.WFWorkflowActionParameters["WFVariableName"].(string)
	if !hasVariableName {
		return
	}
	if variableName == "_" && isDiscardedLoopVariable(action) {
		return
	}
	sanitizeIdentifier(&variableName)
	newCodeLine(fmt.Sprintf("@%s", variableName))

	if currentVariableValue != "" {
		code.WriteRune(' ')
		if action.WFWorkflowActionIdentifier == AppendVariableIdentifier {
			code.WriteString("+= ")
		} else {
			code.WriteString("= ")
		}

		code.WriteString(currentVariableValue)
	} else {
		var decompInput = decompValue(action.WFWorkflowActionParameters["WFInput"])
		if decompInput != "" {
			var operator = "="
			if action.WFWorkflowActionIdentifier == AppendVariableIdentifier {
				operator = "+="
			}
			code.WriteString(fmt.Sprintf(" %s %s", operator, decompInput))
		}
	}

	currentVariableValue = ""
	code.WriteRune('\n')
}

// blockMode returns the control flow mode of an action that is part of an If, Repeat or Menu block.
func blockMode(action ShortcutAction) (uint64, bool) {
	switch actionIdentifierEnd(action.WFWorkflowActionIdentifier) {
	case "conditional", "repeat.each", "repeat.count", "choosefrommenu":
		var mode, ok = action.WFWorkflowActionParameters["WFControlFlowMode"].(uint64)
		return mode, ok
	}
	return 0, false
}

// isDiscardedLoopVariable reports whether this is the Set Variable an earlier compiler wrote for `for _` or `repeat _`:
// named `_`, first in the loop, and set to the loop's own Repeat Item or Repeat Index.
func isDiscardedLoopVariable(action *ShortcutAction) bool {
	if actionIndex == 0 {
		return false
	}
	var previous = peekActions(-1)
	var identifier = actionIdentifierEnd(previous.WFWorkflowActionIdentifier)
	var mode, inBlock = blockMode(previous)
	if !inBlock || mode != startStatement || (identifier != "repeat.each" && identifier != "repeat.count") {
		return false
	}
	var input, _ = action.WFWorkflowActionParameters["WFInput"].(map[string]any)
	var value, _ = input["Value"].(map[string]any)
	var name, _ = value["VariableName"].(string)
	return strings.HasPrefix(name, "Repeat Item") || strings.HasPrefix(name, "Repeat Index")
}

// followsBlockEnd reports whether only Nothing actions separate this action from the end of a block.
func followsBlockEnd() bool {
	for back := 1; back <= actionIndex; back++ {
		var previous = peekActions(-back)
		if actionIdentifierEnd(previous.WFWorkflowActionIdentifier) == "nothing" {
			continue
		}
		var mode, inBlock = blockMode(previous)
		return inBlock && mode == endStatement
	}
	return false
}

func decompDictionaryGetValue(action *ShortcutAction) {
	var dictionaryValueRef strings.Builder
	dictionaryValueRef.WriteString(decompValue(action.WFWorkflowActionParameters["WFInput"]))

	if action.WFWorkflowActionParameters["WFDictionaryKey"] != nil {
		dictionaryValueRef.WriteRune('[')
		if reflect.TypeOf(action.WFWorkflowActionParameters["WFDictionaryKey"]).Kind() == reflect.String {
			dictionaryValueRef.WriteRune('\'')
			dictionaryValueRef.WriteString(action.WFWorkflowActionParameters["WFDictionaryKey"].(string))
			dictionaryValueRef.WriteRune('\'')
		} else {
			dictionaryValueRef.WriteString(decompValue(action.WFWorkflowActionParameters["WFDictionaryKey"]))
		}
		dictionaryValueRef.WriteRune(']')
		currentVariableValue = dictionaryValueRef.String()
		checkConstantLiteral(action)
	}
}

func checkControlFlowOutput(action *ShortcutAction) bool {
	switch action.WFWorkflowActionIdentifier {
	case "is.workflow.actions.conditional":
		fallthrough
	case "is.workflow.actions.choosefrommenu":
		fallthrough
	case "is.workflow.actions.repeat.count":
		fallthrough
	case "is.workflow.actions.repeat.each":
		if action.WFWorkflowActionParameters["WFControlFlowMode"].(uint64) == startStatement {
			var grouping, _ = action.WFWorkflowActionParameters["GroupingIdentifier"].(string)
			if name := controlFlowNames[grouping]; name != "" {
				newCodeLine(fmt.Sprintf("const %s = ", name))
				return true
			}
		}
	}
	return false
}

func beginStatement(t tokenType, action *ShortcutAction) {
	if tabLevel == 0 {
		newCodeLine("\n")
	}

	var statementKeyword = fmt.Sprintf("%s ", strings.TrimSpace(string(t)))
	if checkControlFlowOutput(action) {
		code.WriteString(statementKeyword)
	} else {
		newCodeLine(statementKeyword)
	}
}

func decompMenu(action *ShortcutAction) {
	if len(menus) == 0 {
		menus = make(map[string][]varValue)
	}
	var controlFlowMode = action.WFWorkflowActionParameters["WFControlFlowMode"].(uint64)
	var groupingUUID = action.WFWorkflowActionParameters["GroupingIdentifier"].(string)
	switch controlFlowMode {
	case startStatement:
		beginStatement(Menu, action)

		menus[groupingUUID] = []varValue{}
		// Menus saved by newer Shortcuts have no WFMenuItems list on the start action; each part then carries its own title.
		var items, _ = action.WFWorkflowActionParameters["WFMenuItems"].([]interface{})
		for _, item := range items {
			menus[groupingUUID] = append(menus[groupingUUID], varValue{value: item})
		}
		code.WriteString(decompValue(action.WFWorkflowActionParameters["WFMenuPrompt"]))
		code.WriteString(" {\n")
		tabLevel++
	case statementPart:
		tabLevel--
		newCodeLine("item ")
		if _, found := action.WFWorkflowActionParameters["WFMenuItemAttributedTitle"]; found {
			code.WriteString(decompValue(action.WFWorkflowActionParameters["WFMenuItemAttributedTitle"]))
		} else if len(menus[groupingUUID]) > 0 {
			var menuItem = menus[groupingUUID][0]
			code.WriteString(decompValue(menuItem.value))
			var menu = menus[groupingUUID]
			menus[groupingUUID] = append(menu[:0], menu[1:]...)
		} else if title, found := action.WFWorkflowActionParameters["WFMenuItemTitle"]; found {
			code.WriteString(decompValue(title))
		}
		code.WriteString(":\n")
		tabLevel++
	case endStatement:
		tabLevel--
		newCodeLine("}\n")
	}
}

// decompVariableReference names a Type "Variable" reference. Repeat Index and Repeat Item are built-in magic
// variables that Cherri exposes as globals, so they take no @ prefix and are not user-defined variables.
func decompVariableReference(name string) string {
	switch name {
	case "Repeat Index":
		return "RepeatIndex"
	case "Repeat Item":
		return "RepeatItem"
	}

	// A nested loop's variables are numbered by depth: "Repeat Item 2", "Repeat Index 3".
	for _, kind := range []string{"Repeat Item ", "Repeat Index "} {
		if depthText, numbered := strings.CutPrefix(name, kind); numbered {
			if depth, convErr := strconv.Atoi(depthText); convErr == nil && depth >= 2 && depth <= maxRepeatNesting {
				return strings.ReplaceAll(kind, " ", "") + depthText
			}
		}
	}

	sanitizeIdentifier(&name)
	return "@" + name
}

func decompRepeat(action *ShortcutAction) {
	var controlFlowMode = action.WFWorkflowActionParameters["WFControlFlowMode"].(uint64)
	switch controlFlowMode {
	case startStatement:
		beginStatement(Repeat, action)

		code.WriteString("_ for ")

		code.WriteString(decompValue(action.WFWorkflowActionParameters["WFRepeatCount"]))

		code.WriteString(" {\n")
		tabLevel++
	case endStatement:
		tabLevel--
		newCodeLine("}\n")
	}
}

func decompFor(action *ShortcutAction) {
	var controlFlowMode = action.WFWorkflowActionParameters["WFControlFlowMode"].(uint64)
	switch controlFlowMode {
	case startStatement:
		beginStatement(RepeatWithEach, action)

		code.WriteString("_ in ")

		code.WriteString(decompValue(action.WFWorkflowActionParameters["WFInput"]))

		code.WriteString(" {\n")
		tabLevel++
	case endStatement:
		tabLevel--
		newCodeLine("}\n")
	}
}

func decompConditional(action *ShortcutAction) {
	var controlFlowMode = action.WFWorkflowActionParameters["WFControlFlowMode"].(uint64)
	switch controlFlowMode {
	case startStatement:
		beginStatement(If, action)
		decompConditions(action)

		code.WriteString(" {\n")
		tabLevel++
	case statementPart:
		tabLevel--
		// Otherwise If is the same middle part as Otherwise, except that it carries a comparison of its own.
		if action.WFWorkflowActionParameters["WFConditions"] != nil || action.WFWorkflowActionParameters["WFCondition"] != nil {
			newCodeLine("} else if ")
			decompConditions(action)
			code.WriteString(" {\n")
		} else {
			newCodeLine("} else {\n")
		}
		tabLevel++
	case endStatement:
		tabLevel--
		newCodeLine("}\n")
	}
}

// decompConditions writes the comparisons of an if or else if statement.
func decompConditions(action *ShortcutAction) {
	if action.WFWorkflowActionParameters["WFConditions"] != nil {
		var conditions = action.WFWorkflowActionParameters["WFConditions"].(map[string]interface{})
		var conditionValue = conditions["Value"].(map[string]interface{})
		var intFilterPrefix, convErr = strconv.Atoi(fmt.Sprintf("%d", conditionValue["WFActionParameterFilterPrefix"]))
		handle(convErr)
		var paramFilterPrefix = convertFilterPrefix(intFilterPrefix)
		var filterTemplates = conditionValue["WFActionParameterFilterTemplates"].([]interface{})
		var conditionsLen = len(filterTemplates)
		for i, condition := range filterTemplates {
			decompCondition(condition.(map[string]interface{}), action)

			if i != conditionsLen-1 {
				code.WriteString(fmt.Sprintf(" %s ", paramFilterPrefix))
			}
		}
	} else {
		decompCondition(action.WFWorkflowActionParameters, action)
	}
}

func matchConditionOperator(number int) tokenType {
	for operator, cond := range conditions {
		if cond == number {
			return operator
		}
	}
	return ""
}

func decompCondition(condition map[string]interface{}, action *ShortcutAction) {
	var conditionInt, hasCondition = condition["WFCondition"].(uint64)
	if !hasCondition {
		// Cherri used to leave the key out of compound conditions for "is less than" (code 0), so a row that has
		// something to compare against reads as that. A row with nothing in it really has no comparison.
		if condition["WFNumberValue"] == nil && condition["WFConditionalActionString"] == nil {
			decompError("Condition has no comparison chosen", action)
		}
		conditionInt = uint64(conditions[LessThan])
	}
	var conditionalOperator = matchConditionOperator(int(conditionInt))
	switch conditionInt {
	case 1000: // A date compared with an amount of time has codes of its own.
		conditionalOperator = GreaterThan
	case 1001:
		conditionalOperator = LessThan
	}
	if conditionalOperator == "" {
		decompError(fmt.Sprintf("Invalid conditional %v", conditionInt), action)
	}
	if conditionalOperator == Empty {
		code.WriteRune('!')
	}

	code.WriteString(decompValue(condition["WFInput"]))

	if conditionalOperator == Any || conditionalOperator == Empty {
		return
	}
	if conditionalOperator == IsToday {
		code.WriteString(fmt.Sprintf(" %s", conditionalOperator))
		return
	}

	code.WriteString(fmt.Sprintf(" %s ", conditionalOperator))

	if choice, isChoice := decompLinkEnumeration(condition); isChoice {
		code.WriteString(decompValue(choice))
	} else if condition["WFNumberValue"] != nil && condition["WFNumberValue"] != "" {
		code.WriteString(decompConditionNumber(condition["WFNumberValue"]))
		if conditionalOperator == Between && condition["WFAnotherNumber"] != nil {
			code.WriteString(" " + decompConditionNumber(condition["WFAnotherNumber"]))
		}
	} else if condition["WFDuration"] != nil {
		code.WriteString(decompValue(condition["WFDuration"]))
	} else if condition["WFDate"] != nil {
		code.WriteString(decompValue(condition["WFDate"]))
		if conditionalOperator == Between && condition["WFAnotherDate"] != nil {
			code.WriteString(" " + decompValue(condition["WFAnotherDate"]))
		}
	} else if _, foundStr := condition["WFConditionalActionString"]; foundStr {
		code.WriteString(decompValue(condition["WFConditionalActionString"]))
	} else {
		// The Shortcuts app stores nothing when a comparison was left without a value, which means an empty one.
		code.WriteString("\"\"")
	}
}

// decompConditionNumber writes a number a condition compares against. Shortcuts stores a typed number as text, and it can
// have a decimal part ("0.1") or use a comma ("0,1").
func decompConditionNumber(stored any) string {
	var text, isText = stored.(string)
	if !isText {
		return decompValue(stored)
	}

	var number = strings.Replace(text, ",", ".", 1)
	if whole, err := strconv.Atoi(number); err == nil {
		return decompValue(whole)
	}
	if decimal, err := strconv.ParseFloat(number, 64); err == nil {
		return decompValue(decimal)
	}

	return decompValue(text)
}

// decompLinkEnumeration turns the number Shortcuts stores for an action's fixed choice back into its name.
// Without it the comparison decompiles as an empty string, because the app stores no text for these.
func decompLinkEnumeration(condition map[string]interface{}) (string, bool) {
	var stored, hasChoice = condition["WFLinkEnumeration"]
	if !hasChoice {
		return "", false
	}

	var number int
	switch n := stored.(type) {
	case string:
		var convErr error
		number, convErr = strconv.Atoi(n)
		if convErr != nil {
			return "", false
		}
	case uint64:
		number = int(n)
	default:
		return "", false
	}

	var input, isInput = condition["WFInput"].(map[string]interface{})
	if !isInput {
		return "", false
	}
	var wrapper, isWrapper = input["Variable"].(map[string]interface{})
	if !isWrapper {
		return "", false
	}
	var value, isValue = wrapper["Value"].(map[string]interface{})
	if !isValue {
		return "", false
	}
	var outputUUID, hasUUID = value["OutputUUID"].(string)
	if !hasUUID {
		return "", false
	}

	for _, source := range shortcut.WFWorkflowActions {
		if uuid, _ := source.WFWorkflowActionParameters["UUID"].(string); uuid != outputUUID {
			continue
		}

		for call, definition := range actions {
			if len(definition.linkEnumeration) == 0 || fullIdentifier(call, definition) != source.WFWorkflowActionIdentifier {
				continue
			}

			for name, choice := range definition.linkEnumeration {
				if choice == number {
					return name, true
				}
			}
		}
	}

	return "", false
}

// fullIdentifier is the identifier a definition is written to a Shortcut with.
func fullIdentifier(call string, definition *actionDefinition) string {
	if definition.overrideIdentifier != "" {
		return definition.overrideIdentifier
	}

	var prefix = "is.workflow.actions"
	if definition.appIdentifier != "" {
		prefix = definition.appIdentifier
	}

	var identifier = definition.identifier
	if identifier == "" {
		identifier = strings.ToLower(call)
	}

	return prefix + "." + identifier
}

type DictionaryActionParameters struct {
	WFItems WFItems
}

type WFItems struct {
	Value Value
}

var decompilingDictionary = false

func decompDictionary(action *ShortcutAction) {
	var params DictionaryActionParameters
	mapToStruct(action.WFWorkflowActionParameters, &params)

	currentVariableValue = decompDictionaryValue(params.WFItems.Value.WFDictionaryFieldValueItems)

	if !keepUnreadOutput(action) {
		checkConstantLiteral(action)
	}
}

func decompDictionaryValue(items []WFDictionaryFieldValueItem) string {
	decompilingDictionary = true

	var dictionary = decompDictionaryItems(items)
	var jsonBytes, jsonErr = json.MarshalIndent(dictionary, strings.Repeat("\t", tabLevel), "\t")
	handle(jsonErr)

	decompilingDictionary = false

	return string(jsonBytes)
}

func isReferenceValue(value any) bool {
	if value == nil {
		return false
	}
	if reflect.TypeOf(value).Kind() == reflect.Map {
		var mapValue = value.(map[string]interface{})
		if mapValue["Value"] != nil && mapValue["WFSerializationType"] == "WFTextTokenAttachment" {
			return true
		}
	}

	return false
}

func decompDictionaryItems(items []WFDictionaryFieldValueItem) (dictionary map[string]interface{}) {
	dictionary = make(map[string]interface{})
	for _, item := range items {
		var itemKey = strings.Trim(decompValue(item.WFKey), "\"")
		dictionary[itemKey] = decompDictionaryItem(item)
	}
	return
}

var numericRegex = regexp.MustCompile("^[0-9]+$")

func decompDictionaryItem(item WFDictionaryFieldValueItem) any {
	var itemStringValue = decompValue(item.WFValue)
	var itemValueMap = item.WFValue.(map[string]interface{})
	var itemValue any

	if isReferenceValue(itemValueMap["Value"]) {
		return fmt.Sprintf("{%s}", itemStringValue)
	}

	switch dictDataType(item.WFItemType) {
	case itemTypeNumber:
		itemValue = decompValue(item.WFValue)
		if !numericRegex.MatchString(itemValue.(string)) {
			break
		}

		var convErr error
		itemValue, convErr = strconv.ParseInt(itemValue.(string), 10, 64)
		handle(convErr)
	case itemTypeBool:
		var wfValue = item.WFValue.(map[string]interface{})
		itemValue = wfValue["Value"].(bool)
	case itemTypeText:
		itemValue = strings.Trim(itemStringValue, "\"")
	case itemTypeArray:
		itemValue = decompArray(itemValueMap["Value"].([]interface{}))
	case itemTypeDict:
		var dictionaryItems []WFDictionaryFieldValueItem
		var value = itemValueMap["Value"].(map[string]interface{})
		// Shortcuts wraps the items of a nested dictionary one level deeper than the compiler writes them for a
		// rawAction parameter, and assuming the deeper form crashed the import of a shortcut Cherri compiled itself.
		var itemsHolder = value
		if inner, nested := value["Value"].(map[string]interface{}); nested {
			itemsHolder = inner
		}
		mapToStruct(itemsHolder["WFDictionaryFieldValueItems"], &dictionaryItems)
		itemValue = decompDictionaryItems(dictionaryItems)
	default:
		itemValue = itemStringValue
	}

	return itemValue
}

func decompArray(items []interface{}) (array []interface{}) {
	for _, item := range items {
		if reflect.TypeOf(item).Kind() == reflect.Map {
			var fieldValueItem WFDictionaryFieldValueItem
			mapToStruct(item, &fieldValueItem)
			array = append(array, decompDictionaryItem(fieldValueItem))
			continue
		}

		array = append(array, strings.Trim(decompValue(item), "\""))
	}
	return
}

func decompValue(value any) string {
	if value == nil {
		return "nil"
	}

	var valueType = reflect.TypeOf(value).Kind()
	switch valueType {
	case reflect.Map:
		return decompValueObject(value.(map[string]interface{}))
	case reflect.String:
		// Braces in plain text are only text, and in double quotes they would be read as a variable.
		if text := value.(string); !decompilingDictionary && !decompilingText && collectInlineVarRegex.MatchString(text) {
			return rawString(text)
		}
		return fmt.Sprintf("\"%s\"", escapeString(value.(string)))
	case reflect.Slice:
		var items []string
		if list, isList := value.([]interface{}); isList {
			for _, item := range list {
				items = append(items, decompValue(item))
			}
		}
		return "[" + strings.Join(items, ", ") + "]"
	default:
		return fmt.Sprintf("%v", value)
	}
}

// decompQuantity writes an amount with a unit, like qty(5, "min").
func decompQuantity(value map[string]interface{}) (quantity string, found bool) {
	var unit, hasUnit = value["Unit"].(string)
	if !hasUnit || value["Magnitude"] == nil {
		return "", false
	}

	var magnitude = strings.Trim(decompValue(value["Magnitude"]), "\"")
	if magnitude == "" {
		magnitude = "0"
	}

	return fmt.Sprintf("qty(%s, \"%s\")", magnitude, unit), true
}

// decompColor writes a stored color, like color(1.0, 0.0, 0.0, 1.0). A part that is zero is not stored at all.
func decompColor(value map[string]interface{}) string {
	var parts []string
	for _, key := range []string{"redComponent", "greenComponent", "blueComponent", "alphaComponent"} {
		var number, convErr = strconv.ParseFloat(fmt.Sprint(value[key]), 64)
		if convErr != nil {
			number = 0
		}
		var part = strconv.FormatFloat(number, 'f', -1, 64)
		if !strings.Contains(part, ".") {
			part += ".0"
		}
		parts = append(parts, part)
	}

	return "color(" + strings.Join(parts, ", ") + ")"
}

func escapeString(value string) string {
	return stringEscapes.Replace(value)
}

// All in one pass, backslash included. A backslash that was in the text came back as the start of an escape, so text
// holding \" broke the imported code, and a typed \n turned into a line break.
var stringEscapes = strings.NewReplacer("\\", "\\\\", "\n", "\\n", "\t", "\\t", "\r", "\\r", "\"", "\\\"")

func decompValueObject(value map[string]interface{}) string {
	if v, found := value["Value"]; found {
		if reflect.TypeOf(v).Kind() == reflect.Map {
			value = v.(map[string]interface{})
		}
	}

	// A variable set as a whole Dictionary field is wrapped in one more attachment layer.
	if value["Type"] == nil && value["WFDictionaryFieldValueItems"] == nil {
		if inner, found := value["Value"].(map[string]interface{}); found && inner["Type"] != nil {
			value = inner
		}
	}

	if value["WFDictionaryFieldValueItems"] != nil {
		var items []WFDictionaryFieldValueItem
		mapToStruct(value["WFDictionaryFieldValueItems"], &items)

		return decompDictionaryValue(items)
	}

	if value["WFColorRepresentationType"] != nil {
		return decompColor(value)
	}
	if quantity, isQuantity := decompQuantity(value); isQuantity {
		return quantity
	}

	switch value["Type"] {
	case "Variable":
		if name, found := value["VariableName"].(string); found {
			// A key, property or "as Type" picked on the variable comes along further down, the same way it does for an action's output.
			if extras, _ := value["Aggrandizements"].([]interface{}); len(extras) > 0 {
				break
			}
			return decompVariableReference(name)
		}

		var variableValue = value["Variable"].(map[string]interface{})
		return decompValue(variableValue["Value"])
	case "ActionOutput":
		if _, found := value["OutputUUID"]; found {
			var outputName = uuids[value["OutputUUID"].(string)]
			sanitizeIdentifier(&outputName)

			if value["Aggrandizements"] == nil {
				return outputName
			}
		}
		break
	case "Ask":
		if value["Prompt"] == nil {
			return Ask
		}

		return fmt.Sprintf("Ask: \"%s\"", value["Prompt"])
	default:
		// Current Date, Clipboard, Device Details and Shortcut Input have a type of their own and no name.
		if extras, _ := value["Aggrandizements"].([]interface{}); len(extras) > 0 {
			break
		}
		for name, global := range globals {
			if value["Type"] == global.variableType {
				return name
			}
		}
	}

	return decompObjectValue(value)
}

func decompObjectValue(valueObj any) string {
	var valueType = reflect.TypeOf(valueObj).Kind()
	if valueType != reflect.Map {
		return fmt.Sprintf("%v", valueObj)
	}

	var value = valueObj.(map[string]interface{})

	var attachmentString string
	if value["Value"] != nil {
		if reflect.TypeOf(value["Value"]).Kind() != reflect.Map {
			return fmt.Sprintf("%v", valueObj)
		}
		value = value["Value"].(map[string]interface{})
	}

	if _, found := value["string"]; found {
		attachmentString = value["string"].(string)
	}

	if value["Aggrandizements"] != nil {
		attachmentString = ObjectReplaceCharStr
		decompAttachmentString(&attachmentString, map[string]any{
			"{0, 1}": value,
		})
		attachmentString = strings.Trim(attachmentString, "\"{}")
	}

	if attachments, found := value["attachmentsByRange"]; found {
		decompAttachmentString(&attachmentString, attachments.(map[string]interface{}))
	}

	return attachmentString
}

func decompAttachmentString(attachmentString *string, attachments map[string]interface{}) {
	var originalString = *attachmentString

	// Attachment positions are UTF-16 offsets, so characters outside the BMP (emoji, math alphanumerics) take two slots.
	var attachmentChars []string
	for _, char := range *attachmentString {
		attachmentChars = append(attachmentChars, string(char))
		if char > 0xFFFF {
			attachmentChars = append(attachmentChars, "")
		}
	}

	for attachmentRange, a := range attachments {
		var attachmentRanges = strings.Split(attachmentRange, ",")
		var attachmentPosition = strings.TrimPrefix(attachmentRanges[0], "{")
		var position, convErr = strconv.Atoi(attachmentPosition)
		handle(convErr)

		var attachment Value
		mapToStruct(a, &attachment)

		var variableName = attachment.VariableName
		if _, uuid := uuids[attachment.OutputUUID]; uuid {
			variableName = uuids[attachment.OutputUUID]
		}
		sanitizeIdentifier(&variableName)
		if variableName == "" && attachment.Type == globals[ShortcutInput].variableType {
			variableName = ShortcutInput
		}
		if attachment.Type != "Variable" {
			for name, global := range globals {
				if global.variableType == attachment.Type {
					variableName = name
				}
			}
		} else {
			variableName = decompVariableReference(attachment.VariableName)
		}

		if len(attachment.Aggrandizements) != 0 {
			decompAggrandizements(&variableName, attachment.Aggrandizements)
		}

		attachmentChars[position] = fmt.Sprintf("{%s}", variableName)
	}

	*attachmentString = escapeString(strings.Join(attachmentChars, ""))

	if !decompilingDictionary && !decompilingText {
		if originalString == ObjectReplaceCharStr {
			*attachmentString = strings.Trim(*attachmentString, "{}")
		} else if !strings.Contains("\"", *attachmentString) {
			*attachmentString = fmt.Sprintf("\"%s\"", *attachmentString)
		}
	}
}

func decompAggrandizements(reference *string, aggrs []Aggrandizement) {
	var index string
	var coerce string
	var revContentItems = reversedContentItems()
	for _, aggr := range aggrs {
		switch aggr.Type {
		case "WFCoercionVariableAggrandizement":
			if name, found := revContentItems[aggr.CoercionItemClass]; found {
				coerce = name
			}
		case "WFDictionaryValueVariableAggrandizement":
			index = aggr.DictionaryKey
		case "WFPropertyVariableAggrandizement":
			index = aggr.PropertyName
		}
	}

	if index != "" {
		*reference = fmt.Sprintf("%s['%s']", *reference, index)
	}
	if coerce != "" {
		*reference = fmt.Sprintf("%s.%s", *reference, coerce)
	}
}

// popLine adds line to the top of the generated Cherri code.
func popLine(line string) {
	var saveCode = code.String()
	code.Reset()
	code.WriteString(fmt.Sprintf("%s\n%s", line, saveCode))
}

var macDefinition bool
var setMacDefinition bool

func decompAction(action *ShortcutAction) {
	if skipDecompAction(action) {
		return
	}

	settleGIFNumbers(action)
	currentVariableValue = makeActionCallCode(action)

	var isConstant, isVariableValue = checkOutputType(action)
	if isConstant && isVariableValue {
		makeConstantLiteral(action)
	} else if isConstant {
		checkConstantLiteral(action)
	} else if !isVariableValue {
		code.WriteString(tabbedLine(currentVariableValue))
		code.WriteRune('\n')
		currentVariableValue = ""
	}
}

// settleGIFNumbers makes the stored numbers say what the two switches do, because in code the numbers are the switches.
// A number left behind under a switch that's on is dropped. One that's missing under a switch that's off is the default Shortcuts shows, which it never saves.
func settleGIFNumbers(action *ShortcutAction) {
	if actionIdentifierEnd(action.WFWorkflowActionIdentifier) != "makegif" {
		return
	}
	var params = action.WFWorkflowActionParameters
	if params["WFMakeGIFActionLoopEnabled"] != false {
		delete(params, "WFMakeGIFActionLoopCount")
	} else if params["WFMakeGIFActionLoopCount"] == nil {
		params["WFMakeGIFActionLoopCount"] = uint64(1)
	}
	if params["WFMakeGIFActionAutoSize"] != false {
		delete(params, "WFMakeGIFActionManualSizeWidth")
		delete(params, "WFMakeGIFActionManualSizeHeight")
	} else {
		for _, size := range []string{"WFMakeGIFActionManualSizeWidth", "WFMakeGIFActionManualSizeHeight"} {
			if params[size] == nil {
				params[size] = "500"
			}
		}
	}
}

func makeActionCallCode(action *ShortcutAction) string {
	if spec, found := contentFilterSpecs[action.WFWorkflowActionIdentifier]; found {
		return makeContentFindCode(spec, action)
	}

	var actionCallCode strings.Builder
	var matchedIdentifier, matchedAction = matchAction(action)
	if matchedIdentifier == "" {
		checkMissingStandardInclude(&action.WFWorkflowActionIdentifier, false)

		matchedIdentifier, matchedAction = matchAction(action)
		if matchedIdentifier == "" {
			actionCallCode.WriteString(makeRawAction(action))
			return actionCallCode.String()
		}
	}

	writeIncludeFor(matchedIdentifier)

	if (matchedAction.macOnly || matchedAction.nonMacOnly) && !setMacDefinition {
		macDefinition = matchedAction.macOnly && !matchedAction.nonMacOnly
		popLine(fmt.Sprintf("#define mac %v", macDefinition))
		setMacDefinition = true
	}

	// makeParams builds parameters in ways the parameter definitions can't describe, so without a decomp
	// there is no way to read the arguments back. Calling a nil decomp panics, so fall back to a raw
	// action. That keeps the identifier and simple parameters, but nested dictionaries (an app intent
	// descriptor, a filter) are not recovered by makeRawAction yet.
	if matchedAction.makeParams != nil && matchedAction.decomp == nil {
		return makeRawAction(action)
	}

	// Without a decomp of its own, an action's filter would be left out of the call.
	if matchedAction.decomp == nil && hasFilterRows(action) {
		return keptAsRaw(action, "Cherri can't write this action's filter yet")
	}

	for _, picked := range pickedByHand(action) {
		insertCodeComment(fmt.Sprintf("TODO: \"%s\" was picked in %s(). Pick it again in Shortcuts after you export, because code can't keep it.", picked, matchedIdentifier))
	}

	actionCallCode.WriteString(fmt.Sprintf("%s(", matchedIdentifier))

	if matchedAction.decomp != nil {
		decompActionCustom(&actionCallCode, &matchedAction, action)
	} else {
		var matchedParamsSize = len(matchedAction.parameters)
		if matchedParamsSize > 0 {
			decompActionArguments(&actionCallCode, &matchedAction, action)
		}
	}

	actionCallCode.WriteString(")")

	return actionCallCode.String()
}

// pickedByHand names the folders and places chosen in an action's own picker, which an import can't write as code.
// They used to go missing without a word, so a file was looked for in the Shortcuts folder and directions went nowhere.
func pickedByHand(action *ShortcutAction) (names []string) {
	for _, value := range action.WFWorkflowActionParameters {
		var picked, isMap = value.(map[string]interface{})
		if !isMap || isTypedShortcutValue(picked) {
			continue
		}
		var name string
		if picked["fileLocation"] != nil {
			name, _ = picked["displayName"].(string)
			// The Shortcuts folder is where a file is looked for anyway.
			if name == "Shortcuts" {
				continue
			}
		} else if picked["placemark"] != nil {
			name, _ = picked["locationName"].(string)
			if name == "" {
				name = "A place"
			}
		}
		if name != "" {
			names = append(names, strings.ReplaceAll(name, "\n", " "))
		}
	}
	slices.Sort(names)

	return
}

// checkOutputType determines if action output is a constant or a variable.
// If it is a constant we will write a constant statement on a new line to prepend the action.
func checkOutputType(action *ShortcutAction) (isConstant bool, isVariableValue bool) {
	if action.WFWorkflowActionParameters[UUID] == nil {
		return
	}
	var uuid = action.WFWorkflowActionParameters[UUID].(string)
	if slices.Contains(varUUIDs, uuid) && !slices.Contains(constUUIDs, uuid) {
		if readsOutputNext(uuid) {
			return false, true
		}
		nameVariableInput(uuid)

		return true, false
	}
	if _, found := uuids[uuid]; !found {
		return
	}

	isConstant = slices.Contains(constUUIDs, uuid) || !slices.Contains(varUUIDs, uuid)
	isVariableValue = slices.Contains(varUUIDs, uuid)

	return
}

// skipDecompAction skips actions we don't support or when necessary.
func skipDecompAction(action *ShortcutAction) bool {
	var identifier = actionIdentifierEnd(action.WFWorkflowActionIdentifier)
	if identifier == "getvariable" {
		var varName = decompValue(action.WFWorkflowActionParameters["WFVariable"])

		insertCodeComment(fmt.Sprintf("TODO: Get Variable not supported: Assign variable here to '%s'.", varName))
		decompWarning(fmt.Sprintf("Get variable '%s' is not supported. Set a variable to that value instead if something was depending on it's output.", varName))

		return true
	}

	// The compiler puts a Nothing after every block, so writing this one out as nothing() would add another each time.
	if identifier == "nothing" && followsBlockEnd() {
		return true
	}

	// A trailing Nothing action has no next action to peek at.
	if identifier == "nothing" && actionIndex+1 < len(shortcut.WFWorkflowActions) {
		var nextAction = peekActions(1)
		var controlflowActionIdentifiers = []string{"conditional", "repeat.each", "repeat.count", "choosefrommenu"}
		var nextActionIdentifier = actionIdentifierEnd(nextAction.WFWorkflowActionIdentifier)
		if slices.Contains(controlflowActionIdentifiers, nextActionIdentifier) {
			var controlFlowMode = nextAction.WFWorkflowActionParameters["WFControlFlowMode"]
			if controlFlowMode == endStatement || controlFlowMode == statementPart {
				return true
			}
		}
	}

	return false
}

func actionIdentifierEnd(identifier string) string {
	return strings.Replace(identifier, "is.workflow.actions.", "", 1)
}

func decompActionArguments(actionCallCode *strings.Builder, matchedAction *actionDefinition, action *ShortcutAction) {
	// Arguments are positional, so every one has to stay in its own slot. A parameter that is absent from the plist, or
	// has no plist key of its own, used to be skipped outright and pulled all the later arguments one place to the
	// left, into the wrong parameters. Gaps are now filled with nil, which skips an optional argument.
	var arguments = make([]string, len(matchedAction.parameters))
	for i, param := range matchedAction.parameters {
		if param.decomp != nil {
			arguments[i] = param.decomp(action)
			continue
		}
		if param.key == "" {
			continue
		}

		var argValue string
		if value, found := action.WFWorkflowActionParameters[param.key]; found {
			argValue = decompValue(value)
		} else if !param.optional {
			argValue = makeDefaultValue(param)
			// The accessibility toggles leave "state" out when they turn something on, so a "turn" with no state is on, not off.
			if operation, hasOperation := action.WFWorkflowActionParameters["operation"]; hasOperation && operation == "turn" && param.validType == Bool && param.key == "state" {
				argValue = "true"
			}
			// Airplane Mode, Wi-Fi and the like do the same with theirs: "Turn On" is what the action starts on.
			if param.validType == Bool && param.key == "OnValue" {
				argValue = "true"
			}
		}

		switch param.validType {
		case Variable:
			// Shortcuts writes an action's input or chosen shortcut as an empty value when nothing is set. That decompiled to "", which is text and never compiles for a variable parameter, so the whole import failed to compile.
			if argValue == `""` || argValue == "[]" {
				argValue = "nil"
			}
		case RawString:
			if text, isText := action.WFWorkflowActionParameters[param.key].(string); isText {
				argValue = rawString(text)
			}
		case Integer:
			if startsWith(Ask, argValue) {
				break
			}
			argValue = strings.Trim(argValue, "\"")
		case Bool:
			// The Shortcuts app writes some toggles as the integers 0 and 1 (Set VoiceOver's off state is "state": 0), but a bool
			// parameter only compiles from true or false, so the import came back as setVoiceOver(0) and failed to compile.
			switch argValue {
			case "0":
				argValue = "false"
			case "1":
				argValue = "true"
			}
		}

		arguments[i] = argValue
	}

	// A required argument has to be there even when nothing was picked for it, or the code won't compile.
	var last = len(arguments) - 1
	for last >= 0 && arguments[last] == "" && (matchedAction.parameters[last].optional || matchedAction.parameters[last].defaultValue != nil || matchedAction.parameters[last].infinite) {
		last--
	}
	for i := 0; i <= last; i++ {
		if arguments[i] == "" {
			arguments[i] = "nil"
		}
	}

	actionCallCode.WriteString(strings.Join(arguments[:last+1], ", "))
}

// rawString writes text in single quotes, which keeps braces and backslashes as they are.
func rawString(text string) string {
	return "'" + strings.ReplaceAll(text, "'", "\\'") + "'"
}

func makeDefaultValue(param parameterDefinition) string {
	if param.defaultValue != nil {
		if reflect.TypeOf(param.defaultValue).Kind() == reflect.String {
			return fmt.Sprintf("\"%s\"", escapeString(param.defaultValue.(string)))
		}
		// An amount or a color. Leaving it out means the same thing.
		if reflect.TypeOf(param.defaultValue).Kind() == reflect.Slice {
			return ""
		}

		return fmt.Sprintf("%v", param.defaultValue)
	}

	switch param.validType {
	case Integer:
		return "0"
	case String:
		return "\"\""
	case Arr:
		return "[]"
	case Dict:
		return "{}"
	case Bool:
		return "false"
	}

	return "nil"
}

func makeRawAction(action *ShortcutAction) string {
	// Only the UUID and output name mean there is nothing to write. Checking that both keys exist, without counting
	// what else the action has, dropped every real parameter (like AppIntentDescriptor) from actions that had both.
	var realParams = 0
	for key := range action.WFWorkflowActionParameters {
		if key != UUID && key != "CustomOutputName" {
			realParams++
		}
	}
	if realParams == 0 {
		return fmt.Sprintf("rawAction(\"%s\")", action.WFWorkflowActionIdentifier)
	}

	var rawParams = processRawParameters(action.WFWorkflowActionParameters)
	var jb, jsonErr = json.MarshalIndent(rawParams, strings.Repeat("\t", tabLevel), "\t")
	handle(jsonErr)

	var arguments = strings.Join([]string{fmt.Sprintf("\"%s\"", action.WFWorkflowActionIdentifier), string(jb)}, ", ")

	return fmt.Sprintf("rawAction(%s)", arguments)
}

// processRawParameters builds the parameters written into a rawAction call. It works on a copy: the action keeps its
// UUID, because that decides whether the action is written as a constant, and deleting it here left later lines
// referring to a constant that was never defined.
func processRawParameters(params map[string]any) map[string]any {
	var processed = make(map[string]any, len(params))
	for key, value := range params {
		if key == UUID || key == "CustomOutputName" {
			continue
		}

		// Shortcuts stores the descriptor of an app's action as a plain dictionary, not as a dictionary field value,
		// so decompValueObject would flatten it to "" and the action would no longer load.
		if key == appIntentDescriptorKey || isPredicateTable(value) {
			processed[key] = value
			continue
		}

		if value != nil && reflect.TypeOf(value).Kind() == reflect.Map {
			// An app entity (like the device chosen in Tailscale's Ping) is also a plain dictionary. It has none of the
			// markers decompValueObject reads, so it came out as "" and the action asked for the entity again.
			if plain, isPlain := value.(map[string]interface{}); isPlain && !isTypedShortcutValue(plain) {
				processed[key] = value
				continue
			}

			// A dictionary the compiler wrapped (the same entity after a trip through Cherri) would otherwise come back
			// as one escaped JSON string, which compiles as text instead of as the dictionary it was.
			if items, found := wrappedDictionaryItems(value.(map[string]interface{})); found {
				decompilingDictionary = true
				processed[key] = decompDictionaryItems(items)
				decompilingDictionary = false
				continue
			}

			// Anything else Shortcuts stores in a shape of its own, like an amount with a unit or a contact, is kept whole.
			if isPlainStoredValue(value.(map[string]interface{})) {
				processed[key] = value
				continue
			}

			decompilingDictionary = true
			var reference = decompValueObject(value.(map[string]interface{}))
			decompilingDictionary = false
			// A variable on its own needs the ${} form. Written bare, it compiled as the text "@name" instead of the variable.
			if isReferenceValue(value) && reference != "" {
				reference = fmt.Sprintf("${%s}", reference)
			}
			processed[key] = reference
			continue
		}

		processed[key] = value
	}

	return processed
}

// isPlainStoredValue reports whether a value is one of Shortcuts' own shapes, other than text, a variable or a dictionary,
// with no variable inside it. Those can be written into a raw action exactly as they are.
func isPlainStoredValue(value map[string]any) bool {
	var kind, _ = value["WFSerializationType"].(string)
	switch kind {
	case "", "WFTextTokenAttachment", "WFTextTokenString", "WFDictionaryFieldValue", "WFArrayParameterState":
		return false
	}

	return !holdsVariable(value)
}

func holdsVariable(value any) bool {
	switch v := value.(type) {
	case map[string]any:
		if v["OutputUUID"] != nil || v["VariableName"] != nil {
			return true
		}
		if kind, _ := v["Type"].(string); kind == Ask || kind == globals[ShortcutInput].variableType {
			return true
		}
		for _, item := range v {
			if holdsVariable(item) {
				return true
			}
		}
	case []any:
		return slices.ContainsFunc(v, holdsVariable)
	}

	return false
}

// wrappedDictionaryItems returns the items of a dictionary field value, whether Shortcuts wrote it with the items one
// level inside Value or directly on the map.
func wrappedDictionaryItems(value map[string]interface{}) (items []WFDictionaryFieldValueItem, found bool) {
	if inner, nested := value["Value"].(map[string]interface{}); nested {
		value = inner
	}
	if value["WFDictionaryFieldValueItems"] == nil {
		return nil, false
	}

	mapToStruct(value["WFDictionaryFieldValueItems"], &items)

	return items, true
}

// isTypedShortcutValue reports whether a parameter map is one of the wrapped value shapes Shortcuts writes for text
// with variables, attachments and dictionary fields. Anything without these markers is plain data to keep as written.
func isTypedShortcutValue(value map[string]interface{}) bool {
	for _, marker := range []string{"Value", "Type", "WFSerializationType", "WFDictionaryFieldValueItems"} {
		if _, found := value[marker]; found {
			return true
		}
	}

	return false
}

func matchAction(action *ShortcutAction) (name string, definition actionDefinition) {
	for call, def := range actions {
		var identifier = strings.ToLower(call)
		if def.identifier != "" {
			identifier = def.identifier
		}
		var appIdentifier = "is.workflow.actions"
		if def.appIdentifier != "" {
			appIdentifier = def.appIdentifier
		}
		var actionIdentifier = fmt.Sprintf("%s.%s", appIdentifier, identifier)
		if actionIdentifier != action.WFWorkflowActionIdentifier && def.overrideIdentifier != action.WFWorkflowActionIdentifier {
			continue
		}

		definition = *def
		name = call

		// mapSplitActions stores its keys lowercased, so an identifier with capitals (Apple's App Intents, like SetSilentModeAction) never found its look-alikes and got a random one.
		var lookup = identifier
		if def.overrideIdentifier != "" {
			lookup = def.overrideIdentifier
		}
		if strings.ToLower(lookup) == "dnd.set" {
			var focusName = focusActionName(action.WFWorkflowActionParameters)
			if focusName == "" {
				return "", actionDefinition{}
			}
			if focusAction, loaded := actions[focusName]; loaded {
				return focusName, *focusAction
			}
		}
		if exact, loaded := actions[lookalikeName(action)]; loaded {
			return lookalikeName(action), *exact
		}
		if splitActions, found := identifierMap[strings.ToLower(lookup)]; found {
			if toggle, found := toggleAmong(splitActions, action.WFWorkflowActionParameters); found {
				return toggle.identifier, *toggle.definition
			}
			matchSplitAction(&splitActions, action.WFWorkflowActionParameters, &name, &definition)
			if name != "run" && name != "runSelf" {
				return
			}
			var workflow, hasWorkflow = action.WFWorkflowActionParameters["WFWorkflow"].(map[string]interface{})
			// A Run Shortcut with no shortcut chosen has no WFWorkflow at all, and asserting it crashed the whole import. A Run Self with no output writes isSelf on its own, so that is kept as Run Self and anything else is a plain Run Shortcut.
			if !hasWorkflow {
				var selfFlag, _ = action.WFWorkflowActionParameters["isSelf"].(bool)
				if selfFlag {
					name = "runSelf"
					definition = *actions["runSelf"]
				} else if name == "runSelf" {
					name = "run"
					for _, candidate := range splitActions {
						if candidate.identifier == "run" {
							definition = *candidate.definition
						}
					}
				}
				return
			}
			if _, isSelf := workflow["isSelf"]; !isSelf {
				return
			}
			var selfValue, _ = workflow["isSelf"].(bool)
			if selfValue || action.WFWorkflowActionParameters["WFWorkflowName"] == basename {
				name = "runSelf"
				definition = *actions["runSelf"]
			} else {
				name = "run"
			}
		}

		return
	}
	return
}

// toggleAmong finds the toggle among a setting's actions. Shortcuts leaves the old on or off value behind when an action
// is switched to Toggle, which counted as much as the switch itself, so Toggle Airplane Mode came back as Set Airplane Mode.
func toggleAmong(splitActions []actionValue, params map[string]any) (toggle actionValue, found bool) {
	if operation, _ := params["operation"].(string); !strings.EqualFold(operation, "toggle") {
		return
	}
	for _, candidate := range splitActions {
		if operation, _ := candidate.definition.appendParams["operation"].(string); strings.EqualFold(operation, "toggle") {
			if found {
				return toggle, false
			}
			toggle, found = candidate, true
		}
	}

	return
}

// lookalikeName picks between actions that share an identifier and differ by a setting Shortcuts leaves out when it is
// on its default. Counting matching keys can't see a missing one, so Kill App came back as Kill All Apps, Turn Off
// Alarm as Turn On Alarm, and Shut Down as Reboot.
func lookalikeName(action *ShortcutAction) string {
	var params = action.WFWorkflowActionParameters
	var isOff = func(key string) bool {
		var value = fmt.Sprint(params[key])
		return value == "false" || value == "0"
	}

	switch action.WFWorkflowActionIdentifier {
	case "is.workflow.actions.quit.app":
		switch {
		case params["WFQuitAppMode"] == "All Apps" && isOff("WFAskToSaveChanges"):
			return "killAllApps"
		case params["WFQuitAppMode"] == "All Apps":
			return "quitAllApps"
		case isOff("WFAskToSaveChanges"):
			return "killApp"
		}
		return "quitApp"
	case "is.workflow.actions.hide.app":
		if params["WFHideAppMode"] == "All Apps" {
			return "hideAllApps"
		}
		return "hideApp"
	case "is.workflow.actions.reboot":
		if params["WFShutdownMode"] == "Restart" {
			return "reboot"
		}
		return "shutdown"
	case "is.workflow.actions.giphy":
		if isOff("WFGiphyShowPicker") {
			return "getGifs"
		}
		return "searchGiphy"
	case "is.workflow.actions.format.date":
		switch {
		case params["WFDateFormatStyle"] == "Custom" || params["WFTimeFormatStyle"] == "None":
			return "formatDate"
		case params["WFDateFormatStyle"] == "None":
			return "formatTime"
		}
		return "formatTimestamp"
	case "is.workflow.actions.location":
		if place, isMap := params["WFLocation"].(map[string]interface{}); isMap {
			// Shortcuts stores this plainly, and the compiler as a dictionary with that one key.
			var wrapped = place["Value"] != nil && strings.Contains(fmt.Sprint(place), "string:isCurrentLocation")
			if wrapped || fmt.Sprint(place["isCurrentLocation"]) == "true" || fmt.Sprint(place["isCurrentLocation"]) == "1" {
				return "currentLocation"
			}
		}
	case "com.apple.mobiletimer-framework.MobileTimerIntents.MTToggleAlarmIntent":
		switch {
		case strings.EqualFold(fmt.Sprint(params["operation"]), "toggle"):
			return "toggleAlarm"
		case isOff("state"):
			return "turnOffAlarm"
		}
		return "turnOnAlarm"
	case "com.apple.UniversalAccess.AXSettingsShortcuts.AXToggleBackgroundSoundsIntent":
		var name = "set"
		if params["operation"] == "toggle" {
			name = "toggle"
		}
		if params["setting"] == "whenMediaIsPlaying" {
			name += "Media"
		}
		return name + "BackgroundSounds"
	case "com.apple.ShortcutsActions.SetMultitaskingModeAction":
		if mode, isMap := params["mode"].(map[string]interface{}); isMap {
			switch mode["identifier"] {
			case "stageManager":
				return "setStageManagerMultitasking"
			case "windowedApps":
				return "setWindowedMultitasking"
			}
		}
	}

	return ""
}

type actionMatch struct {
	params uint
	values uint
	// How many of the action's fixed values the shortcut doesn't have. Of two actions that match equally, the one that would write fewer keys the shortcut never had is the closer one.
	extra  uint
	action actionValue
}

func matchSplitAction(splitActions *[]actionValue, parameters map[string]any, identifier *string, definition *actionDefinition) {
	if args.Using("debug") {
		fmt.Println("## MATCHING SPLIT ACTIONS ##")
		fmt.Println("parameters", parameters)
	}

	var defaultAction, hasDefaultAction = getDefaultAction(splitActions)
	if hasDefaultAction {
		*identifier = defaultAction.identifier
		*definition = *defaultAction.definition
		if args.Using("debug") {
			fmt.Println("has default action", defaultAction.identifier)
		}
	}

	if !hasDefaultAction {
		preferNonMacAction(splitActions, identifier, definition)
	}

	var matches = getSplitActionMatches(splitActions, parameters)

	if len(matches) == 0 {
		return
	}

	sort.SliceStable(matches, func(i, j int) bool {
		return matches[i].params > matches[j].params || matches[i].values > matches[j].values
	})

	if args.Using("debug") {
		for _, match := range matches[0:] {
			fmt.Printf("%s()\n", match.action.identifier)
			fmt.Println("params:", match.params, " values:", match.values)
			fmt.Println("---")
		}
		fmt.Print("\n")
	}

	// Look-alikes that score the same come out of the sort in whatever order the action map happened to be built in, which Go
	// randomizes. Summarize Text and Summarize Key Points differ only by one fixed value, so a plain Summarize came back as
	// either one. Break ties the same way every time: not Mac-only, then the fewest fixed values the shortcut lacks, then the
	// action marked default, then name.
	var best = bestMatch(matches)

	if !competingMatches(matches) {
		if !hasDefaultAction {
			*identifier = best.action.identifier
			*definition = *best.action.definition
		}
		// One look-alike whose fixed value agrees with the shortcut while every other one has nothing in common with it is decisive,
		// even with a single key (Flashlight's On and Off differ by just "state").
		if len(matches) == 1 && matches[0].values == 1 {
			*identifier = matches[0].action.identifier
			*definition = *matches[0].action.definition
			return
		}
		if args.Using("debug") {
			fmt.Println("matches are not competing! using default")
		}
		return
	}

	var matchedAction = best
	*identifier = matchedAction.action.identifier
	*definition = *matchedAction.action.definition
}

// preferNonMacAction settles look-alikes that no parameter can tell apart. Take Screenshot exists for iOS and macOS under one
// identifier, and the app loads every standard action at once, so without this the pick followed map order and Brigham's iPhone
// shortcut imported as the macOS action it can't compile. Only actions that write the same identifier are considered.
func preferNonMacAction(splitActions *[]actionValue, identifier *string, definition *actionDefinition) {
	var wanted = fullIdentifier(*identifier, definition)
	for _, candidate := range *splitActions {
		if candidate.definition.macOnly || fullIdentifier(candidate.identifier, candidate.definition) != wanted {
			continue
		}

		*identifier = candidate.identifier
		*definition = *candidate.definition
		return
	}
}

// bestMatch picks from the matches that tie with the first (the list is already sorted) by the rules in matchSplitAction.
func bestMatch(matches []actionMatch) (best actionMatch) {
	best = matches[0]
	for _, candidate := range matches[1:] {
		if candidate.params != matches[0].params || candidate.values != matches[0].values {
			continue
		}
		switch {
		case best.action.definition.macOnly != candidate.action.definition.macOnly:
			if best.action.definition.macOnly {
				best = candidate
			}
		case candidate.extra != best.extra:
			if candidate.extra < best.extra {
				best = candidate
			}
		case best.action.definition.defaultAction != candidate.action.definition.defaultAction:
			if candidate.action.definition.defaultAction {
				best = candidate
			}
		case candidate.action.identifier < best.action.identifier:
			best = candidate
		}
	}
	return
}

func getSplitActionMatches(splitActions *[]actionValue, parameters map[string]any) (matches []actionMatch) {
	// An action the compiler's target version has retired can't be compiled again, so the current look-alikes get the first say.
	// Ask LLM (retired when iOS 27 renamed the cloud models) scores higher than every Use Model action because it takes the model as an
	// argument, so without this an imported shortcut came back as code that fails the version check.
	matches = scoreSplitActions(currentActions(*splitActions), parameters)
	if len(matches) == 0 {
		// A shortcut made before the retirement may only resemble the retired actions, and those are still the closest answer.
		matches = scoreSplitActions(*splitActions, parameters)
	}
	return
}

func scoreSplitActions(splitActions []actionValue, parameters map[string]any) (matches []actionMatch) {
	for _, splitAction := range splitActions {
		var matchedParams, matchedValues, extra = scoreActionMatch(splitAction, splitAction.definition.parameters, parameters)
		if matchedParams == 0 {
			continue
		}

		matches = append(matches, actionMatch{
			params: matchedParams,
			values: matchedValues,
			extra:  extra,
			action: splitAction,
		})
	}
	return
}

// currentActions leaves out the actions whose version limit is below the version being compiled for.
func currentActions(splitActions []actionValue) (current []actionValue) {
	for _, splitAction := range splitActions {
		if splitAction.definition.maxVersion != 0 && splitAction.definition.maxVersion < iosVersion {
			continue
		}
		current = append(current, splitAction)
	}
	return
}

// competingMatches determines if the matches for this identifier have more values than 1 matching this action.
func competingMatches(matches []actionMatch) bool {
	var hasCompetingValues bool
	for _, match := range matches {
		if match.values > 1 {
			hasCompetingValues = true
			break
		}
	}
	if hasCompetingValues {
		return true
	}
	for _, match := range matches {
		if match.params > 1 {
			return true
		}
	}
	return false
}

func scoreActionMatch(splitAction actionValue, splitActionParams []parameterDefinition, parameters map[string]any) (matchedParams uint, matchedValues uint, extra uint) {
	var paramMatches, valueMatches = scoreActionParams(&splitActionParams, parameters)
	matchedParams += paramMatches
	matchedValues += valueMatches

	var splitActionAddParams []parameterDefinition
	if splitAction.definition.appendParamsFunc != nil {
		for key, value := range splitAction.definition.appendParamsFunc([]actionArgument{}) {
			// A fixed value that contradicts the shortcut rules the action out. Counting the key as a partial match let Toggle Silent Mode
			// (which Shortcuts leaves a stray state value on) lose to Turn On, which has one more key in common.
			if found, isPlain := parameters[key], reflect.TypeOf(value).Comparable(); isPlain && found != nil && found != value {
				if reflect.TypeOf(found).Kind() != reflect.Map {
					return 0, 0, 0
				}
			}
			if _, has := parameters[key]; !has {
				extra++
			}
			splitActionAddParams = append(splitActionAddParams, parameterDefinition{
				key:          key,
				defaultValue: value,
			})
		}
	}

	// Fixed values written in an action's definition count too. Use Model's four actions differ only in the WFLLMModel they write,
	// so without this nothing told them apart. Only text and booleans can rule an action out, since a number from a shortcut file
	// can come back as a different numeric type than the definition's.
	for key, value := range splitAction.definition.appendParams {
		if value == nil {
			continue
		}
		if found, hasKey := parameters[key]; hasKey && found != nil && reflect.TypeOf(found) == reflect.TypeOf(value) {
			var kind = reflect.TypeOf(value).Kind()
			if (kind == reflect.String || kind == reflect.Bool) && found != value {
				return 0, 0, 0
			}
		}
		if _, has := parameters[key]; !has {
			extra++
		}
		splitActionAddParams = append(splitActionAddParams, parameterDefinition{
			key:          key,
			defaultValue: value,
		})
	}

	var addParamMatches, addValueMatches = scoreActionAddParams(&splitActionAddParams, parameters)
	matchedParams += addParamMatches
	matchedValues += addValueMatches

	return
}

func scoreActionParams(splitActionParams *[]parameterDefinition, parameters map[string]any) (matchedParams uint, matchedValues uint) {
	for _, param := range *splitActionParams {
		if param.key == "" {
			continue
		}
		if value, found := parameters[param.key]; found {
			matchedParams++
			if len(param.enum) > 0 && slices.Contains(getEnum(param.enum), fmt.Sprintf("%s", value)) {
				matchedValues++
			}
			if param.defaultValue != nil {
				var defaultValue = fmt.Sprintf("%v", param.defaultValue)
				var rawValue = strings.Trim(decompValue(value), "\"")
				if defaultValue == rawValue && defaultValue != "" && rawValue != "" {
					matchedValues++
				}
			}
		}
	}
	return
}

func scoreActionAddParams(splitActionAddParams *[]parameterDefinition, parameters map[string]any) (matchedParams uint, matchedValues uint) {
	for _, param := range *splitActionAddParams {
		if param.key == "" {
			continue
		}
		if value, found := parameters[param.key]; found {
			matchedParams++

			var defaultValueType = reflect.TypeOf(param.defaultValue).Kind()
			var valueType = reflect.TypeOf(value).Kind()
			if defaultValueType == reflect.Map && valueType == reflect.Map {
				if maps.Equal(param.defaultValue.(map[string]interface{}), value.(map[string]interface{})) {
					matchedValues++
				}
			} else if reflect.TypeOf(param.defaultValue).Comparable() && reflect.TypeOf(value).Comparable() && param.defaultValue == value {
				// Comparing an array from a shortcut with == panics, so only values that can be compared are.
				matchedValues++
			}
		}
	}
	return
}

func decompActionCustom(actionCode *strings.Builder, matchedAction *actionDefinition, action *ShortcutAction) {
	var arguments = matchedAction.decomp(action)
	if len(arguments) == 0 {
		return
	}
	actionCode.WriteString(strings.Join(arguments, ", "))
}

func glueToChar(glue string) string {
	switch glue {
	case "New Lines":
		return "\n"
	case "Spaces":
		return " "
	case "Every Character":
		return ""
	default:
		return glue
	}
}

// getDefaultAction gets the default action from a slice of split actions.
func getDefaultAction(splitActions *[]actionValue) (action actionValue, found bool) {
	for _, splitAction := range *splitActions {
		if splitAction.definition.defaultAction {
			action = splitAction
			found = true
			return
		}
	}

	return
}

func printDecompDebug() {
	fmt.Println(ansi("##### DEBUG #####\n", red))

	fmt.Println("### VARIABLES ###")
	printVariables()
	fmt.Print("\n")

	fmt.Println("### VARIABLE UUIDs ###")
	fmt.Println(varUUIDs)
	fmt.Print("\n")

	fmt.Println("### CONSTANT UUIDs ###")
	fmt.Println(constUUIDs)
	fmt.Print("\n")

	fmt.Println("### UUIDS ###")
	for uuid, name := range uuids {
		fmt.Printf("%s | %s\n", uuid, name)
	}
	fmt.Print("\n")
}

func decompWarning(message string) {
	var linesLen = strings.Count(code.String(), "\n")
	fmt.Println(ansi("Warning:", orange, bold), fmt.Sprintf("%s (%s:%d:0)\n", message, filePath, linesLen+1))
}

func decompError(message string, action *ShortcutAction) {
	fmt.Println(ansi(fmt.Sprintf("Error: %s\n\n", message), red, bold))

	fmt.Println("Action identifier:", action.WFWorkflowActionIdentifier)
	lines = strings.Split(code.String(), "\n")
	var linesLen = len(lines)
	var lastWrittenLine = lines[linesLen-1]
	var prevWrittenLine = lines[linesLen-2]
	fmt.Printf("\nStopped while writing line %d:\n", linesLen)
	fmt.Printf("%s %s\n", ansi(fmt.Sprintf("%d |", linesLen-1), dim), ansi(prevWrittenLine, dim))
	fmt.Printf("%s %s\n", ansi(fmt.Sprintf("%d |", linesLen), dim), ansi(lastWrittenLine, red))

	os.Exit(1)
}
