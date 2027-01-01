/*
 * Copyright (c) Cherri
 *
 * Modified for Cherri Shortcuts by Stefan Hottel. First changed on 2026-10-12, last changed on 2027-01-01.
 */

package main

import (
	"encoding/json"
	"fmt"
	"math"
	"os"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"unicode"

	"github.com/electrikmilk/args-parser"
)

var idx int
var lines []string
var chars []rune
var char rune

var lineIdx int
var lineCharIdx int

type controlFlowGroup struct {
	identifier string
	groupType  tokenType
	uuid       string
}

var controlFlowGroups map[int]controlFlowGroup
var groupingIdx int

var isFirstCommentAction = true

// resetParse will take the current lines and merge them together to create new contents,
// then reset the chars and lines, then reset the parser cursor position.
// This is usually done when something modifies the contents of the file like functions or includes.
func resetParse() {
	contents = strings.Join(lines, "\n")
	chars = []rune(contents)
	lines = strings.Split(contents, "\n")
	firstChar()
	tokens = []token{}
}

type lineReference struct {
	start int
}

// Creates a lineReference with the current lineIdx.
func newLineReference() lineReference {
	return lineReference{start: lineIdx}
}

// replaceLines replaces lines starting at startLine to prevent something from being parsed twice.
func (lineRef *lineReference) replaceLines() {
	for i := lineRef.start; i <= lineIdx; i++ {
		lines[i] = ""
	}
}

func initParse() {
	if args.Using("debug") {
		fmt.Printf("Parsing %s...\n", filename)
	}
	variables = make(map[string]varValue)
	questions = make(map[string]*question)
	controlFlowGroups = make(map[int]controlFlowGroup)
	definitions = make(map[string]any)
	// Triggers are collected as the code is parsed, so a long-lived process (an app compiling many times) would
	// otherwise keep every earlier compile's triggers and write them into the next shortcut.
	automationTriggers = []AutomationTrigger{}
	originalContents = contents
	chars = []rune(contents)
	lines = strings.Split(contents, "\n")
	idx = -1
	advance()

	preParse()

	if args.Using("action") {
		handleActionSearch()
		os.Exit(0)
	}

	for char != -1 {
		parse()
	}
	if args.Using("debug") {
		printParsingDebug()
	}

	contents = ""
	originalContents = ""
	char = -1
	idx = -1
	lineIdx = 0
	lineCharIdx = -1
	actionIndex = 0
	chars = []rune{}
	lines = []string{}
	controlFlowGroups = map[int]controlFlowGroup{}
	groupingIdx = 0
	includes = []include{}

	if args.Using("debug") {
		fmt.Println(ansi("Done.", green) + "\n")
	}
}

func markBuiltins() {
	for _, action := range actions {
		action.builtin = true
	}
}

func preParse() {
	defineRawAction()
	markBuiltins()

	if pkg, found := loadPackage("info.plist"); found {
		currentPkg = pkg
		if args.Using("debug") {
			fmt.Println("current package:", currentPkg)
		}
		installPackages(currentPkg.Packages, false)
		includePackages()
	}

	includeBasicStandardActions()
	handleIncludes()

	handleImports()
	handleCopyPastes()
	handleActionDefinitions()
	handleFunctions()

	writeProcessed()
}

func writeProcessed() {
	if !args.Using("debug") {
		return
	}

	var path = fmt.Sprintf("%s%s_processed.cherri", relativePath, fileName())
	fmt.Printf("Writing processed version to %s...", path)

	var writeErr = os.WriteFile(path, []byte(contents), 0600)
	handle(writeErr)

	fmt.Println(ansi("Done.", green))
}

func printParsingDebug() {
	fmt.Println(ansi("### PARSING ###", bold) + "\n")

	lineReport("Current Line")

	fmt.Println(ansi("## TOKENS ##", bold))
	printTokens(tokens)
	fmt.Print("\n")

	printAutomationsDebug()

	fmt.Println(ansi("## DEFINITIONS ##", bold))
	fmt.Println("Name: " + workflowName)
	fmt.Println("Color:", iconColor)
	fmt.Printf("Glyph: %d\n", iconGlyph)
	fmt.Printf("Inputs: %v\n", inputs)
	fmt.Printf("Outputs: %v\n", outputs)
	fmt.Printf("Workflows: %v\n", definedWorkflowTypes)
	fmt.Printf("Quick Actions: %v\n", definedQuickActions)
	fmt.Printf("No Input: %v\n", noInput)
	if def, found := definitions["mac"]; found {
		fmt.Printf("macOS Only: %v\n", def)
	} else {
		fmt.Println("macOS Only: false")
	}
	fmt.Printf("Client Version: %s\n", clientVersion)
	fmt.Printf("iOS Version: %.1f\n", iosVersion)
	fmt.Print("\n")

	fmt.Println(ansi("## ENUMERATIONS ##", bold))
	fmt.Println(enumerations)
	fmt.Print("\n")

	fmt.Println(ansi("## REFERENCES ##", bold))
	fmt.Println(references)
	fmt.Print("\n")

	fmt.Println(ansi("## VARIABLES ##", bold))
	printVariables()
	fmt.Print("\n")

	fmt.Println(ansi("## MENUS ##", bold))
	fmt.Println(menus)
	fmt.Print("\n")

	fmt.Println(ansi("## IMPORT QUESTIONS ##", bold))
	fmt.Println(questions)
	fmt.Print("\n")
}

func parse() {
	switch {
	case char == ' ' || char == '\t' || char == '\n':
		advance()
	case commentAhead():
		// Only checked here, because the passes before this one also meet /* inside names and raw text.
		var startLine, startCol = lineIdx, lineCharIdx
		if !collectComment() {
			lineIdx, lineCharIdx = startLine, startCol
			parserError("This comment is never closed. End it with */")
		}
	case startOfLineTokenAhead(Question):
		collectQuestion()
	case startOfLineTokenAhead(Definition):
		advance()
		collectDefinition()
	case startOfLineTokenAhead(Trigger):
		advance()
		collectTrigger()
	case startOfLineTokenAhead(Reference):
		advance()
		collectEncodedReference()
	case isChar('@'):
		collectVariable(false)
	case wordAhead(Constant):
		advance()
		collectVariable(true)
	case tokenAhead(Repeat):
		collectRepeat("")
	case tokenAhead(RepeatWithEach):
		collectRepeatEach("")
	case wordAhead(Menu):
		collectMenu("")
	case wordAhead(Item):
		collectMenuItem()
	case wordAhead(If):
		collectConditionals("")
	case tokenAhead(RightBrace):
		collectEndStatement()
	case strings.Contains(lookAheadUntil(' '), "("):
		collectActionCall()
	default:
		parserError(fmt.Sprintf("Illegal character '%s'", string(char)))
	}
}

// reachable checks if the last token was a "stopper" and throws a warning if so,
// should only be run when we are about to parse a new statement.
func reachable() {
	var lastToken = getLastAddedToken()
	if lastToken.valueType != Action {
		return
	}
	var lastActionIdentifier = lastToken.value.(action).ident
	var stoppers = []string{"stop", "output", "mustOutput", "outputOrClipboard"}
	if slices.Contains(stoppers, lastActionIdentifier) {
		parserWarning(fmt.Sprintf("Dead actions: Statement appears to be unreachable or does not loop as %s() was called outside of conditional.", lastActionIdentifier))
	}
}

// getLastAddedToken returns the last token added.
func getLastAddedToken() token {
	if len(tokens) == 0 {
		return token{}
	}

	return tokens[len(tokens)-1]
}

// escaped reports whether the current character has a backslash in front of it that isn't itself escaped, so "a\\" ends at its last quote.
func escaped() bool {
	var backslashes int
	for i := idx - 1; i >= 0 && chars[i] == '\\'; i-- {
		backslashes++
	}

	return backslashes%2 == 1
}

