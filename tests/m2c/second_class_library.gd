extends RefCounted

## Checks and review cameras for the second-class library.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const LOCATION := "second_class"
const SPACE := "Library"
## The marker that brings visitors here, or empty for the space the map arrives in.
const ARRIVAL := &""
const SURFACE := "carpet"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["from_door", Vector3(5.5, 0.05, -4.9), 180, -4],
	["bookcase", Vector3(0, 0.05, 1.5), 0, -2],
	["aft_door", Vector3(0, 0.05, 1.0), 180, -2],
	["window", Vector3(6.6, 0.05, -1.75), -90, -2],
	["port_windows", Vector3(-5.5, 0.05, 0.5), 70, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to door", [Vector3(5.5, 0.05, -4.9), Vector3(5.5, 0.05, 4.6), Vector3(0, 0.05, 4.9)]],
	["round the columns", [Vector3(-5.8, 0.05, -4.6), Vector3(-5.8, 0.05, 4.6), Vector3(5.8, 0.05, 4.6), Vector3(5.8, 0.05, -4.6), Vector3(0, 0.05, -4.6), Vector3(0, 0.05, 4.6)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 9.5) < 0.01, "Library floor is 9.5 m above the sea")
