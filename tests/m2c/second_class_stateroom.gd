extends RefCounted

## Checks and review cameras for the second-class stateroom.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const LOCATION := "second_class"
const SPACE := "Stateroom"
## The marker that brings visitors here, or empty for the space the map arrives in.
const ARRIVAL := &"StateroomArrival"
const SURFACE := "carpet"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["from_door", Vector3(-0.78, 0.05, -1.1), -90, -4],
	["berth", Vector3(-0.3, 0.05, -0.9), 200, -10],
	["porthole", Vector3(2.9, 0.05, -1.1), -90, 0],
	["back_down_alley", Vector3(3.3, 0.05, -1.1), 90, -4],
	["exit_door", Vector3(0.3, 0.05, -0.9), 90, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["cabin and alley", [Vector3(-0.78, 0.05, -1.1), Vector3(3.3, 0.05, -1.1)]],
	["beside the berth", [Vector3(-0.78, 0.05, -1.1), Vector3(0.2, 0.05, -1.0), Vector3(0.2, 0.05, 0.35)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 3.6) < 0.01, "Stateroom floor is 3.6 m above the sea")
