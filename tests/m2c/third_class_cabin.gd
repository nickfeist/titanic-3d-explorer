extends RefCounted

## Checks and review cameras for the third-class cabin.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const LOCATION := "third_class"
const SPACE := "Cabin"
## The marker that brings visitors here, or empty for the space the map arrives in.
const ARRIVAL := &"CabinArrival"
const SURFACE := "linoleum"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["from_door", Vector3(-0.95, 0.05, 0), -90, -4],
	["porthole", Vector3(0.75, 0.05, 0), -90, 0],
	["exit_door", Vector3(0.9, 0.05, 0), 90, -4],
	["basin", Vector3(-0.2, 0.05, -0.1), 125, -22],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to porthole", [Vector3(-0.95, 0.05, 0), Vector3(1.0, 0.05, 0)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 1.7) < 0.01, "Cabin floor is 1.7 m above the sea")
