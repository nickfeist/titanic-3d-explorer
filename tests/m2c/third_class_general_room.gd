extends RefCounted

## Checks and review cameras for the third-class General Room.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "third_class"
const SPACE := "General Room"
## The marker that brings visitors here, or empty for the space the map arrives in.
const ARRIVAL := &""
const SURFACE := "linoleum"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["from_door", Vector3(-4.3, 0.05, -4.3), 205, -4],
	["plate_1911", Vector3(-4.6, 0.05, 4.4), -38, -5],
	["portholes", Vector3(3.1, 0.05, 1.0), -72, -2],
	["port_close", Vector3(3.65, 0.05, -0.36), -99, 0],
	["piano", Vector3(0.3, 0.05, -3.2), -6, -12],
	["settees", Vector3(-3.7, 0.05, 0.0), -52, -14],
	["starboard_aft", Vector3(2.85, 0.05, 2.6), 28, -6],
	["aft_door", Vector3(-4.3, 0.05, 1.0), 180, -2],
	["notice", Vector3(-1.3, 0.05, -4.0), 10, 0],
	["table", Vector3(-3.75, 0.05, -2.9), -138, -30],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to door", [Vector3(-4.3, 0.05, -4.3), Vector3(-4.5, 0.05, 1.9), Vector3(-4.3, 0.05, 4.5)]],
	["round the settees", [Vector3(-4.3, 0.05, -4.0), Vector3(-4.5, 0.05, 1.9), Vector3(-4.0, 0.05, 4.05), Vector3(2.5, 0.05, 4.05), Vector3(3.0, 0.05, 1.9), Vector3(3.65, 0.05, -1.9), Vector3(3.4, 0.05, -4.05), Vector3(1.3, 0.05, -3.8), Vector3(-0.6, 0.05, -4.05), Vector3(-4.3, 0.05, -4.0)]],
	["between the settees", [Vector3(-0.6, 0.05, -4.0), Vector3(-0.6, 0.05, 4.1)]],
	["across the middle", [Vector3(-4.3, 0.05, 0), Vector3(3.6, 0.05, 0)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 10.2) < 0.01, "General Room floor is 10.2 m above the sea")
	suite._assert(space.find_child("ShipClock", true, false) != null, "General Room has a working clock")
	# Moving parts for Milestone 3: each hangs from its own hinge, at the keyboard.
	for part: Array in [["PianoLid", Vector3(0.48, 0.714, -5.059), 0.2], ["PianoKeys", Vector3(0.48, 0.668, -5.055), 0.06]]:
		var node := space.find_child(part[0], true, false) as MeshInstance3D
		suite._assert(node != null and node.position.distance_to(part[1]) < 0.01, "%s is a separate node at its hinge" % part[0])
		if node != null:
			var box: AABB = node.get_aabb()
			suite._assert(absf(box.get_center().x) < 0.02 and box.size.x > 1.2 and box.size.y < part[2], "%s spans the keyboard" % part[0])

	# The brass marker at the piano.
	await Story.check_marker(suite, main, space, "PianoHotspot", LOCATION, Vector3(0.3, 0.05, -3.6), ROUTES)
