extends RefCounted

## Checks and review cameras for the people on the A-Deck promenade
## (scenes/life/promenade.tscn). Positions are ship coordinates.

const LOCATION := "promenade"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["arrival", Vector3(11.8, 14.8, -14.0), 180, -4],
	["rail", Vector3(11.3, 14.8, -10.0), 207, -8],
	["glazed", Vector3(11.4, 14.83, -29.5), -14, -6],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, main.ship_root.get_node("Life/Promenade"))