func collectUntilIgnoreStrings(ch rune) string {
	var collected strings.Builder
	var insideString = false
	for char != -1 {
		if char == ch && !insideString {
			break
		}
		if char == '"' {
			if insideString {
				insideString = escaped()
			} else {
				insideString = true
			}
		}
		collected.WriteRune(char)
		advance()
	}

	return strings.Trim(collected.String(), " ")
}

// collectUntil advances ahead until the current character is `ch`,
// This should be used in cases where we are unsure how many characters
// will occur before we reach this character.
func collectUntil(ch rune) string {
	var collected strings.Builder
	for char != ch && char != -1 {
		collected.WriteRune(char)
		advance()
	}

	return strings.Trim(collected.String(), " ")
}

// lookAheadUntil does a pseudo string collection stopping when we reach `until` and returning the collected string.
func lookAheadUntil(until rune) string {
	var ahead strings.Builder
	var nextIdx = idx
	var nextChar rune
	for nextChar != until {
		if len(chars) <= nextIdx {
			break
		}

		nextChar = chars[nextIdx]
		ahead.WriteRune(chars[nextIdx])
		nextIdx++
	}

	return strings.Trim(ahead.String(), " \t\n")
}

func collectVariableValue(constant bool, valueType *tokenType, value *any) {
	collectValue(valueType, value, '\n')
	if *valueType == Question {
		parserError(fmt.Sprintf("Illegal reference to import question '%s'. Shortcuts does not support import questions as variable values.", *value))
	}

	var aheadOfValue = lookAheadUntil('\n')
	// Only what comes before a comment on the same line is part of the value.
	aheadOfValue, _, _ = strings.Cut(aheadOfValue, "//")
	aheadOfValue, _, _ = strings.Cut(aheadOfValue, "/*")
	if containsExpressionTokens(aheadOfValue) {
		collectExpression(valueType, value)
		return
	}
	if constant && (*valueType == Arr || *valueType == Variable) {
		parserError(fmt.Sprintf("Type %v values cannot be constants.", *valueType))
	}
}

func collectExpression(valueType *tokenType, value *any) {
	if !slices.Contains([]tokenType{Integer, Float, Variable}, *valueType) {
		parserError(fmt.Sprintf("Value of type '%s' not allowed in expression", *valueType))
	}
	if *valueType == Variable {
		var valueRef = *value
		*value = fmt.Sprintf("{%s}", makeVariableReferenceString(valueRef.(varValue)))
	} else {
		*value = plainNumber(*value)
	}
	*valueType = Expression

	for char != -1 && char != '\n' && !(char == '/' && (next(1) == '/' || next(1) == '*')) {
		collectExpressionValue(value)
	}
	*value = strings.TrimSpace(fmt.Sprintf("%s", *value))
}

func collectExpressionValue(value *any) {
	switch char {
	case ' ':
		fallthrough
	case '+':
		fallthrough
	case '-':
		fallthrough
	case '*':
		fallthrough
	case '/':
		fallthrough
	case '%':
		fallthrough
	case '(':
		fallthrough
	case ')':
		*value = fmt.Sprintf("%s%c", *value, char)
		advance()
		return
	}

	if intChar(char) {
		var intValueType tokenType
		var intValue any
		collectIntegerValue(&intValueType, &intValue)

		*value = fmt.Sprintf("%s%s", *value, plainNumber(intValue))
		return
	}

	var until = ' '
	var refType tokenType
	var refValue any
	var varRef = false
	if char == '@' {
		advance()
		varRef = true
	}
	// Anything that isn't part of a calculation used to be read over and over without moving on, which froze the compiler.
	if !unicode.IsLetter(char) && char != '_' {
		parserError(fmt.Sprintf("Unexpected '%s' in a calculation", string(char)))
	}
	collectReference(&refType, &refValue, &until, varRef)
	var reference, isVariable = refValue.(varValue)
	if !isVariable {
		parserError("A calculation can only use numbers and variables")
	}
	*value = fmt.Sprintf("%s{%s}", *value, makeVariableReferenceString(reference))
}

func collectValue(valueType *tokenType, value *any, until rune) {
	var ahead = lookAheadUntil(until)
	if ahead == "" {
		parserError("Value expected")
	}
	switch {
	case intChar(char):
		*valueType = Integer
		if strings.Contains(ahead, ".") {
			*valueType = Float
		}
		collectIntegerValue(valueType, value)
	case char == '"':
		collectStringValue(valueType, value)
	case char == '\'':
		advance()
		*valueType = RawString
		*value = collectRawString()
	case char == '[':
		advance()
		*valueType = Arr
		*value = collectArray()
	case char == '{':
		advance()
		*valueType = Dict
		*value = collectDictionary()
	case char == '(':
		*valueType = Integer
		*value = ""
		collectExpression(valueType, value)
	case char == '@':
		advance()
		collectReference(valueType, value, &until, true)
	case callAhead(Color):
		*valueType = Color
		collectColorValue(value)
	case callAhead(Quantity):
		*valueType = Quantity
		collectQtyValue(value)
	case wordAhead(True):
		*valueType = Bool
		*value = true
	case wordAhead(False):
		*valueType = Bool
		*value = false
	case wordAhead(Nil):
		*valueType = Nil
		advanceUntil(until)
	case strings.Contains(ahead, "("):
		collectActionValue(valueType, value)
	default:
		collectReference(valueType, value, &until, false)
	}
}

func collectColorValue(value *any) {
	advance()
	saveCurrentAction()

	currentAction.identifier = "color"
	currentAction.definition = actionDefinition{parameters: []parameterDefinition{
		{
			name:         "red",
			validType:    Float,
			defaultValue: 0.0,
			literal:      true,
		},
		{
			name:         "green",
			validType:    Float,
			defaultValue: 0.0,
			literal:      true,
		},
		{
			name:         "blue",
			validType:    Float,
			defaultValue: 0.0,
			literal:      true,
		},
		{
			name:         "alpha",
			validType:    Float,
			defaultValue: 1.0,
			literal:      true,
		},
	}}

	var parts = collectArguments()
	if len(parts) != 4 || slices.ContainsFunc(parts, func(part actionArgument) bool { return part.valueType != Float }) {
		parserError("A color needs four decimal numbers for red, green, blue and opacity, like color(1.0, 0.0, 0.0, 1.0)")
	}
	*value = parts

	if char == ')' {
		advance()
	}

	restoreCurrentAction()
}

func collectQtyValue(value *any) {
	advance()
	saveCurrentAction()

	currentAction.identifier = "qty"
	currentAction.definition = actionDefinition{parameters: []parameterDefinition{
		{
			name:      "value",
			validType: Integer,
		},
		{
			name:      "unit",
			validType: String,
			literal:   true,
		},
	}}

	var quantity = collectArguments()
	if len(quantity) != 2 || quantity[0].valueType == Nil || quantity[1].valueType == Nil {
		parserError("A quantity needs an amount and a unit, like qty(5, \"min\")")
	}
	*value = quantity

	if char == ')' {
		advance()
	}

	restoreCurrentAction()
}

func collectStringValue(valueType *tokenType, value *any) {
	advance()
	*valueType = String
	*value = collectString()

	var stringValue = fmt.Sprintf("%s", *value)
	if strings.ContainsAny(stringValue, "{}") {
		checkInlineVars(&stringValue)
	}
}

func collectActionValue(valueType *tokenType, value *any) {
	*valueType = Action
	var identifier = collectIdentifier()

	if _, found := functions[identifier]; found {
		*value = makeFunctionRef(&identifier)
		return
	}

	*value = collectAction(&identifier)
}

var checkInlineVarRegex = regexp.MustCompile(`\{(.*?)(?:\['(.*?)'])?(?:\.(.*?))?}`)

