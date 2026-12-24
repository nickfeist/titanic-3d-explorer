extends RefCounted

## Checks and review cameras for the people on the bridge
## (scenes/life/bridge.tscn). Positions are ship coordinates.

const LOCATION := "bridge"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["starboard", Vector3(8.0, 18.42, -74.3), -64, -4],
	["port", Vector3(-7.4, 18.42, -69.8), 15, -4],
	["watch", Vector3(5.4, 18.42, -73.4), -85, -4],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, main.ship_root.get_node("Life/Bridge"))
