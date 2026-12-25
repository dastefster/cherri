// ===================================
// Cherri Trigger Catalog
// v0.0.3 BUILD 2026-12-25 12:09
// Describes every automation trigger the app offers: its category, the menus on its form, and what still has to be picked in Shortcuts.
// dev by @dastefster 🍒🔨
// ===================================

package cherrilib

import (
	"slices"
	"strings"
)

// ===================================
// SHAPE
// ===================================

type catalogOption struct {
	// What the code says.
	Value string `json:"value"`
	// What the menu says.
	Title string `json:"title"`
}

type catalogTriggerField struct {
	Key   string `json:"key"`
	Title string `json:"title"`
	// choice (one of the options), choices (any number of them), toggle (one word, on or off), text, lines (quoted
	// names), addresses (quoted senders), address (just one), percent, apps, timeRange or schedule.
	Kind string `json:"kind"`
	// The word written ahead of the value.
	Keyword string          `json:"keyword,omitempty"`
	Options []catalogOption `json:"options,omitempty"`
	Default string          `json:"default,omitempty"`
	// Quoted options are written in quotes.
	Quoted bool `json:"quoted,omitempty"`
	// Phones says that an address can be a phone number too.
	Phones bool   `json:"phones,omitempty"`
	Prompt string `json:"prompt,omitempty"`
	Note   string `json:"note,omitempty"`
	// Narrows says that this field only works next to a field that doesn't narrow.
	Narrows bool `json:"narrows,omitempty"`
}

type catalogTrigger struct {
	ID string `json:"id"`
	// The word after #trigger, and what always follows it.
	Trigger  string                `json:"trigger"`
	Fixed    string                `json:"fixed,omitempty"`
	Title    string                `json:"title"`
	Category string                `json:"category"`
	Example  string                `json:"example"`
	Summary  string                `json:"summary"`
	Fields   []catalogTriggerField `json:"fields"`
	// What the person has to pick or turn on themselves, because code can't.
	Note string `json:"note,omitempty"`
	// Unavailable triggers are listed so people know about them, but there's nothing to write yet.
	Unavailable bool `json:"unavailable,omitempty"`
}

type catalogSchedule struct {
	Offsets   []catalogOption `json:"offsets"`
	Units     []catalogOption `json:"units"`
	Weekdays  []catalogOption `json:"weekdays"`
	Months    []catalogOption `json:"months"`
	Positions []catalogOption `json:"positions"`
	DayKinds  []catalogOption `json:"dayKinds"`
}

// ===================================
// WORDS
// ===================================

// options pairs the compiler's own words with what the menu calls them. A word without a title shows as itself, which
// the tests catch.
func options(words []string, titles map[string]string) (list []catalogOption) {
	for _, word := range words {
		var title = titles[word]
		if title == "" {
			title = word
		}
		list = append(list, catalogOption{Value: word, Title: title})
	}

	return
}

var stateTitles = map[string]string{"on": "Is Turned On", "off": "Is Turned Off", "both": "Either"}
var connectionTitles = map[string]string{"connect": "Is Connected", "disconnect": "Is Disconnected", "both": "Either"}

var soundTitles = map[string]string{
	"appliance": "Appliance", "babyCrying": "Baby Crying", "fireAlarm": "Fire Alarm", "doorbell": "Doorbell",
	"cough": "Cough", "kettle": "Kettle", "smokeAlarm": "Smoke Alarm", "cat": "Cat", "carHorn": "Car Horn",
	"waterRunning": "Water Running", "dog": "Dog", "shouting": "Shouting", "siren": "Siren",
	"glassBreaking": "Glass Breaking", "doorKnock": "Door Knock",
}

var walletTitles = map[string]string{
	"food": "Food", "shopping": "Shopping", "travel": "Travel", "services": "Services",
	"entertainment": "Entertainment", "health": "Health", "transportation": "Transportation",
}

var weekdayTitles = map[string]string{
	"sun": "Sunday", "mon": "Monday", "tue": "Tuesday", "wed": "Wednesday", "thu": "Thursday", "fri": "Friday",
	"sat": "Saturday",
}