func checkInlineVars(value *string) {
	var matches = checkInlineVarRegex.FindAllStringSubmatch(*value, -1)
	if matches == nil {
		return
	}

	for _, match := range matches {
		if len(match) < 2 {
			continue
		}
		var identifier = match[1]

		if startsWith(Ask, identifier) {
			identifier = Ask
		}

		if startsWith("@", identifier) {
			identifier = strings.TrimPrefix(identifier, "@")
			// A constant doesn't need the @, but there is only one thing {@name} can mean then.
			if !validVariableReference(&identifier) && !validReference(identifier) {
				parserError(fmt.Sprintf("Undefined inline variable reference '%s'", identifier))
			}
			continue
		}

		if !validReference(identifier) {
			parserError(fmt.Sprintf("Undefined inline reference '%s'", identifier))
		}
	}
}

func collectReference(valueType *tokenType, value *any, until *rune, variable bool) {
	var reference = collectIdentifier()
	var getAs string
	var coerce string
	var prompt string
	var constant bool

	if !variable {
		if q, found := questions[reference]; found {
			if q.used {
				parserError(fmt.Sprintf("Multiple uses of import question '%s'. Import questions can only be used once in an action argument.", reference))
			}

			*valueType = Question
			*value = reference
			q.used = true
			return
		}

		if _, found := references[reference]; found {
			*valueType = Reference
			*value = reference
			return
		}

		if !validActionReference(&reference) && !validGlobalReference(&reference) {
			parserError(fmt.Sprintf("Undefined reference '%s'", reference))
		}

		if v, found := variables[reference]; found {
			constant = v.constant
		}

		if reference == "Ask" && char == ':' {
			advance()
			skipWhitespace()
			if char != '\'' {
				parserError(fmt.Sprintf("Expected prompt raw string ('), got: %c", char))
			}
			advance()
			prompt = collectRawString()
		}
	} else {
		reference = strings.TrimPrefix(reference, "@")
		if !validVariableReference(&reference) {
			parserError(fmt.Sprintf("Undefined variable reference '%s'", reference))
		}
	}

	if char == '[' {
		advance()
		if char != '\'' {
			parserError("Expected raw string for key.")
		}
		advance()
		var key = collectRawString()
		advanceUntil(']')
		advance()
		getAs = key
	}
	if char == '.' {
		advance()
		// A content item type is one word. Reading up to the next space or the end of the line took in the rest of a
		// calculation, or the lines after it, and dropped them.
		coerce = collectIdentifier()
	}

	isInputVariable(reference)

	*valueType = Variable
	*value = varValue{
		variableType: "Variable",
		valueType:    Variable,
		value:        reference,
		coerce:       coerce,
		getAs:        getAs,
		prompt:       prompt,
		constant:     constant,
	}
}

// insertReference adds a variable type parser token and adds the variable to the variables map.
// Does the equivalent of when we parse a variable from a file, but with the provided identifier, type, value, and if the variable is a constant.
func insertReference(identifier string, valueType tokenType, value any, constant bool) {
	tokens = append(tokens, token{
		typeof:    Variable,
		ident:     identifier,
		valueType: valueType,
		value:     value,
	})

	variables[identifier] = varValue{
		variableType: "Variable",
		valueType:    Variable,
		value:        value,
		constant:     constant,
	}
}

func collectEnumeration() {
	var lineRef = newLineReference()

	advance()

	var identifier = collectIdentifier()
	if enumerations[identifier] != nil {
		currentAction.definition.parameters = []parameterDefinition{
			{enum: identifier},
		}
		parserError(fmt.Sprintf("Duplicate enumeration '%s'\n\n%s", identifier, generateActionParamEnums(parameterDefinition{})))
	}

	advanceUntilExpect('{', 3)
	advance()
	skipWhitespace()

	if char != '\'' {
		parserError(fmt.Sprintf("Expected enumeration raw string ('), got: %c", char))
	}
	advance()

	var enumeration []string
	for char != '}' && char != -1 {
		var permutation = collectRawString()
		enumeration = append(enumeration, permutation)
		if char == ',' {
			advance()
		}
		skipWhitespace()
		if char == '\'' {
			advance()
		}
	}

	lineRef.replaceLines()

	enumerations[identifier] = enumeration
	advance()
}

func collectArguments() (arguments []actionArgument) {
	var params = currentAction.definition.parameters
	var paramsSize = len(params)
	var argIndex = 0
	var param parameterDefinition
	for {
		if char == ')' || char == -1 {
			break
		}
		if argIndex < paramsSize {
			param = params[argIndex]
		}
		var start = idx
		arguments = append(arguments, collectArgument(&argIndex, &param, &paramsSize))
		if idx == start {
			parserError(fmt.Sprintf("Unexpected '%s' in the arguments of %s()", string(char), currentAction.identifier))
		}
		argIndex++
	}
	return
}

func collectArgument(argIndex *int, param *parameterDefinition, paramsSize *int) (argument actionArgument) {
	if *argIndex == *paramsSize && !param.infinite {
		parserError(
			fmt.Sprintf("Too many arguments\n\n%s",
				generateActionDefinition(parameterDefinition{}, false),
			),
		)
	}
	if char == ',' {
		advance()
	}
	skipWhitespace()

	var valueType tokenType
	var value any
	collectValue(&valueType, &value, endOfNextArgument())

	skipWhitespace()

	argument = actionArgument{
		valueType: valueType,
		value:     value,
	}
	if !param.infinite && (valueType != Nil && value != nil) {
		checkArg(param, &argument)
	}
	return
}

func endOfNextArgument() (until rune) {
	until = ')'
	if strings.Contains(lookAheadUntil(')'), ",") {
		until = ','
	}
	return
}

// collectComment reads a comment and reports whether it was closed.
func collectComment() (closed bool) {
	var comment strings.Builder
	closed = true
	switch char {
	case '/':
		advance()
		comment.WriteString(collectUntil('\n'))
	case '*':
		closed = collectMultilineComment(&comment)
	}

	var commentStr = strings.Trim(comment.String(), " \n")
	tokens = append(tokens, token{
		typeof:    Comment,
		ident:     "",
		valueType: String,
		value:     commentStr,
	})

	return closed
}

func collectMultilineComment(comment *strings.Builder) (closed bool) {
	advance()
	for char != -1 {
		if char == '*' && next(1) == '/' {
			// Only the two closing characters. Whatever follows, a statement or a line break, still has to be read.
			advanceTimes(2)
			return true
		}
		comment.WriteRune(char)
		advance()
	}

	return false
}

// blankTrailingComments turns any comment after a directive's value into spaces, so "#define color red // or blue" is red.
// Spaces instead of nothing, so an error still points at the right column.
func blankTrailingComments() {
	var quoted bool
	for i := idx; i < len(chars) && chars[i] != '\n'; i++ {
		switch {
		case quoted && chars[i] == '\\':
			i++
		case chars[i] == '"':
			quoted = !quoted
		case quoted || chars[i] != '/' || i+1 >= len(chars):
			continue
		case chars[i+1] == '/':
			for ; i < len(chars) && chars[i] != '\n'; i++ {
				chars[i] = ' '
			}
			i--
		case chars[i+1] == '*':
			var end = i + 2
			for end < len(chars) && !(chars[end-1] == '*' && chars[end] == '/' && end > i+2) {
				end++
			}
			if end == len(chars) {
				parserError("This comment is never closed. End it with */")
			}

			var runsOn bool
			for ; i <= end; i++ {
				if chars[i] == '\n' {
					runsOn = true
					continue
				}
				chars[i] = ' '
			}
			// The directive ended with its own line.
			if runsOn {
				return
			}
			i--
		}
	}
}

