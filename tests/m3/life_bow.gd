extends RefCounted

## Checks and review cameras for the people at the bow
## (scenes/life/bow.tscn). Positions are ship coordinates.

const LOCATION := "bow"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["rail", Vector3(-4.0, 14.2, -106.0), 28, -8],
	["forecastle", Vector3(-2.2, 13.95, -102.0), 5, -6],
	["well", Vector3(-7.6, 10.25, -83.0), -3, -4],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, main.ship_root.get_node("Life/Bow"))
