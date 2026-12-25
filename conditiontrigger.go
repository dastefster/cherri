package main

import (
	"fmt"
	"regexp"
	"strings"
)

// The Email and Message triggers, which Shortcuts stores the same way: a table of conditions that all have to match.
//
//	#trigger email sender "a@example.com", "b@example.com" [subject "text"] [account "label" "id"] [recipient "c@example.com"]
//	#trigger email subject "text" [sender "a@example.com"] [account "label" "id"] [recipient "c@example.com"]
//	#trigger message sender "+1 555 555 0100", "a@example.com" [contains "text"]
//	#trigger message contains "text" [sender "+1 555 555 0100"]
//
// The first condition is the trigger's main one, the others narrow it.
// Shortcuts knows an account by an ID from the phone it was picked on, so only an import writes that one.

type triggerCondition struct {
	word     string
	property string
	// Shortcuts' numbers for "is" (0) and "contains" (1).
	operator int
	// main conditions can start the line. Any of them can follow one.
	main bool
}

type conditionTrigger struct {
	parameter string
	// Where a sender or recipient sits in a condition's values.
	contactKey string
	// Whether a phone number is an address too.
	phones     bool
	conditions []triggerCondition
	example    string
}

var conditionTriggers = map[string]conditionTrigger{
	"email": {
		parameter:  "WFEmailConditions",
		contactKey: "Email",
		example:    `#trigger email sender "name@example.com" subject "Invoice"`,
		conditions: []triggerCondition{
			{word: "sender", property: "Sender", operator: 0, main: true},
			{word: "subject", property: "Subject", operator: 1, main: true},
			{word: "account", property: "Account", operator: 0},
			{word: "recipient", property: "Recipient", operator: 0},
		},
	},
	"message": {
		parameter:  "WFMessageConditions",
		contactKey: "Sender",
		phones:     true,
		example:    `#trigger message sender "+1 555 555 0100" contains "lunch"`,
		conditions: []triggerCondition{
			{word: "sender", property: "Sender", operator: 0, main: true},
			{word: "contains", property: "Message", operator: 1, main: true},
		},
	},
}

// A quoted string, a bare word, the comma between two of them, or a quote that was never closed.
var triggerWords = regexp.MustCompile(`"(?:[^"\\]|\\.)*"|,|[^\s",]+|"`)

var threeDigits = regexp.MustCompile(`\d\D*\d\D*\d`)

func quotedWord(word string) bool {
	return len(word) > 1 && strings.HasPrefix(word, `"`) && strings.HasSuffix(word, `"`)
}