// dropListBrackets takes the brackets off a list on the rest of this line, so ["Home", "Work"] reads as "Home", "Work".
// Nothing a directive takes has brackets of its own. What's taken out is made up for with spaces at the end, so the
// lines after it stay where they are.
func dropListBrackets() {
	// A directive can be the very last thing in the code.
	if idx >= len(chars) {
		return
	}

	var end = idx
	for end < len(chars) && chars[end] != '\n' {
		end++
	}

	var kept = make([]rune, 0, end-idx)
	var quoted bool
	for i := idx; i < end; i++ {
		switch {
		case quoted && chars[i] == '\\' && i+1 < end:
			kept = append(kept, chars[i])
			i++
		case chars[i] == '"':
			quoted = !quoted
		case !quoted && (chars[i] == '[' || chars[i] == ']'):
			continue
		}
		kept = append(kept, chars[i])
	}
	for len(kept) < end-idx {
		kept = append(kept, ' ')
	}
	copy(chars[idx:end], kept)
}

func collectVariable(constant bool) {
	reachable()

	var identifier = collectIdentifier()
	if identifier == "" {
		parserError("A variable needs a name")
	}
	availableIdentifier(&identifier)

	var valueType tokenType
	var value any
	var varType = Variable
	switch {
	case strings.Contains(lookAheadUntil('\n'), "="):
		collectVariableModifier(constant, &varType)

		if collectControlFlowOutput(&identifier, &constant) {
			return
		}

		collectVariableValue(constant, &valueType, &value)

		if valueType == Variable && value.(varValue).value == "Ask" {
			parserError("Ask global cannot be used as a variable value.")
		}
	case tokenAhead(Colon):
		if constant {
			parserError("Constants cannot be initialized without a value")
		}
		skipWhitespace()
		collectType(&valueType, &value, '\n')
	case constant:
		parserError("Constants must be initialized with a value.")
	}

	tokens = append(tokens, token{
		typeof:    varType,
		ident:     identifier,
		valueType: valueType,
		value:     value,
	})

	if varType != Variable {
		return
	}
	if _, found := variables[identifier]; !found {
		variables[identifier] = varValue{
			variableType: "Variable",
			valueType:    valueType,
			value:        value,
			constant:     constant,
		}
	}
}

func collectVariableModifier(constant bool, varType *tokenType) {
	advance()
	switch {
	case tokenAhead(AddTo):
		*varType = AddTo
	case tokenAhead(SubFrom):
		*varType = SubFrom
	case tokenAhead(MultiplyBy):
		*varType = MultiplyBy
	case tokenAhead(DivideBy):
		*varType = DivideBy
	case tokenAhead(Set):
	}
	if *varType != Variable && constant {
		parserError("Constants cannot be added to.")
	}
	advance()
}

func collectControlFlowOutput(identifier *string, constant *bool) (identified bool) {
	var controlFlowOutput bool

	switch {
	case wordAhead(If):
		collectConditionals(*identifier)
		controlFlowOutput = true
	case wordAhead(Menu):
		collectMenu(*identifier)
		controlFlowOutput = true
	case tokenAhead(Repeat):
		collectRepeat(*identifier)
		controlFlowOutput = true
	case tokenAhead(RepeatWithEach):
		collectRepeatEach(*identifier)
		controlFlowOutput = true
	}
	if controlFlowOutput {
		if !*constant {
			parserError("Control flow output must be a constant.")
		}
		return true
	}

	return false
}

func collectType(valueType *tokenType, value *any, until rune) {
	switch {
	case tokenAhead(String):
		*valueType = String
		*value = ""
	case tokenAhead(RawString):
		*valueType = RawString
		*value = ""
	case tokenAhead(Integer):
		*valueType = Integer
		*value = "0"
	case tokenAhead(Float):
		*valueType = Float
		*value = "0.0"
	case tokenAhead(Bool):
		*valueType = Bool
		*value = false
	case tokenAhead(Arr):
		*valueType = Arr
	case tokenAhead(Dict):
		*valueType = Dict
		*value = make(map[string]interface{})
	case tokenAhead(Variable):
		*valueType = Variable
	case tokenAhead(Color):
		*valueType = Color
	case tokenAhead(Date):
		*valueType = Date
	default:
		parserError(fmt.Sprintf("Unknown type '%s'\n\nAvailable types: \n- text\n- rawtext\n- number\n- float\n- bool\n- array\n- dictionary\n- variable\n- color\n- date", collectUntil(until)))
	}
}

func collectIdentifier() string {
	var identifier strings.Builder
	for char != -1 {
		if unicode.IsLetter(char) || unicode.IsDigit(char) || char == '_' {
			identifier.WriteRune(char)
			advance()
			continue
		}

		break
	}

	return identifier.String()
}

func collectDefinition() {
	// A name is free text, so // and /* can be part of it. Every other value ends where a comment starts.
	if tokenAhead(Name) {
		collectNameDefinition()
		return
	}
	blankTrailingComments()

	switch {
	case tokenAhead(Color):
		advance()
		collectColorDefinition()
	case tokenAhead(Glyph):
		advance()
		collectGlyphDefinition()
	case tokenAhead(Inputs):
		advance()
		collectTypeValues("content item", contentItems, &inputs)
	case tokenAhead(Outputs):
		advance()
		collectTypeValues("content item", contentItems, &outputs)
	case tokenAhead(From):
		advance()
		collectTypeValues("workflow", workflowTypes, &definedWorkflowTypes)
	case tokenAhead(NoInput):
		advance()
		collectNoInputDefinition()
	case tokenAhead(Mac):
		advance()
		collectBooleanDefinition("mac")
	case tokenAhead(QuickActions):
		advance()
		collectTypeValues("quick action", quickActions, &definedQuickActions)
	case tokenAhead(Version):
		collectVersionDefinition()
	}
}

func collectNameDefinition() {
	advance()
	workflowName = collectUntil('\n')
	if strings.Trim(workflowName, " \n\t") == "" {
		parserError("Expected name")
	}
}

func collectVersionDefinition() {
	var collectVersion = collectUntil('\n')
	if version, found := versions[collectVersion]; found {
		clientVersion = version
		iosVersion, _ = strconv.ParseFloat(collectVersion, 32)
	} else {
		var list = makeKeyList("Available versions:", versions, collectVersion)
		parserError(fmt.Sprintf("Invalid minimum version '%s'\n\n%s", collectVersion, list))
	}
}

func collectColorDefinition() {
	var collectColor = strings.ToLower(collectUntil('\n'))
	if color, found := colors[collectColor]; found {
		iconColor = color
		return
	}

	var colorNames = make([]string, 0, len(colors))
	for name := range colors {
		colorNames = append(colorNames, name)
	}

	var list = makeValueList("Available icon colors:", colorNames, collectColor)
	parserError(fmt.Sprintf("Invalid icon color '%s'\n\n%s", collectColor, list))
}

func collectTypeValues(typeName string, valueTypes map[string]string, slice *[]string) {
	if lookAheadUntil('\n') == "" {
		parserError("Expected type")
	}

	var list = valueList{name: fmt.Sprintf("%s type", typeName), mapList: &valueTypes}
	for _, definedType := range list.parseList('\n') {
		if slices.Contains(*slice, definedType) {
			continue
		}
		*slice = append(*slice, definedType)
	}
}

func collectGlyphDefinition() {
	var collectGlyph = collectUntil('\n')
	if glyph, found := glyphs[collectGlyph]; found {
		glyphInt, hexErr := strconv.ParseInt(fmt.Sprintf("%d", glyph), 10, 64)
		handle(hexErr)
		iconGlyph = glyphInt
	} else {
		if !args.Using("no-ansi") {
			fmt.Println(ansi("Build an icon for your Shortcut at https://glyphs.cherrilang.org/.", cyan))
			args.Args["glyph"] = collectGlyph
			glyphsSearch()
		}
		parserError(fmt.Sprintf("Invalid icon glyph '%s'", collectGlyph))
	}
}

