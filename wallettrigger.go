package main

import (
	"fmt"
	"slices"
	"strconv"
	"strings"
)

// The Wallet trigger.
//
//	#trigger wallet [card "name" "id", ...] [category food, ...] [merchant "name" "id", ...]
//
// Shortcuts finds a card or a merchant by the ID it stored. A name alone leaves it unselected, and the trigger
// can fall back to "Any", so the ID is required. An import writes it. The exceptions are the two merchants
// Shortcuts lists above the recent ones, which are known here.

// walletCategories are in the order Shortcuts lists them, and each is stored as its place in that list, from 1.
var walletCategories = []string{"food", "shopping", "travel", "services", "entertainment", "health", "transportation"}

var walletKeys = map[string]string{
	"card":     "WFWalletCards",
	"category": "WFWalletMerchantTypes",
	"merchant": "WFWalletMerchants",
}

// listedMerchants are Apple and Pay as Shortcuts stored them.
var listedMerchants = []map[string]any{
	{"merchantType": 5, "displayName": "Apple", "uniqueIdentifier": "mapsBrand-16845198511709503341", "logoURL": "https://is3-ssl.mzstatic.com/image/thumb/K49ahzkGx-YwYXtz5aTCmg/258x258.png"},
	{"merchantType": 0, "displayName": "Pay", "uniqueIdentifier": "merchant-(null)-Pay", "logoURL": ""},
}

func listedMerchant(name string) (map[string]any, bool) {
	for _, merchant := range listedMerchants {
		if strings.EqualFold(merchant["displayName"].(string), name) {
			return merchant, true
		}
	}
	return nil, false
}

func walletTriggerError(problem string) {
	parserError(problem + "\n\nWrite it like: #trigger wallet category food, travel")
}

// walletTriggerParams turns what follows "#trigger wallet" into the stored parameters.
func walletTriggerParams(line string) map[string]any {
	var words = triggerWords.FindAllString(line, -1)
	var params = make(map[string]any)
	for len(words) > 0 {
		var keyword = words[0]
		words = words[1:]
		var key, known = walletKeys[keyword]
		if !known {
			walletTriggerError(fmt.Sprintf("Expected card, category or merchant, got '%s'", keyword))
		}
		if _, listed := params[key]; listed {
			walletTriggerError(fmt.Sprintf("'%s' is listed twice", keyword))
		}

		var items []map[string]any
		for {
			if keyword == "category" {
				var position = -1
				if len(words) > 0 {
					position = slices.Index(walletCategories, words[0])
				}
				if position < 0 {
					walletTriggerError("Expected a category: " + strings.Join(walletCategories, ", "))
				}
				words = words[1:]
				items = append(items, map[string]any{"merchantType": position + 1})
			} else {
				if len(words) == 0 || !quotedWord(words[0]) {
					walletTriggerError(fmt.Sprintf("Expected a %s name in quotes", keyword))
				}
				var name = unquoteWord(words[0])
				words = words[1:]
				var id string
				if len(words) > 0 && quotedWord(words[0]) {
					id = unquoteWord(words[0])
					words = words[1:]
				}
				var listed, isListed = listedMerchant(name)
				switch {
				case keyword == "card" && id != "":
					items = append(items, map[string]any{"cachedDescription": name, "passUniqueID": id})
				case keyword == "card":
					walletTriggerError("A card can't be set by name. Leave it out and pick it in Shortcuts")
				case id != "":
					items = append(items, map[string]any{"merchantType": 0, "displayName": name, "uniqueIdentifier": id, "logoURL": ""})
				case isListed:
					items = append(items, listed)
				default:
					walletTriggerError("Only \"Apple\" and \"Pay\" can be set by name. Leave other merchants out and pick them in Shortcuts")
				}
			}

			if len(words) == 0 || words[0] != "," {
				break
			}
			words = words[1:]
		}

		// One choice is stored on its own and several as a list.
		if len(items) == 1 {
			params[key] = items[0]
		} else {
			params[key] = items
		}
	}

	return params
}

// walletEntry writes a name and its ID.
func walletEntry(name any, id any) string {
	var label, _ = name.(string)
	var identifier, _ = id.(string)
	if label == "" || identifier == "" {
		return ""
	}
	return quoteWord(label) + " " + quoteWord(identifier)
}

// walletTriggerValue writes the stored parameters back as what follows "#trigger wallet", removing the keys it used.
func walletTriggerValue(params map[string]any) (string, bool) {
	var sections []string
	for _, keyword := range []string{"card", "category", "merchant"} {
		var items []any
		switch stored := params[walletKeys[keyword]].(type) {
		case nil:
		case []any:
			items = stored
		default:
			items = []any{stored}
		}

		var entries []string
		for _, item := range items {
			var entry, _ = item.(map[string]any)
			var text string
			switch keyword {
			case "card":
				text = walletEntry(entry["cachedDescription"], entry["passUniqueID"])
			case "category":
				var position, _ = strconv.Atoi(fmt.Sprint(entry["merchantType"]))
				if position >= 1 && position <= len(walletCategories) {
					text = walletCategories[position-1]
				}
			case "merchant":
				var name, _ = entry["displayName"].(string)
				var listed, isListed = listedMerchant(name)
				if isListed && entry["uniqueIdentifier"] == listed["uniqueIdentifier"] {
					text = quoteWord(name)
				} else {
					text = walletEntry(entry["displayName"], entry["uniqueIdentifier"])
				}
			}
			if text == "" {
				return "", false
			}
			entries = append(entries, text)
		}
		if len(entries) > 0 {
			sections = append(sections, keyword+" "+strings.Join(entries, ", "))
		}
	}

	for _, key := range walletKeys {
		delete(params, key)
	}

	return strings.Join(sections, " "), true
}
