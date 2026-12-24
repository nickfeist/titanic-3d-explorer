extends RefCounted

## Checks and review cameras for the firemen and trimmer of Boiler Room 6
## (scenes/life/boiler_room.tscn). Positions are metres from this space's own origin.

const LOCATION := "boiler_room"
const SPACE := "Boiler Room 6"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["arrival", Vector3(0, 0.05, -6.6), 180, -6],
	["forward_stokehold", Vector3(3.8, 0.05, -4.2), 98, -12],
	["mugs_and_coat", Vector3(-0.4, 0.05, -3.4), 36, -22],
	["aft_stokehold", Vector3(-1.0, 0.05, 4.7), 92, -10],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
