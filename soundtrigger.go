package main

import (
	"fmt"
	"strings"
)

// The Sound Recognition trigger.
//
//	#trigger sound [dog, doorbell, ...]
//
// Sound Recognition has to be on in Settings. Sounds a person recorded themselves are picked in Shortcuts.

const soundTypePrefix = "AXSDSoundDetectionType"

// recognizedSounds are the built-in sounds, in the order Shortcuts lists them.
var recognizedSounds = []struct{ word, stored string }{
	{"appliance", "ApplianceBellDings"},
	{"babyCrying", "DistressedBaby"},
	{"fireAlarm", "FireAlarms"},
	{"doorbell", "Doorbells"},
	{"cough", "Cough"},
	{"kettle", "Kettle"},
	{"smokeAlarm", "SmokeAlarms"},
	{"cat", "CatMeows"},
	{"carHorn", "CarHorns"},
	{"waterRunning", "WaterRunning"},
	{"dog", "DogBarks"},
	{"shouting", "PersonShouting"},
	{"siren", "SirenAlarms"},
	{"glassBreaking", "GlassBreaking"},
	{"doorKnock", "DoorKnocks"},
}

func soundTriggerError(problem string) {
	var words []string
	for _, sound := range recognizedSounds {
		words = append(words, sound.word)
	}
	parserError(problem + "\n\nWrite it like: #trigger sound dog, doorbell\nSounds: " + strings.Join(words, ", "))
}

// soundTriggerParams turns what follows "#trigger sound" into the stored parameters.
func soundTriggerParams(line string) map[string]any {
	var words = triggerWords.FindAllString(line, -1)
	var sounds = []any{}
	var used = make(map[string]bool)
	for len(words) > 0 {
		var stored string
		for _, sound := range recognizedSounds {
			if sound.word == words[0] {
				stored = soundTypePrefix + sound.stored
			}
		}
		if stored == "" {
			soundTriggerError(fmt.Sprintf("'%s' isn't a built-in sound", words[0]))
		}
		if used[stored] {
			soundTriggerError(fmt.Sprintf("'%s' is listed twice", words[0]))
		}
		used[stored] = true
		sounds = append(sounds, stored)
		words = words[1:]

		if len(words) > 0 {
			if words[0] != "," || len(words) == 1 {
				soundTriggerError("Separate sounds with commas")
			}
			words = words[1:]
		}
	}

	return map[string]any{"WFSounds": sounds}
}

// soundTriggerValue writes the stored sounds back as what follows "#trigger sound", removing the key it used.
// skipped says that a sound it has no word for, such as a recorded one, was left out.
func soundTriggerValue(params map[string]any) (value string, skipped bool) {
	var list []any
	switch stored := params["WFSounds"].(type) {
	case nil:
	case []any:
		list = stored
	default:
		list = []any{stored}
	}
	delete(params, "WFSounds")

	var words []string
	for _, item := range list {
		var word string
		for _, sound := range recognizedSounds {
			if item == soundTypePrefix+sound.stored {
				word = sound.word
			}
		}
		if word == "" {
			skipped = true
			continue
		}
		words = append(words, word)
	}

	return strings.Join(words, ", "), skipped
}