func collectNoInputDefinition() {
	switch {
	case tokenAhead(StopWith):
		advanceTimes(2)
		var stopWithError = collectString()
		noInput = map[string]any{
			"Name": "WFWorkflowNoInputBehaviorShowError",
			"Parameters": map[string]string{
				"Error": stopWithError,
			},
		}
	case tokenAhead(AskFor):
		advance()
		var contentItemType = collectUntil('\n')
		if itemClass, found := contentItems[contentItemType]; found {
			noInput = map[string]any{
				"Name": "WFWorkflowNoInputBehaviorAskForInput",
				"Parameters": map[string]string{
					"ItemClass": itemClass,
				},
			}
		} else {
			var list = makeKeyList("Available content item types:", contentItems, itemClass)
			parserError(fmt.Sprintf("Invalid content item type '%s'\n\n%s", itemClass, list))
		}
	case tokenAhead(GetClipboard):
		noInput = map[string]any{
			"Name": "WFWorkflowNoInputBehaviorGetClipboard",
		}
	}
}

func collectBooleanDefinition(key string) {
	switch {
	case tokenAhead(True):
		definitions[key] = true
	case tokenAhead(False):
		definitions[key] = false
	default:
		parserError(fmt.Sprintf("Invalid value for boolean definition '%s'", key))
	}
}

var questions map[string]*question

type question struct {
	parameter    string
	actionIndex  int
	text         string
	defaultValue string
	used         bool
}

func collectQuestion() {
	advance()
	var identifier = collectIdentifier()
	if _, found := questions[identifier]; found {
		parserError(fmt.Sprintf("Duplicate declaration of import question '%s'.", identifier))
	}
	if validReference(identifier) {
		parserError(fmt.Sprintf("Import question conflicts with defined variable, constant or global '%s'.", identifier))
	}
	advance()

	if char != '"' {
		parserError("Expected question prompt string.")
	}
	advance()

	var text = collectString()
	advance()

	if char != '"' {
		parserError("Expected question default string value.")
	}
	advance()

	var defaultValue = collectString()
	questions[identifier] = &question{
		text:         text,
		defaultValue: defaultValue,
	}
}

func collectEncodedReference() {
	var identifier = collectIdentifier()
	if _, found := references[identifier]; found {
		parserError(fmt.Sprintf("Duplicate declaration of reference '%s'.", identifier))
	}
	if validReference(identifier) {
		parserError(fmt.Sprintf("Reference identifier conflicts with defined variable, constant or global '%s'.", identifier))
	}
	advance()

	var hash = collectUntil('\n')
	var ref, err = decodeReferenceHash(hash)
	if err != nil {
		parserError(fmt.Sprintf("Failed to decode reference hash: %v\n\nCollected hash: %s", err, hash))
	}
	references[identifier] = ref
}

// Shortcuts numbers a loop's Repeat Index or Repeat Item by how deep the loop is nested, counting both kinds of loop
// together: the outer loop's is plain ("Repeat Index"), the next one in is "Repeat Item 2" or "Repeat Index 2", and
// so on. repeatIndexDepth is that shared depth. repeatItemIndex is no longer used, but the test reset function
// still sets it, so it stays declared.
var repeatItemIndex = 1
var repeatIndexDepth = 1

func collectRepeat(identifier string) {
	reachable()
	var group = groupStatement(Repeat, &identifier)

	var index string
	if repeatIndexDepth > 1 {
		index = fmt.Sprintf(" %d", repeatIndexDepth)
	}
	var repeatIndexIdentifier = collectIdentifier()

	advance()
	if !tokenAhead(RepeatWithEach) {
		parserError(fmt.Sprintf("Expected `for`, got: %c", char))
	}

	if char == '{' {
		parserError("Expected number of times to repeat")
	}

	var timesType tokenType
	var timesValue any
	collectValue(&timesType, &timesValue, '{')
	advanceTimes(2)

	tokens = append(tokens,
		token{
			typeof:    Repeat,
			ident:     group.uuid,
			valueType: timesType,
			value:     timesValue,
		},
	)

	// `_` says the loop variable is not wanted, so no Set Variable is made for it. Making one anyway brought it
	// back on import as `@_ = ...`, which does not compile.
	if repeatIndexIdentifier != "_" {
		tokens = append(tokens, token{
			typeof:    Variable,
			ident:     repeatIndexIdentifier,
			valueType: Variable,
			value: varValue{
				valueType: Variable,
				value:     fmt.Sprintf("Repeat Index%s", index),
			},
		})

		variables[repeatIndexIdentifier] = varValue{
			variableType: "Variable",
			valueType:    Integer,
			value:        repeatIndexIdentifier,
			repeatItem:   true,
		}
	}

	repeatIndexDepth++
}

func collectRepeatEach(identifier string) {
	reachable()
	var group = groupStatement(RepeatWithEach, &identifier)

	var index string
	if repeatIndexDepth > 1 {
		index = fmt.Sprintf(" %d", repeatIndexDepth)
	}
	var repeatItemIdentifier = collectIdentifier()

	advance()
	if !tokenAhead(In) {
		parserError(fmt.Sprintf("Expected `in`, got: %c", char))
	}
	advance()

	if char == '{' {
		parserError("Expected value")
	}

	var iterableType tokenType
	var iterableValue any
	collectValue(&iterableType, &iterableValue, '{')
	advanceTimes(2)

	tokens = append(tokens,
		token{
			typeof:    RepeatWithEach,
			ident:     group.uuid,
			valueType: iterableType,
			value:     iterableValue,
		},
	)

	// `_` says the loop variable is not wanted, so no Set Variable is made for it. Making one anyway brought it
	// back on import as `@_ = ...`, which does not compile.
	if repeatItemIdentifier != "_" {
		tokens = append(tokens, token{
			typeof:    Variable,
			ident:     repeatItemIdentifier,
			valueType: Variable,
			value: varValue{
				valueType: Variable,
				value:     fmt.Sprintf("Repeat Item%s", index),
			},
		})

		variables[repeatItemIdentifier] = varValue{
			variableType: "Variable",
			valueType:    String,
			value:        repeatItemIdentifier,
			repeatItem:   true,
		}
	}

	repeatIndexDepth++
}

func collectConditionals(identifier string) {
	reachable()
	advance()

	var group = groupStatement(Conditional, &identifier)

	tokens = append(tokens, token{
		typeof:    Conditional,
		ident:     group.uuid,
		valueType: If,
		value:     collectConditionList(),
	})
}

// collectConditionList collects the comparisons of an if or else if statement up to and past its opening brace.
func collectConditionList() WFConditions {
	var conditions WFConditions
	conditions.WFActionParameterFilterPrefix = -1
	for char != 1 && char != '{' {
		var conditional = collectConditional()

		collectFilterPrefix(&conditions)
		conditions.conditions = append(conditions.conditions, conditional)
	}

	advance()

	return conditions
}

func collectFilterPrefix(wfConditions *WFConditions) {
	var ahead = lookAheadUntil(' ')
	if !containsTokens(&ahead, And, Or) {
		return
	}

	var collectedFilterPrefix tokenType
	switch {
	case tokenAhead(And):
		collectedFilterPrefix = And
	case tokenAhead(Or):
		collectedFilterPrefix = Or
	}

	if wfConditions.WFActionParameterFilterPrefix != -1 &&
		wfConditions.WFActionParameterFilterPrefix != conditionFilterPrefixes[collectedFilterPrefix] {
		var initLogicOperator = convertFilterPrefix(wfConditions.WFActionParameterFilterPrefix)
		parserError(fmt.Sprintf("Due to limitations in Shortcuts, only the initially set logical operator '%s' is allowed for all other comparisons.", initLogicOperator))
	}

	skipWhitespace()

	if wfConditions.WFActionParameterFilterPrefix == -1 {
		wfConditions.WFActionParameterFilterPrefix = conditionFilterPrefixes[collectedFilterPrefix]
	}
}

