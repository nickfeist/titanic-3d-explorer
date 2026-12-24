extends RefCounted

## Checks and review cameras for the people on the Boat Deck (scenes/life/boat_deck.tscn).
## Positions are ship coordinates.

const LOCATION := "boat_deck"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -6],
	["looking_aft", Vector3(8.0, 18.1, -63.6), 182, -8],
	["bench", Vector3(8.3, 18.02, -61.6), 17, -12],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, main.ship_root.get_node("Life/BoatDeck"))
