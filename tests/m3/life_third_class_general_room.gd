extends RefCounted

## Checks and review cameras for the company in the General Room
## (scenes/life/third_class_general_room.tscn). Positions are metres from this space's own origin.

const LOCATION := "third_class"
const SPACE := "General Room"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["piano", Vector3(0.3, 0.05, -3.2), -4, -14],
	["mother_and_girl", Vector3(0, 0.05, -0.3), 40, -20],
	["card_players", Vector3(3.55, 0.05, -0.55), 30, -28],
	["evening_draughts", Vector3(-4.2, 0.05, -3.4), 230, -22],
	["evening_settee", Vector3(3.9, 0.05, -3.0), 40, -20],
	["table_talk", Vector3(-4, 0.05, -0.1), 205, -25],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