var monthTitles = map[string]string{
	"jan": "January", "feb": "February", "mar": "March", "apr": "April", "may": "May", "jun": "June", "jul": "July",
	"aug": "August", "sep": "September", "oct": "October", "nov": "November", "dec": "December",
}

var positionTitles = map[string]string{
	"first": "First", "second": "Second", "third": "Third", "fourth": "Fourth", "fifth": "Fifth",
	"nextToLast": "Next to Last", "last": "Last",
}

var dayGroupTitles = map[string]string{"day": "Day", "weekday": "Weekday", "weekendDay": "Weekend Day"}

// The compiler keeps these two in maps, which have no order of their own.
var offsetOrder = []string{"15m", "30m", "45m", "1h", "2h", "3h", "4h"}
var offsetTitles = map[string]string{
	"15m": "15 minutes", "30m": "30 minutes", "45m": "45 minutes", "1h": "1 hour", "2h": "2 hours", "3h": "3 hours",
	"4h": "4 hours",
}
var repeatOrder = []string{"day", "week", "month", "year"}
var repeatTitles = map[string]string{"day": "Daily", "week": "Weekly", "month": "Monthly", "year": "Yearly"}

func scheduleOptions() catalogSchedule {
	return catalogSchedule{
		Offsets:   options(offsetOrder, offsetTitles),
		Units:     options(repeatOrder, repeatTitles),
		Weekdays:  options(weekdayNames, weekdayTitles),
		Months:    options(monthNames, monthTitles),
		Positions: options(dayPositions, positionTitles),
		DayKinds:  append(options([]string{"day", "weekday", "weekendDay"}, dayGroupTitles), options(weekdayNames, weekdayTitles)...),
	}
}

// ===================================
// APPS
// ===================================

var appTitles = map[string]string{
	"appstore": "App Store", "files": "Files", "shortcuts": "Shortcuts", "safari": "Safari", "facetime": "FaceTime",
	"notes": "Notes", "phone": "Phone", "reminders": "Reminders", "mail": "Mail", "music": "Music",
	"calendar": "Calendar", "maps": "Maps", "contacts": "Contacts", "health": "Health", "photos": "Photos",
	"messages":   "Messages",
	"calculator": "Calculator", "clock": "Clock", "compass": "Compass", "freeform": "Freeform", "journal": "Journal",
	"magnifier": "Magnifier", "measure": "Measure", "passwords": "Passwords", "preview": "Preview", "siri": "Siri",
	"translate": "Translate", "voicememos": "Voice Memos", "tv": "Apple TV", "books": "Books", "camera": "Camera",
	"games": "Games", "imageplayground": "Image Playground", "news": "News", "podcasts": "Podcasts", "fitness": "Fitness",
	"wallet": "Wallet", "weather": "Weather", "findmy": "Find My", "home": "Home", "itunesstore": "iTunes Store",
	"settings": "Settings", "tips": "Tips", "watch": "Watch", "stocks": "Stocks",
}

type catalogApp struct {
	Name     string `json:"name"`
	Title    string `json:"title"`
	BundleID string `json:"bundleID"`
}

// shortNameApps are Apple's apps that code can name in one word.
func shortNameApps() (list []catalogApp) {
	makeAppIds()
	for name, id := range appIds {
		var title = appTitles[name]
		if title == "" {
			title = name
		}
		list = append(list, catalogApp{Name: name, Title: title, BundleID: id})
	}
	slices.SortFunc(list, func(a, b catalogApp) int { return strings.Compare(strings.ToLower(a.Title), strings.ToLower(b.Title)) })

	return
}

// ===================================
// TRIGGERS
// ===================================

// Focus modes in the order the menu lists them. "Study" is left out: it's one person's own Focus, and its ID only
// matches a Focus made with the same icon.
var offeredFocusModes = []string{
	"Do Not Disturb", "Personal", "Work", "Sleep", "Gaming", "Mindfulness", "Reading", "Reduce Interruptions",
	"Driving", "Fitness",
}

