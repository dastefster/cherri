package main

import (
	"regexp"
	"strings"
)

// Shortcuts can store a contact field as the whole card it was picked from: name, numbers, home address and all.
// Cherri reads only the one value it needs, and writes a card that holds nothing else.

// What WFContactProperty holds for each kind of value, as the Contacts framework numbers them.
const contactPhoneProperty = 3
const contactEmailProperty = 4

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

// emailCardValue is a contact field holding just this address.
func emailCardValue(address string) map[string]any {
	return singleCardValue("EMAIL;type=INTERNET", contactEmailProperty, address)
}

// handleCardValue is a contact field holding just the phone number or email address a message comes from.
func handleCardValue(handle string) map[string]any {
	if strings.Contains(handle, "@") {
		return emailCardValue(handle)
	}

	return singleCardValue("TEL;type=CELL", contactPhoneProperty, handle)
}

// singleCardValue is a contact field on a card made up of one value.
func singleCardValue(line string, property int, value string) map[string]any {
	var card = "BEGIN:VCARD\r\nVERSION:3.0\r\nN:;;;;\r\nFN:" + value + "\r\n" + line + ":" + value + "\r\nEND:VCARD\r\n"

	return map[string]any{
		"WFSerializationType": "WFContactFieldValue",
		"Value": map[string]any{
			"WFContactFieldValues": []map[string]any{{
				"WFContactData":       []byte(card),
				"WFContactMultivalue": 0,
				"WFContactProperty":   property,
			}},
		},
	}
}

// typedContactValue holds addresses the way Shortcuts stores ones typed in by hand.
func typedContactValue(addresses []string) map[string]any {
	var entries []map[string]any
	for _, address := range addresses {
		var kind, entryType = phoneNumber, 1
		if strings.Contains(address, "@") {
			kind, entryType = emailAddress, 2
		}
		entries = append(entries, map[string]any{
			"EntryType":       entryType,
			"SerializedEntry": map[string]any{"link.contentkit." + string(kind): address},
		})
	}

	return map[string]any{
		"WFSerializationType": "WFContactFieldValue",
		"Value":               map[string]any{"WFContactFieldValues": entries},
	}
}

// storedContact reads one entry of a contact field back as its address.
func storedContact(entry map[string]any, phones bool) (string, bool) {
	var kinds = []contentKit{emailAddress}
	if phones {
		kinds = append(kinds, phoneNumber)
	}

	if serialized, ok := entry["SerializedEntry"].(map[string]any); ok {
		for _, kind := range kinds {
			if address, found := serialized["link.contentkit."+string(kind)].(string); found && address != "" {
				return address, true
			}
		}
		return "", false
	}

	var property, _ = plistInt(entry["WFContactProperty"])
	switch {
	case property == contactEmailProperty:
		return cardEntry(entry, string(emailAddress))
	case property == contactPhoneProperty && phones:
		return cardEntry(entry, string(phoneNumber))
	}

	// The contact itself was picked, which can only be written when there is one address it could mean.
	var values []string
	for _, kind := range kinds {
		values = append(values, cardValues(entry, string(kind))...)
	}
	if len(values) != 1 {
		return "", false
	}

	return values[0], true
}

// storedContacts reads a contact field back as its addresses, all of them or none.
func storedContacts(stored any, phones bool) (addresses []string, ok bool) {
	var field, _ = stored.(map[string]any)
	var value, _ = field["Value"].(map[string]any)
	var list, _ = value["WFContactFieldValues"].([]any)

	for _, item := range list {
		var entry, _ = item.(map[string]any)
		var address, found = storedContact(entry, phones)
		if !found {
			return nil, false
		}
		addresses = append(addresses, address)
	}

	return addresses, len(addresses) > 0
}
