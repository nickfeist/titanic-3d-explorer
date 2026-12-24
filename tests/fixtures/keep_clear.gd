extends RefCounted

## Places that people must leave free, from the handoff notes of the features that made them.
## check_people() reads this file. Each place is [what is there, lowest corner, highest corner,
## the feature that asked]. On deck these are ship coordinates. In a room they are the space's
## own. Doors, arrival points, story markers, cameras, ROUTES and the walks
## of data/walkways.json, with every stair, are found without a list.

## Every place on deck, whichever life scene the person is in.
const DECK := [
	# Bow
	["the anchor, its camera and the arrival point", Vector3(-1.5, 14, -122.5), Vector3(4.5, 18, -112.5), "F11"],
	["the starboard rail and riveted plates", Vector3(4, 13, -109), Vector3(7.5, 17, -105.5), "F11"],
	["the after hatch", Vector3(1, 9.5, -88), Vector3(5, 13, -82), "F11"],
	["the ladder foot and the Boiler Room door", Vector3(0.5, 9.5, -96), Vector3(4.5, 13.5, -89), "F11"],
	# Bridge
	["the telegraph", Vector3(3.6, 17.5, -76.2), Vector3(7.4, 21, -73.4), "F12"],
	["the watch marker", Vector3(7.2, 17.5, -76.4), Vector3(10.2, 21, -74), "F12"],
	["the narrow way in front of the wheelhouse", Vector3(-5, 17.5, -76.4), Vector3(5.4, 21, -75.6), "F12"],
	["the port side of the wheelhouse", Vector3(-8.2, 17.5, -76.2), Vector3(-3.6, 21, -73), "F12"],
	# Promenade
	["the end of the glass screen", Vector3(10.4, 14, -22.7), Vector3(13.6, 17.5, -14.8), "F12"],
	# Boat Deck
	["the whistle marker and the view to the second funnel", Vector3(-4, 17, -41), Vector3(2, 21, -28.4), "F13"],
	["the gymnasium marker", Vector3(10.7, 17, -33.5), Vector3(13.6, 21, -29), "F13"],
	["the marker and standing point beside Funnel 4", Vector3(8.2, 17, 45.4), Vector3(11.45, 21, 47.4), "F07"],
	["the place where the working funnel appears", Vector3(-3.5, 17, 28.4), Vector3(3.5, 40, 37.1), "F07"],
	# Stern
	["the third-class deck marker", Vector3(1, 12, 103), Vector3(5, 16, 106.5), "F13"],
	["the propeller marker at the stern rail", Vector3(-0.5, 12.5, 129.5), Vector3(2, 17, 133), "F13"],
]

## Space name, or location for a room with one space -> its places.
const ROOMS := {
	"marconi_room": [
		["the Morse key", Vector3(0.32, 0, -1.51), Vector3(0.72, 1.4, -1.11), "F06"],
		["the Morse key's camera", Vector3(0.42, 0, -1.21), Vector3(1.02, 1.7, -0.61), "F06"],
		["the visitor's place at the key", Vector3(-0.35, 0, -0.8), Vector3(0.55, 1.9, 0.1), "F06"],
	],
	"grand_staircase": [],
	"cafe_parisien": [
		["the menu table and its chairs", Vector3(0.6, 0, -4.9), Vector3(2.1, 1.9, -2.9), "F09"],
		["the aisle", Vector3(-0.6, 0, -11.4), Vector3(0.6, 1.9, -3), "F09"],
		["the older story's table and camera", Vector3(-0.3, 0, -8.5), Vector3(0.6, 1.9, -6.9), "F09"],
	],
	"Library": [],
	"Stateroom": [],
	"General Room": [
		["the piano, its stool and its camera", Vector3(-0.35, 0, -5.4), Vector3(1.35, 1.9, -3.9), "F10"],
	],
	"Cabin": [],
	"Boiler Room 6": [
		["the watertight door's passage", Vector3(2.0, 0, 5.7), Vector3(3.4, 2.4, 9.5), "F08"],
		["the place to watch the watertight door", Vector3(1.6, 0, 3.9), Vector3(3.8, 2, 5.7), "F08"],
	],
}

## The places for a space, or for the whole deck if it is null.
static func places(space: Node3D, location: String) -> Array:
	if space == null:
		return DECK
	return ROOMS.get(String(space.name), ROOMS.get(location, []))
