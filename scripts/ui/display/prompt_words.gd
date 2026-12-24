class_name PromptWords
extends RefCounted

## What E does, as one plain sentence: what happens, and to what.

const SAID := {
	"Enter Marconi Room": "Open the door to the Marconi Room",
	"Enter Grand Staircase": "Open the door to the Grand Staircase",
	"Enter A-Deck Promenade": "Go in to the A-Deck Promenade",
	"Enter the General Room": "Go in to the General Room",
	"Exit to Boat Deck": "Go out to the Boat Deck",
	"Exit to Forward Brow": "Go out above the bow",
	"Ascend to Boat Deck": "Go up to the Boat Deck",
	"Descend to A-Deck": "Go down to A-Deck",
	"Climb to Crow's Nest": "Climb to the Crow’s Nest",
	"Descend to Well Deck": "Climb down to the well deck",
	"Inspect clock panel": "Look at the clock",
	"Move lever": "Work the telegraph",
	"Read three menus": "Read the three menus",
	"Look inside": "Look inside the funnel",
}


static func of(data: Dictionary) -> String:
	var action := str(data.get("action", "Look closer"))
	if SAID.has(action):
		return SAID[action]
	return ("Look at the " + action.trim_prefix("Inspect ")) if action.begins_with("Inspect ") else action


## "Boat Deck, Officers’ Quarters": brackets have no place in a title.
static func deck(of_place: Dictionary) -> String:
	return str(of_place.get("deck", "")).replace(" (", ", ").replace(")", "").replace("'", "’")


static func date() -> String:
	return "14 April 1912, " + ("night" if GameState.is_night else "afternoon")
