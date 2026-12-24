extends RefCounted

## Checks and review cameras for the people in the Café Parisien
## (scenes/life/cafe_parisien.tscn). Positions are metres from this room's own origin.

const LOCATION := "cafe_parisien"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["forward_table", Vector3(0.0, 0.05, -10.2), 135, -20],
	["middle_tables", Vector3(0.0, 0.05, -4.6), 180, -20],
	["window_table", Vector3(-0.5, 0.05, 1.9), -38, -20],
	["night_forward", Vector3(0.1, 0.05, -3.4), 48, -22],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