func convertFilterPrefix(filterPrefix int) string {
	switch filterPrefix {
	case conditionFilterPrefixes[And]:
		return "&&"
	case conditionFilterPrefixes[Or]:
		return "||"
	}
	return "||"
}

func collectConditional() (conditional condition) {
	if isChar('!') {
		conditional.condition = conditions[Empty]
	} else {
		conditional.condition = conditions[Any]
	}

	var variableOneType tokenType
	var variableOneValue any
	collectValue(&variableOneType, &variableOneValue, ' ')
	if _, isVariable := variableOneValue.(varValue); !isVariable {
		parserError("The first part of a condition has to be a variable or a constant. Put the value in one first")
	}
	conditional.arguments = append(conditional.arguments, actionArgument{
		valueType: variableOneType,
		value:     variableOneValue,
	})

	skipWhitespace()

	var ahead = lookAheadUntil(' ')
	if containsTokens(&ahead, And, Or) {
		return
	}

	if char != '{' {
		var collectConditional = collectUntil(' ')
		var collectConditionalToken = tokenType(collectConditional)
		if condition, found := conditions[collectConditionalToken]; found {
			conditional.condition = condition
			checkConditionalTypes(&collectConditionalToken, variableOneType, variableOneValue)
		} else {
			parserError(fmt.Sprintf("Invalid conditional '%s'", collectConditional))
		}

		skipWhitespace()

		if char == '{' || char == '&' || char == '|' {
			return
		}

		var variableTwoType tokenType
		var variableTwoValue any
		collectValue(&variableTwoType, &variableTwoValue, ' ')
		conditional.arguments = append(conditional.arguments, actionArgument{
			valueType: variableTwoType,
			value:     variableTwoValue,
		})

		skipWhitespace()

		if char != '{' && char != '&' && char != '|' {
			var variableThreeType tokenType
			var variableThreeValue any

			collectValue(&variableThreeType, &variableThreeValue, '{')
			conditional.arguments = append(conditional.arguments, actionArgument{
				valueType: variableThreeType,
				value:     variableThreeValue,
			})
			skipWhitespace()
		}
	}

	return
}

func checkConditionalTypes(conditional *tokenType, variableType tokenType, value any) {
	if variableType == Variable {
		var variable = value.(varValue)
		variableType = variable.valueType
		var variableValue, found = getVariableValue(variable.value.(string))
		if found && variableValue.valueType != Variable {
			variableType = variableValue.valueType
		}
		if variableType == Action {
			if a, ok := variableValue.value.(action); ok && a.def != nil {
				variableType = a.def.outputType
			}
		}
		if variable.coerce != "" {
			variableType = tokenType(variable.coerce)
		}
	}
	if variableType == Expression {
		variableType = Integer
	}

	// A generic variable, or an action with no declared output type, could hold anything. Shortcuts settles that when
	// it runs, so only a type that is definitely wrong for the comparison is an error. Decompiled shortcuts compare
	// action results like this all the time.
	if variableType == Variable || variableType == "" {
		return
	}

	if len(allowedConditionalTypes[*conditional]) != 0 && !slices.Contains(allowedConditionalTypes[*conditional], variableType) {
		parserError(
			fmt.Sprintf("Invalid type '%s' for conditional '%s'\nAllowed types: %s",
				variableType,
				*conditional,
				allowedConditionalTypes[*conditional],
			),
		)
	}
}

func collectMenu(identifier string) {
	if len(menus) == 0 {
		menus = make(map[string][]varValue)
	}

	reachable()
	advance()
	var group = groupStatement(Menu, &identifier)

	var promptType tokenType
	var promptValue any
	collectValue(&promptType, &promptValue, '{')
	advanceUntil('{')
	advance()

	menus[group.uuid] = []varValue{}
	tokens = append(tokens, token{
		typeof:    Menu,
		ident:     group.uuid,
		valueType: promptType,
		value:     promptValue,
	})
}

func collectMenuItem() {
	advance()
	if _, ok := controlFlowGroups[groupingIdx]; !ok {
		parserError("Item has no starting menu statement.")
	}
	var group = controlFlowGroups[groupingIdx]

	var itemType tokenType
	var itemValue any
	collectValue(&itemType, &itemValue, ':')
	advanceUntil(':')
	advance()

	if len(menus[group.uuid]) > 0 && group.identifier == "" {
		addNothing()
	}

	menus[group.uuid] = append(menus[group.uuid], varValue{
		valueType: itemType,
		value:     itemValue,
	})

	tokens = append(tokens,
		token{
			typeof:    Item,
			ident:     group.uuid,
			valueType: itemType,
			value:     itemValue,
		},
	)
}

func collectEndStatement() {
	advance()

	if tokenAhead(Else) {
		advance()
		if _, ok := controlFlowGroups[groupingIdx]; !ok {
			parserError("Else has no starting if statement.")
		}
		if tokenAhead(If) {
			// Otherwise If is a part of its If statement and not an action of its own, added in iOS 27.
			if iosVersion < 27 {
				parserError(fmt.Sprintf("'else if' is not available in set minimum version '%.1f'", math.Ceil(iosVersion)))
			}
			advance()
			tokens = append(tokens, token{
				typeof:    Conditional,
				ident:     controlFlowGroups[groupingIdx].uuid,
				valueType: ElseIf,
				value:     collectConditionList(),
			})
			return
		}
		tokens = append(tokens, token{
			typeof:    Conditional,
			ident:     controlFlowGroups[groupingIdx].uuid,
			valueType: Else,
			value:     nil,
		})
		tokenAhead(LeftBrace)
		return
	}

	if _, ok := controlFlowGroups[groupingIdx]; !ok {
		parserError("Ending has no starting statement.")
	}

	var controlFlowGroup = controlFlowGroups[groupingIdx]
	if controlFlowGroup.groupType == Repeat || controlFlowGroup.groupType == RepeatWithEach {
		repeatIndexDepth--
		reachable()
	}

	if controlFlowGroup.identifier == "" {
		addNothing()
	}

	variables[controlFlowGroup.identifier] = varValue{
		constant: true,
	}

	tokens = append(tokens, token{
		typeof:    controlFlowGroup.groupType,
		ident:     controlFlowGroup.uuid,
		valueType: EndClosure,
		value:     controlFlowGroup.identifier,
	})
	groupingIdx--
	addNothing()
}

// groupStatement creates a grouping UUID for a statement and adds to the statement groupings.
func groupStatement(groupType tokenType, identifier *string) controlFlowGroup {
	groupingIdx++
	controlFlowGroups[groupingIdx] = controlFlowGroup{
		uuid:       createUUID(identifier),
		identifier: *identifier,
		groupType:  groupType,
	}

	return controlFlowGroups[groupingIdx]
}

// addNothing helps reduce memory usage by not passing anything to the next action.
func addNothing() {
	var lastToken = getLastAddedToken()
	if lastToken.typeof == Action && lastToken.ident == "nothing" {
		return
	}

	tokens = append(tokens, token{
		typeof:    Action,
		ident:     "nothing",
		valueType: Action,
		value:     makeActionValue("nothing", []actionArgument{}),
	})
}

func intChar(ch rune) bool {
	return (ch >= '0' && ch <= '9') || ch == '-' || ch == '.'
}

func collectInteger() string {
	var collection strings.Builder
	for intChar(char) {
		collection.WriteRune(char)
		advance()
	}

	return collection.String()
}

