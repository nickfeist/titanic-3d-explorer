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
	["e89_photograph", Vector3(-0.72, 0.05, -1.08), -128, -10],
	["berth", Vector3(0.0, 0.05, -0.9), 197, -12],
	["washstand", Vector3(-0.1, 0.05, 0.05), -90, -18],
	["basin", Vector3(0.42, 0.05, -0.25), -90, -45],
	["settee", Vector3(0.4, 0.05, 0.15), 82, -14],
	["porthole", Vector3(2.9, 0.05, -1.1), -90, 0],
	["alley", Vector3(0.9, 0.05, -1.1), -90, -3],
	["back_down_alley", Vector3(3.3, 0.05, -1.1), 90, -4],
	["exit_door", Vector3(0.3, 0.05, -0.9), 90, -2],
	["ceiling", Vector3(-0.3, 0.05, -0.9), -140, 32],
]
const ROUTES := [
	["cabin and alley", [Vector3(-0.78, 0.05, -1.1), Vector3(3.3, 0.05, -1.1)]],
	["beside the berth", [Vector3(-0.78, 0.05, -1.1), Vector3(0.2, 0.05, -1.0), Vector3(0.2, 0.05, 0.35)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 3.6) < 0.01, "Stateroom floor is 3.6 m above the sea")
	# For Milestone 3: the basin hangs open from its hinge, and turning it up shuts the case.
	var basin := space.find_child("WashbasinFold", true, false) as MeshInstance3D
	suite._assert(basin != null and basin.position.distance_to(Vector3(1.126, 0.79, -0.267)) < 0.01, "WashbasinFold is a separate node at its hinge")
	if basin != null:
		var open: AABB = basin.get_aabb()
		suite._assert(open.position.x < -0.33 and absf(open.end.x) < 0.02 and open.end.y < 0.03, "WashbasinFold is open, and reaches into the room from its hinge")
		var shut: AABB = Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3.ZERO) * open
		suite._assert(shut.position.x > -0.13 and shut.end.x < 0.13 and shut.position.y > -0.02 and basin.position.y + shut.end.y < 1.16, "Turned up 90 degrees, WashbasinFold fits its case")
	var triangles := 0
	for mi: MeshInstance3D in space.get_node("StateroomMesh").find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			triangles += mi.mesh.surface_get_array_index_len(i) / 3
	suite._assert(triangles > 20000 and triangles < 120000, "Stateroom leaves room for the library (%d triangles)" % triangles)
	# Nothing solid within the clear widths the brief asks for, at chest and eye height.
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 2
	for item: Array in [[Vector3(0.9, 0.5, 0.9), Vector3(0.1, 1.4, 0.2), "0.9 m of clear floor in the cabin"], [Vector3(2.3, 0.5, 0.78), Vector3(2.5, 1.4, -1.1), "0.8 m clear along the alley"]]:
		var box := BoxShape3D.new()
		box.size = item[0]
		query.shape = box
		query.transform = Transform3D(Basis.IDENTITY, space.global_position + item[1])
		var hits: Array = space.get_world_3d().direct_space_state.intersect_shape(query)
		suite._assert(hits.is_empty() or hits.all(func(hit: Dictionary) -> bool: return hit["collider"] == main.player), "Stateroom has " + item[2])
	# Walking straight at the berth, washstand and alley walls keeps the camera clear of them.
	var player: CharacterBody3D = main.player
	for item: Array in [[Vector3(0.2, 0.05, -0.4), Vector3(0, 0, 1.4), "upper berth", 2, 0.41], [Vector3(-0.1, 0.05, 0.1), Vector3(1.4, 0, 0), "washstand", 0, 0.52], [Vector3(2.5, 0.05, -1.1), Vector3(0, 0, 0.8), "alley wall", 2, -1.03]]:
		player.global_position = space.to_global(item[0])
		await suite._walk_to(player, space.to_global(item[0] + item[1]))
		var at := space.to_local(player.global_position)
		suite._assert(at[item[3]] <= item[4], "The %s keeps the camera at least 0.3 m away" % item[2])