func choiceField(title string, words []string, titles map[string]string) catalogTriggerField {
	return catalogTriggerField{Key: "when", Title: title, Kind: "choice", Options: options(words, titles), Default: words[0]}
}

func placeFields() []catalogTriggerField {
	return []catalogTriggerField{{
		Key: "range", Title: "Only during a time range", Kind: "timeRange",
	}}
}

func triggerCatalog() []catalogTrigger {
	var sounds []string
	for _, sound := range recognizedSounds {
		sounds = append(sounds, sound.word)
	}
	var merchants []catalogOption
	for _, merchant := range listedMerchants {
		var name = merchant["displayName"].(string)
		merchants = append(merchants, catalogOption{Value: name, Title: name})
	}
	var appsField = catalogTriggerField{Key: "apps", Title: "Apps", Kind: "apps"}

	var list = []catalogTrigger{
		{
			ID: "time", Trigger: "time", Title: "Time of Day", Category: "Daily Routine",
			Example: "#trigger time 8:00 AM every week on mon, fri",
			Summary: "Runs at a time you choose, or around sunrise or sunset, and can repeat.",
			Fields:  []catalogTriggerField{{Key: "schedule", Title: "Schedule", Kind: "schedule"}},
		},
		{
			ID: "alarm", Trigger: "alarm", Title: "Alarm", Category: "Daily Routine",
			Example: "#trigger alarm stopped",
			Summary: "Runs when an alarm goes off, is snoozed or is stopped.",
			Fields: []catalogTriggerField{
				choiceField("When it", validAlarmEvents, map[string]string{"goesOff": "Goes Off", "snoozed": "Is Snoozed", "stopped": "Is Stopped"}),
				{Key: "alarm", Title: "Alarm", Kind: "choice", Options: []catalogOption{{Value: "", Title: "Any Alarm"}, {Value: "wakeUp", Title: "Wake Up"}}},
			},
			Note: "To use one specific alarm, pick it in Shortcuts after you export. Cherri can't see the alarms on your phone.",
		},
		{
			ID: "sleep", Trigger: "sleep", Title: "Sleep", Category: "Daily Routine",
			Example: "#trigger sleep windDown",
			Summary: "Runs with your Sleep schedule from the Health app.",
			Fields: []catalogTriggerField{
				choiceField("When", validSleepEvents, map[string]string{"windDown": "Wind Down Begins", "bedtime": "Bedtime Begins", "wakeUp": "Waking Up"}),
			},
		},
		{
			ID: "arrive", Trigger: "arrive", Title: "Arrive", Category: "Location",
			Example: "#trigger arrive",
			Summary: "Runs when you arrive at a place.",
			Fields:  placeFields(),
			Note:    "Pick the place in Shortcuts after you export. Shortcuts never keeps a place in a shared shortcut, so code can't set it.",
		},
		{
			ID: "leave", Trigger: "leave", Title: "Leave", Category: "Location",
			Example: "#trigger leave",
			Summary: "Runs when you leave a place.",
			Fields:  placeFields(),
			Note:    "Pick the place in Shortcuts after you export. Shortcuts never keeps a place in a shared shortcut, so code can't set it.",
		},
		{
			ID: "email", Trigger: "email", Title: "Email", Category: "Communication",
			Example: "#trigger email sender \"name@example.com\"",
			Summary: "Runs when an email comes in that matches everything you fill in.",
			Fields: []catalogTriggerField{
				{Key: "sender", Title: "Sender", Kind: "addresses", Keyword: "sender", Prompt: "name@example.com"},
				{Key: "subject", Title: "Subject contains", Kind: "text", Keyword: "subject", Prompt: "Text"},
				{Key: "recipient", Title: "Recipient", Kind: "address", Keyword: "recipient", Prompt: "name@example.com", Narrows: true},
			},
			Note: "To watch only one of your mail accounts, pick it in Shortcuts after you export.",
		},
		{
			ID: "message", Trigger: "message", Title: "Message", Category: "Communication",
			Example: "#trigger message contains \"lunch\"",
			Summary: "Runs when a message comes in that matches everything you fill in.",
			Fields: []catalogTriggerField{
				{Key: "sender", Title: "Sender", Kind: "addresses", Keyword: "sender", Phones: true, Prompt: "Phone number or email"},
				{Key: "contains", Title: "Message contains", Kind: "text", Keyword: "contains", Prompt: "Text"},
			},
		},
		{
			ID: "airplane", Trigger: "airplane", Title: "Airplane Mode", Category: "Connectivity",
			Example: "#trigger airplane on",
			Summary: "Runs when Airplane Mode changes.",
			Fields:  []catalogTriggerField{choiceField("When it", validStateTypes, stateTitles)},
		},
		{
			ID: "wifi", Trigger: "wifi", Title: "Wi-Fi", Category: "Connectivity",
			Example: "#trigger wifi joined \"Home\"",
			Summary: "Runs when your phone joins or leaves a Wi-Fi network.",
			Fields: []catalogTriggerField{
				choiceField("When a network is", validWifiConnectionTypes, map[string]string{"joined": "Joined", "disconnected": "Disconnected", "both": "Either"}),
				{Key: "interruption", Title: "Run after connection interruption", Kind: "toggle", Keyword: "afterInterruption"},
				{Key: "names", Title: "Networks", Kind: "lines", Prompt: "Network name",
					Note: "Leave this empty for any network. Cherri can't see your saved networks, so type each name exactly as it shows in Settings, or pick them in Shortcuts."},
			},
		},
		{
			ID: "bluetooth", Trigger: "bluetooth", Title: "Bluetooth", Category: "Connectivity",
			Example: "#trigger bluetooth connect \"My Car\"",
			Summary: "Runs when a Bluetooth device connects or disconnects.",
			Fields: []catalogTriggerField{
				choiceField("When a device", validConnectionTypes, connectionTitles),
				{Key: "names", Title: "Devices", Kind: "lines", Prompt: "Device name",
					Note: "Cherri can't see your devices. Type each name exactly as it shows in Settings, or leave this empty and pick them in Shortcuts."},
			},
		},
		{
			ID: "nfc", Trigger: "nfc", Title: "NFC", Category: "Connectivity",
			Example: "#trigger nfc",
			Summary: "Runs when you tap an NFC tag.",
			Fields:  []catalogTriggerField{},
			Note:    "Scan the tag in Shortcuts after you export. Code can't set it.",
		},
		{
			ID: "carplay", Trigger: "carplay", Title: "CarPlay", Category: "Connectivity",
			Example: "#trigger carplay connect",
			Summary: "Runs when CarPlay connects or disconnects.",
			Fields:  []catalogTriggerField{choiceField("When it", validConnectionTypes, connectionTitles)},
		},
		{
			ID: "keyboard", Trigger: "keyboard", Title: "Keyboard", Category: "Connectivity",
			Example: "#trigger keyboard connect",
			Summary: "Runs when a keyboard connects or disconnects.",
			Fields:  []catalogTriggerField{choiceField("When it", validConnectionTypes, connectionTitles)},
		},
		{
			ID: "app", Trigger: "app", Title: "App", Category: "Apps",
			Example: "#trigger app \"safari\" opened",
			Summary: "Runs when you open or close an app.",
			Fields: []catalogTriggerField{
				appsField,
				choiceField("When it", validAppStates, map[string]string{"opened": "Is Opened", "closed": "Is Closed", "both": "Either"}),
			},
			Note: "You can also leave the apps empty and pick them in Shortcuts. It won't run until there's at least one.",
		},
		{
			ID: "wallet", Trigger: "wallet", Title: "Wallet", Category: "Apps",
			Example: "#trigger wallet category food, travel",
			Summary: "Runs when you tap to pay with a card in Wallet.",
			Fields: []catalogTriggerField{
				{Key: "category", Title: "Categories", Kind: "choices", Keyword: "category", Options: options(walletCategories, walletTitles)},
				{Key: "merchant", Title: "Merchants", Kind: "choices", Keyword: "merchant", Options: merchants, Quoted: true},
			},
			Note: "To use one card, or any other merchant, pick it in Shortcuts after you export. Cherri can't see what's in your Wallet.",
		},
		{
			ID: "screenshot", Trigger: "screenshot", Title: "Screenshot", Category: "Apps",
			Example: "#trigger screenshot photos",
			Summary: "Runs when you save a screenshot.",
			Fields: []catalogTriggerField{
				{Key: "locations", Title: "Saved to", Kind: "choices",
					Options: options(validScreenshotLocations, map[string]string{"photos": "Photos", "files": "Files", "clipboard": "Clipboard"}),
					Note:    "With nothing selected, it runs for all of them."},
			},
		},
		{
			ID: "notification", Trigger: "notification", Title: "Notification", Category: "Apps",
			Example: "#trigger notification \"com.apple.weather\" title \"Rain\"",
			Summary: "Runs when an app sends a notification that matches everything you fill in.",
			Fields: []catalogTriggerField{
				appsField,
				{Key: "title", Title: "Title contains", Kind: "text", Keyword: "title", Prompt: "Text"},
				{Key: "subtitle", Title: "Subtitle contains", Kind: "text", Keyword: "subtitle", Prompt: "Text"},
				{Key: "message", Title: "Message contains", Kind: "text", Keyword: "message", Prompt: "Text"},
			},
			Note: "It won't run until an app is picked, here or in Shortcuts.",
		},
		{
			ID: "battery", Trigger: "battery", Title: "Battery Level", Category: "Power",
			Example: "#trigger battery 20 fallsBelow",
			Summary: "Runs when the battery reaches a level.",
			Fields: []catalogTriggerField{
				{Key: "level", Title: "Level", Kind: "percent", Default: "50"},
				choiceField("When it", validBatteryComparisons, map[string]string{"equals": "Equals", "risesAbove": "Rises Above", "fallsBelow": "Falls Below"}),
			},
		},
		{
			ID: "charging", Trigger: "charging", Title: "Charger", Category: "Power",
			Example: "#trigger charging connect",
			Summary: "Runs when a charger is connected or disconnected.",
			Fields:  []catalogTriggerField{choiceField("When it", validConnectionTypes, connectionTitles)},
		},
		{
			ID: "lowPower", Trigger: "lowPower", Title: "Low Power Mode", Category: "Power",
			Example: "#trigger lowPower on",
			Summary: "Runs when Low Power Mode changes.",
			Fields:  []catalogTriggerField{choiceField("When it", validStateTypes, stateTitles)},
		},
		{
			ID: "sound", Trigger: "sound", Title: "Sound Recognition", Category: "Environment",
			Example: "#trigger sound dog, doorbell",
			Summary: "Runs when your phone hears a sound it knows.",
			Fields: []catalogTriggerField{
				{Key: "sounds", Title: "Sounds", Kind: "choices", Options: options(sounds, soundTitles)},
			},
			Note: "Turn it on first in Settings: Accessibility, Sound & Name Recognition, Sound Recognition. Sounds you recorded yourself have to be picked in Shortcuts.",
		},
	}

	for _, mode := range offeredFocusModes {
		list = append(list, catalogTrigger{
			ID: "focus." + mode, Trigger: "focus", Fixed: `"` + mode + `"`, Title: mode, Category: "Focus",
			Example: `#trigger focus "` + mode + `" enable`,
			Summary: "Runs when the " + mode + " Focus changes.",
			Fields: []catalogTriggerField{
				choiceField("When it", validFocusEvents, map[string]string{"enable": "Is Turned On", "disable": "Is Turned Off", "both": "Either"}),
			},
			Note: mode + " has to be set up in Settings, under Focus. Cherri can't check that for you.",
		})
	}

	return append(list, catalogTrigger{
		ID: "focus.custom", Trigger: "focus", Title: "Custom", Category: "Focus",
		Example:     "Add it in Shortcuts",
		Summary:     "Runs when a Focus you made yourself changes.",
		Fields:      []catalogTriggerField{},
		Note:        "Cherri can't write a Focus you made yourself yet, because Shortcuts knows it by an ID instead of its name. Export your shortcut first, then add this trigger to it in Shortcuts.",
		Unavailable: true,
	})
}