// plainNumber writes a number the way a person would. Go turns large decimals into 1e+06.
func plainNumber(value any) string {
	if number, isFloat := value.(float64); isFloat {
		return strconv.FormatFloat(number, 'f', -1, 64)
	}

	return fmt.Sprintf("%v", value)
}

func collectIntegerValue(valueType *tokenType, value *any) {
	var integerString = collectInteger()
	if *valueType == Integer {
		var integer, convErr = strconv.Atoi(integerString)
		if convErr != nil {
			parserError(fmt.Sprintf("'%s' is not a number Cherri can read", integerString))
		}

		*value = integer
	} else {
		var float, floatErr = strconv.ParseFloat(integerString, 64)
		if floatErr != nil {
			parserError(fmt.Sprintf("'%s' is not a number Cherri can read", integerString))
		}

		*value = float
	}
}

func collectString() string {
	var collection strings.Builder
	for char != -1 {
		if char == '\\' {
			switch next(1) {
			case '"':
				collection.WriteRune('"')
			case 'n':
				collection.WriteRune('\n')
			case 't':
				collection.WriteRune('\t')
			case 'r':
				collection.WriteRune('\r')
			case '\\':
				collection.WriteRune('\\')
			default:
				collection.WriteRune(next(1))
			}
			advanceTimes(2)
			continue
		} else if char == '"' {
			break
		}

		collection.WriteRune(char)
		advance()
	}
	advance()

	return collection.String()
}

func collectRawString() string {
	var collection strings.Builder
	for char != -1 {
		if char == '\\' && next(1) == '\'' {
			collection.WriteRune('\'')
			advanceTimes(2)
			continue
		}
		if char == '\'' {
			break
		}

		collection.WriteRune(char)
		advance()
	}
	advance()

	return collection.String()
}

func collectArray() (array interface{}) {
	var rawJSON = "{\"array\":[" + collectUntilIgnoreStrings(']') + "]}"
	if err := json.Unmarshal([]byte(rawJSON), &array); err != nil {
		if args.Using("debug") {
			fmt.Println(ansi("\n### COLLECTED ARRAY ###", bold))
			fmt.Println(rawJSON)
			fmt.Print("\n")
		}
		parserError(fmt.Sprintf("JSON array error: %s", err))
	}
	array = array.(map[string]interface{})["array"]
	advance()
	return
}

func collectDictionary() (dictionary interface{}) {
	if char == '}' {
		advance()
		return
	}
	var rawJSON = "{" + collectObject() + "}"
	if args.Using("debug") {
		fmt.Println(ansi("\n\n### COLLECTED DICTIONARY ###", bold))
		fmt.Println(rawJSON)
		fmt.Print("\n")
	}
	if err := json.Unmarshal([]byte(rawJSON), &dictionary); err != nil {
		parserError(fmt.Sprintf("JSON error: %s", err))
	}
	return
}

// endOfPassage finds where the comment or raw text starting at the current character ends. It returns the current position when neither starts here.
func endOfPassage() int {
	var closing string
	var from = idx + 2
	switch {
	case char == '/' && next(1) == '/':
		closing = "\n"
	case char == '/' && next(1) == '*':
		closing = "*/"
	case char == '\'':
		closing = "'"
		from = idx + 1
	default:
		return idx
	}

	for i := from; i < len(chars); i++ {
		if closing == "'" && chars[i] == '\\' {
			i++
			continue
		}
		if strings.HasPrefix(string(chars[i:min(i+2, len(chars))]), closing) {
			// The line break itself isn't part of a // comment.
			if closing == "\n" {
				return i
			}
			return i + len(closing)
		}
	}

	return len(chars)
}

func collectObject() string {
	var jsonStr strings.Builder
	var innerObjectDepth = 0
	var insideString = false
	for char != -1 {
		// A brace in a comment or in raw text isn't one of the object's braces.
		if !insideString {
			if end := endOfPassage(); end > idx {
				for idx < end && char != -1 {
					jsonStr.WriteRune(char)
					advance()
				}
				continue
			}
		}
		if char == '"' {
			if insideString {
				if !escaped() {
					insideString = false
				}
			} else {
				insideString = true
			}
		}
		if !insideString {
			if char == '{' {
				innerObjectDepth++
			} else if char == '}' {
				if innerObjectDepth == 0 {
					break
				}
				innerObjectDepth--
			}
		}
		jsonStr.WriteRune(char)
		advance()
	}
	advance()

	return jsonStr.String()
}

func collectActionCall() {
	reachable()
	var identifier = collectIdentifier()
	if _, found := functions[identifier]; found {
		tokens = append(tokens, token{
			typeof:    Action,
			ident:     "runSelf",
			valueType: Action,
			value:     makeFunctionRef(&identifier),
		})
		actionIndex++
		return
	}

	var value = collectAction(&identifier)

	if identifier == "comment" && usingFunctions && isFirstCommentAction {
		isFirstCommentAction = false
		tokens = append([]token{{
			typeof:    Action,
			ident:     identifier,
			valueType: Action,
			value:     value,
		}}, tokens...)
		return
	}

	tokens = append(tokens, token{
		typeof:    Action,
		ident:     identifier,
		valueType: Action,
		value:     value,
	})
	actionIndex++
}

func collectAction(identifier *string) (value action) {
	if _, found := actions[*identifier]; !found {
		checkMissingStandardInclude(identifier, true)
		args.Args["action"] = *identifier
		actionsSearch()
		parserError(fmt.Sprintf("Undefined action '%s()'", *identifier))
	}
	advance()
	setCurrentAction(*identifier, actions[*identifier])

	var arguments = collectArguments()
	currentAction.arguments = arguments

	checkAction()
	value = makeActionValue(*identifier, arguments)

	advance()
	value.filter = collectWhereClause(*identifier)
	return
}

// advance advances the character cursor.
func advance() {
	if char == '\n' {
		lineCharIdx = 0
		lineIdx++
	} else {
		lineCharIdx++
	}

	idx++
	if len(chars) <= idx {
		char = -1
		return
	}
	char = chars[idx]
}

// advanceTimes advances the character cursor by `times`.
func advanceTimes(times int) {
	for i := 0; i < times; i++ {
		advance()
	}
}

// advanceUntil advances the character cursor until we reach `ch`.
func advanceUntil(ch rune) {
	for char != ch && char != -1 {
		advance()
	}
}

// advanceUntilExpect advances the character cursor until we reach `ch`.
// However, it expects to reach this character by no more than `maxAdvances` advances and throws a parser error if it doesn't.
func advanceUntilExpect(ch rune, maxAdvances int) {
	var advances int
	for char != ch && char != -1 {
		if advances > maxAdvances {
			parserError(fmt.Sprintf("Expected %c", ch))
		}
		advances++
		advance()
	}
}

// If char is tokenChar, advance.
func isChar(tokenChar rune) bool {
	if char != tokenChar {
		return false
	}
	advance()
	return true
}

func commentAhead() bool {
	var nextChar = next(1)
	return isChar('/') && (nextChar == '/' || nextChar == '*')
}

// nameDefinitionAhead reports whether this line sets the Shortcut's name. The passes before the parser skip it, because a name is free text: the apostrophe in "Stefan's Shortcut" would start raw text and hide every function under it.
func nameDefinitionAhead() bool {
	return lineCharIdx == 0 && char == '#' && strings.HasPrefix(lookAheadUntil('\n'), "#define name ")
}

func startOfLineTokenAhead(token tokenType) bool {
	return lineCharIdx == 0 && tokenAhead(token)
}

func tokenAhead(token tokenType) bool {
	var tokenLen = len(token)
	for i, tokenChar := range token {
		if (i == 0 && unicode.ToLower(char) != tokenChar) || next(i) != tokenChar {
			return false
		}
	}

	advanceTimes(tokenLen)
	return true
}

