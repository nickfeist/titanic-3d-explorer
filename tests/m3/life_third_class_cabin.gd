extends RefCounted

## Checks and review cameras for the belongings in the cabin
## (scenes/life/third_class_cabin.tscn). Positions are metres from this space's own origin.

const LOCATION := "third_class"
const SPACE := "Cabin"
const ARRIVAL := &"CabinArrival"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["from_door", Vector3(-0.95, 0.05, 0), -90, -25],
	["berth_forward", Vector3(-0.4, 0.05, 0.1), -52, -28],
	["berth_aft", Vector3(-0.4, 0.05, -0.1), 232, -28],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
