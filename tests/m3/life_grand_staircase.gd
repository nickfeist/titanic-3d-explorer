extends RefCounted

## Checks and review cameras for the people on the Grand Staircase
## (scenes/life/grand_staircase.tscn). Positions are metres from this room's own origin.

const LOCATION := "grand_staircase"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["foyer_port", Vector3(0.2, 0.05, 6.0), 50, -8],
	["port_gallery", Vector3(-4.8, 2.93, 0.8), -84, -14],
	["aft_balustrade", Vector3(2.4, 2.93, 3.5), 66, -10],
	["settee", Vector3(-2.7, 0.05, 3.5), 62, -18],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
