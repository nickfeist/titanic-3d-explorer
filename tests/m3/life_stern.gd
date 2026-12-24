extends RefCounted

## Checks and review cameras for the people on the stern (scenes/life/stern.tscn).
## Positions are ship coordinates.

const LOCATION := "stern"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["arrival", Vector3(4.5, 13.15, 113.5), 165, -6],
	["rail", Vector3(7.4, 13.15, 113.2), 222, -14],
	["bench", Vector3(-5.8, 13.05, 110.6), 92, -14],
	["from_the_well", Vector3(-6.0, 9.8, 89.0), 170, 6],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, main.ship_root.get_node("Life/Stern"))
