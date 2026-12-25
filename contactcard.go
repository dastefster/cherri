package main

import (
	"regexp"
	"strings"
)

// Shortcuts can store a contact field as the whole card it was picked from: name, numbers, home address and all.
// Cherri reads only the one value it needs.

var cardFields = map[string]*regexp.Regexp{
	"emailaddress": regexp.MustCompile(`(?mi)^(?:item\d+\.)?EMAIL[^:\r\n]*:([^\r\n]+)`),
	"phonenumber":  regexp.MustCompile(`(?mi)^(?:item\d+\.)?TEL[^:\r\n]*:([^\r\n]+)`),
}

// cardValues lists every email address or phone number on a stored card.
func cardValues(entry map[string]any, kind string) (values []string) {
	var card, isData = entry["WFContactData"].([]byte)
	if !isData {
		return nil
	}

	// A long line is continued on the next one, which starts with a space.
	var text = strings.NewReplacer("\r\n ", "", "\n ", "").Replace(string(card))
	for _, found := range cardFields[kind].FindAllStringSubmatch(text, -1) {
		values = append(values, strings.TrimSpace(found[1]))
	}

	return
}

// cardEntry reads the chosen email address or phone number out of one stored contact field value.
func cardEntry(entry map[string]any, kind string) (string, bool) {
	var values = cardValues(entry, kind)

	if len(values) == 1 {
		return values[0], true
	}
	var index, chosen = plistInt(entry["WFContactMultivalue"])
	if !chosen || index < 0 || index >= len(values) {
		return "", false
	}

	return values[index], true
}

// plistInt reads a number however the plist decoder typed it.
func plistInt(value any) (int, bool) {
	switch number := value.(type) {
	case uint64:
		return int(number), true
	case int64:
		return int(number), true
	case int:
		return number, true
	case float64:
		return int(number), number == float64(int(number))
	}
	return 0, false
}