func unquoteWord(word string) string {
	return strings.NewReplacer(`\\`, `\`, `\"`, `"`).Replace(word[1 : len(word)-1])
}

func quoteWord(value string) string {
	return `"` + strings.NewReplacer(`\`, `\\`, `"`, `\"`).Replace(value) + `"`
}

func (trigger conditionTrigger) words(include func(triggerCondition) bool) string {
	var words []string
	for _, condition := range trigger.conditions {
		if include(condition) {
			words = append(words, condition.word)
		}
	}
	var last = len(words) - 1

	return strings.Join(words[:last], ", ") + " or " + words[last]
}

func (trigger conditionTrigger) accepts(address string) bool {
	if strings.Contains(address, "@") {
		return !strings.ContainsAny(address, " \t\r\n")
	}

	return trigger.phones && threeDigits.MatchString(address)
}

// conditionTriggerParams turns what follows "#trigger email" or "#trigger message" into the stored parameters.
func conditionTriggerParams(name string, line string) map[string]any {
	var trigger = conditionTriggers[name]
	var fail = func(problem string) {
		parserError(problem + "\n\nWrite it like: " + trigger.example)
	}

	var words = triggerWords.FindAllString(line, -1)
	var next = func(what string) string {
		if len(words) == 0 || !quotedWord(words[0]) {
			fail(fmt.Sprintf("Expected %s in quotes", what))
		}
		var value = unquoteWord(words[0])
		words = words[1:]
		return value
	}
	var nextAddress = func() string {
		var kind = "an email address"
		if trigger.phones {
			kind = "a phone number or email address"
		}
		var address = next(kind)
		if !trigger.accepts(address) {
			fail(fmt.Sprintf("'%s' isn't %s", address, kind))
		}
		return address
	}

	var conditions []map[string]any
	var used = make(map[string]bool)
	for len(words) > 0 {
		var word = words[0]
		words = words[1:]

		var condition triggerCondition
		for _, known := range trigger.conditions {
			if known.word == word {
				condition = known
			}
		}
		if condition.word == "" {
			if word == "," {
				fail("Only sender takes a list")
			}
			fail(fmt.Sprintf("Expected %s, got '%s'", trigger.words(func(triggerCondition) bool { return true }), word))
		}
		if used[word] {
			fail(fmt.Sprintf("'%s' is listed twice", word))
		}
		used[word] = true
		if len(conditions) == 0 && !condition.main {
			fail(fmt.Sprintf("Start with %s, '%s' only narrows one of those", trigger.words(func(c triggerCondition) bool { return c.main }), word))
		}

		var value map[string]any
		switch word {
		case "sender":
			var addresses = []string{nextAddress()}
			for len(words) > 0 && words[0] == "," {
				words = words[1:]
				addresses = append(addresses, nextAddress())
			}
			value = map[string]any{trigger.contactKey: typedContactValue(addresses)}
		case "recipient":
			// Shortcuts only picks this one from Contacts, so it is stored as a card.
			value = map[string]any{trigger.contactKey: emailCardValue(nextAddress())}
		case "subject", "contains":
			value = map[string]any{"Text": next("the text")}
		case "account":
			var label = next("the account")
			if len(words) == 0 || !quotedWord(words[0]) {
				fail("An account needs the ID from the phone it was picked on, which only an import can write. Leave account out and pick it in Shortcuts")
			}
			value = map[string]any{"Account": map[string]any{"cachedDescription": label, "accountIdentifier": next("the account ID")}}
		}

		conditions = append(conditions, map[string]any{
			"Property":  condition.property,
			"Operator":  condition.operator,
			"Removable": len(conditions) > 0,
			"Values":    value,
		})
	}

	if len(conditions) == 0 {
		return map[string]any{}
	}

	return map[string]any{trigger.parameter: map[string]any{
		"WFSerializationType": "WFContentPredicateTableTemplate",
		"Value": map[string]any{
			"WFActionParameterFilterPrefix":    1,
			"WFContentPredicateBoundedDate":    false,
			"WFActionParameterFilterTemplates": conditions,
		},
	}}
}

// conditionTriggerValue writes stored conditions back as what follows the trigger's name, removing the key it used.
// What it can't write is returned by name alone, so nothing from a contact card can end up in code.
func conditionTriggerValue(name string, params map[string]any) (value string, skipped []string) {
	var trigger = conditionTriggers[name]
	var table, _ = params[trigger.parameter].(map[string]any)
	delete(params, trigger.parameter)
	var inner, _ = table["Value"].(map[string]any)
	var list, _ = inner["WFActionParameterFilterTemplates"].([]any)

	var words []string
	for _, item := range list {
		var stored, _ = item.(map[string]any)
		var property, _ = stored["Property"].(string)
		var operator, hasOperator = plistInt(stored["Operator"])
		var values, _ = stored["Values"].(map[string]any)

		var condition triggerCondition
		for _, known := range trigger.conditions {
			if known.property == property && hasOperator && known.operator == operator {
				condition = known
			}
		}

		var written string
		switch condition.word {
		case "sender", "recipient":
			var addresses, ok = storedContacts(values[trigger.contactKey], trigger.phones)
			if ok && (condition.word == "sender" || len(addresses) == 1) {
				var quoted []string
				for _, address := range addresses {
					quoted = append(quoted, quoteWord(address))
				}
				written = strings.Join(quoted, ", ")
			}
		case "subject", "contains":
			if text, ok := values["Text"].(string); ok && text != "" {
				written = quoteWord(text)
			}
		case "account":
			var account, _ = values["Account"].(map[string]any)
			var label, _ = account["cachedDescription"].(string)
			if id, ok := account["accountIdentifier"].(string); ok && id != "" {
				written = quoteWord(label) + " " + quoteWord(id)
			}
		}

		if written == "" || (len(words) == 0 && !condition.main) {
			skipped = append(skipped, property)
			continue
		}
		words = append(words, condition.word+" "+written)
	}

	return strings.Join(words, " "), skipped
}
