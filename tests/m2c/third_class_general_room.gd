extends RefCounted

## Checks and review cameras for the third-class General Room.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const LOCATION := "third_class"
const SPACE := "General Room"
## The marker that brings visitors here, or empty for the space the map arrives in.
const ARRIVAL := &""
const SURFACE := "linoleum"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["from_door", Vector3(-4.3, 0.05, -4.3), 205, -4],
	["from_aft", Vector3(-4.3, 0.05, 4.3), -30, -4],
	["portholes", Vector3(3.0, 0.05, 0), -90, 0],
	["piano", Vector3(0.3, 0.05, -2.4), 0, -8],
	["aft_door", Vector3(-4.3, 0.05, 1.0), 180, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to door", [Vector3(-4.3, 0.05, -4.3), Vector3(-4.3, 0.05, 4.5)]],
	["round the settees", [Vector3(-4.0, 0.05, -4.0), Vector3(-4.0, 0.05, 4.3), Vector3(2.9, 0.05, 4.3), Vector3(3.4, 0.05, -3.9), Vector3(-4.0, 0.05, -4.0)]],
	["between the settees", [Vector3(-0.15, 0.05, -4.0), Vector3(-0.15, 0.05, 4.3)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 10.2) < 0.01, "General Room floor is 10.2 m above the sea")