// wordAhead is tokenAhead for a whole word, so a constant named trueList isn't read as true, or a function named iffy as if.
func wordAhead(token tokenType) bool {
	var after = next(len(token))
	if unicode.IsLetter(after) || unicode.IsDigit(after) || after == '_' {
		return false
	}

	return tokenAhead(token)
}

// callAhead is tokenAhead for something written like a call, so a constant named colors isn't read as color(...).
func callAhead(token tokenType) bool {
	return next(len(token)) == '(' && tokenAhead(token)
}

func containsExpressionTokens(str string) bool {
	return containsTokens(&str, Plus, Minus, Multiply, Divide, Modulus, LeftParen, RightParen)
}

func containsTokens(str *string, v ...tokenType) bool {
	for _, aheadToken := range v {
		if strings.Contains(*str, string(aheadToken)) {
			return true
		}
	}
	return false
}

func next(mov int) rune {
	return seek(&mov, false)
}

func prev(mov int) rune {
	return seek(&mov, true)
}

func seek(mov *int, reverse bool) rune {
	var nextChar = idx
	if reverse {
		nextChar -= *mov
	} else {
		nextChar += *mov
	}

	return getChar(nextChar)
}

func getChar(atIndex int) rune {
	if atIndex < 0 {
		return -1
	}
	if len(chars) > atIndex {
		return chars[atIndex]
	}
	return -1
}

func firstChar() {
	lineIdx = 0
	lineCharIdx = -1
	idx = -1
	advance()
}

func skipWhitespace() {
	for char == ' ' || char == '\t' || char == '\n' {
		advance()
	}
}

func skipInlineWhitespace() {
	for char == ' ' || char == '\t' {
		advance()
	}
}

func printVariables() {
	for identifier, v := range variables {
		if v.constant {
			fmt.Print("const ")
		} else {
			fmt.Print("@")
		}
		fmt.Print(identifier)

		if v.getAs != "" {
			fmt.Printf("[%s]", v.getAs)
		}
		if v.coerce != "" {
			fmt.Printf(".%s", v.coerce)
		}
		if v.variableType != "Variable" {
			fmt.Printf(" (%s)", v.variableType)
		}
		if v.value != nil {
			fmt.Printf(" = %s", v.value)
		}
		if string(v.valueType) != "" {
			fmt.Printf(" (%s)", v.valueType)
		}
		if v.repeatItem {
			fmt.Print(" (repeat item var)")
		}
		fmt.Print("\n")
	}
}

func printTokens(tokens []token) {
	var size = len(tokens)
	var pad = len(fmt.Sprintf("%d", size))
	for i, token := range tokens {
		var idx = i + 1
		var spaces = pad - len(fmt.Sprintf("%d", idx))
		fmt.Printf("%s%d | %s\n", strings.Repeat(" ", spaces), idx, token)
	}
}

func parserWarning(message string) {
	var errorFilename, errorLine, errorCol = delinquentFile()
	var warning = fmt.Sprintf("%s %s", ansi("\nWarning:", yellow, bold), message)

	if !args.Using("no-ansi") {
		warning += fmt.Sprintf(" %s:%d:%d", errorFilename, errorLine, errorCol)
	} else {
		warning += fmt.Sprintf(" (%d:%d)", errorLine, errorCol)
	}

	fmt.Println(warning + "\n")
}

// valueList represents a list of values to parse, with built-in validation.
type valueList struct {
	name   string // name for the type of values (lowercase)
	plural string // plural form of name to use (optional)

	// either list or mapList can be set, but not both
	list    *[]string
	mapList *map[string]string

	values []string // collected values
}

// parseList reads one or more comma-separated values up to `until`, validating
// each as soon as it's collected so a bad value is reported where it sits
// rather than after the cursor has already skipped past the whole list.
func (v *valueList) parseList(until rune) []string {
	if v.plural == "" {
		v.plural = fmt.Sprintf("%ss", v.name)
	}

	for {
		var stop = until
		if strings.Contains(lookAheadUntil(until), ",") {
			stop = ','
		}

		var collectedValue = strings.TrimSpace(collectUntil(stop))
		v.validate(&collectedValue)

		if v.mapList != nil {
			collectedValue = (*v.mapList)[collectedValue]
		}
		v.values = append(v.values, collectedValue)

		if char != ',' {
			break
		}
		advance()
	}

	return v.values
}

// parse reads a single validated value. Indexing [0] is safe because
// parseList never returns without appending at least once; an invalid value
// terminates the program in validate before parseList can return.
func (v *valueList) parse(until rune) string {
	return v.parseList(until)[0]
}

func (v *valueList) validate(value *string) {
	var match bool
	if v.mapList != nil {
		_, match = (*v.mapList)[*value]
	} else {
		match = slices.Contains(*v.list, *value)
	}

	if match {
		return
	}

	var list string
	if v.mapList != nil {
		list = makeKeyList(fmt.Sprintf("Available %s:", v.plural), *v.mapList, *value)
	} else {
		list = makeValueList(fmt.Sprintf("Available %s:", v.plural), *v.list, *value)
	}

	parserError(fmt.Sprintf("Invalid %s '%s'\n\n%s", v.name, *value, list))
}

func makeKeyList(title string, list map[string]string, value string) string {
	var keys = make([]string, 0, len(list))
	for key := range list {
		keys = append(keys, key)
	}

	return makeValueList(title, keys, value)
}

func makeValueList(title string, list []string, value string) string {
	var formattedList strings.Builder
	formattedList.WriteString("\033[0m")
	formattedList.WriteString(ansi(fmt.Sprintf("%s\n", title), yellow, italic, bold))
	for _, item := range list {
		var matchedItem = item
		var matched, result = matchString(&item, &value)
		if matched {
			matchedItem = result
		}
		formattedList.WriteString(fmt.Sprintf("- %s\n", matchedItem))
	}
	formattedList.WriteString("\033[0m")

	return formattedList.String()
}

func parserError(message string) {
	lines = strings.Split(contents, "\n")
	var errorFilename, errorLine, errorCol = delinquentFile()

	if args.Using("no-ansi") {
		fmt.Printf("Error: %s (%d:%d)\n", message, errorLine, errorCol)
		os.Exit(1)
	}

	excerptError(message, errorFilename, errorLine, errorCol)

	if args.Using("debug") {
		panicDebug(nil)
	} else {
		os.Exit(1)
	}
}

// excerptError prints the error message followed by a colored excerpt of the source around it, underlining the offending character.
func excerptError(message string, errorFilename string, errorLine int, errorCol int) {
	fmt.Printf("\n%s\n", ansi(message, red, bold))
	fmt.Printf("\n%s%s:%d:%d\n", ansi("----- ", dim), errorFilename, errorLine, errorCol)

	if len(lines) > (lineIdx-1) && errorLine != 1 {
		fmt.Println(ansi(fmt.Sprintf("%d | %s", errorLine-1, lines[lineIdx-1]), dim))
	}

	if len(lines) > lineIdx {
		var currentLine strings.Builder
		currentLine.WriteString(fmt.Sprintf("%d | ", errorLine))
		for c, chr := range strings.Split(lines[lineIdx], "") {
			if c == lineCharIdx {
				currentLine.WriteString(ansi(chr, underline))
			} else {
				currentLine.WriteString(chr)
			}
		}
		fmt.Println(ansi(currentLine.String(), red, bold))
	}

	var spaces = strings.Repeat(" ", lineCharIdx+4)
	fmt.Println(ansi(fmt.Sprintf("%s^", spaces), red))

	if len(lines) > (lineIdx + 1) {
		fmt.Print(ansi(fmt.Sprintf("%d | %s\n-----\n\n", errorLine+1, lines[lineIdx+1]), dim))
	}
}
