extends RefCounted

## Checks and review cameras for the operator and the signs of work in the Marconi Room
## (scenes/life/marconi_room.tscn). Positions are metres from this room's own origin.

const LOCATION := "marconi_room"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["from_door", Vector3(0.0, 0.05, 1.7), 0, -14],
	["settee", Vector3(0.1, 0.05, 0.3), 124, -22],
	["window_side", Vector3(-0.3, 0.05, 1.3), -62, -14],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
