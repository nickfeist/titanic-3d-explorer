extends RefCounted

## Checks and review cameras for the second-class library.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const Story := preload("res://tests/m2c/story_markers.gd")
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
	["olympic_photograph", Vector3(7.4, 0.05, 1.2), 82, -1],
	["window_close", Vector3(7.7, 0.05, -1.75), -90, -6],
	["aft_window", Vector3(5.9, 0.05, 4.9), -115, -3],
	["ceiling", Vector3(0.3, 0.05, 2.2), 15, 24],
	["dado_close", Vector3(8.1, 0.05, 0.8), -90, -22],
	["bookcase_close", Vector3(0.6, 0.05, -4.6), 12, -6],
	["books_near", Vector3(0.45, 0.05, -5.05), 0, -4],
	["chair_near", Vector3(2.95, 0.05, -1.95), 57, -46],
	["chair_front", Vector3(-0.55, 0.05, -2.95), 90, -38],
	["writing_near", Vector3(8.15, 0.05, -2.2), -14, -44],
	["armchair_near", Vector3(2.2, 0.05, -0.35), 126, -40],
	["curtain_near", Vector3(7.95, 0.05, -1.75), -90, -4],
	["settee", Vector3(3.3, 0.05, 4.5), -70, -14],
	["table_group", Vector3(-0.55, 0.05, -4.3), 135, -22],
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

	# The room budget is 742,279 triangles, and the stateroom shares it.
	var triangles := 0
	var finishes := {}
	for mi: MeshInstance3D in space.get_node("LibraryMesh").find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			triangles += mi.mesh.surface_get_array_index_len(i) / 3
			finishes[mi.mesh.surface_get_material(i).resource_name] = true
	suite._assert(triangles > 100000 and triangles <= 742279, "Library keeps to the room triangle budget (%d)" % triangles)
	suite._assert(["Room_Sycamore", "Room_Mahogany", "Room_White", "Room_Wilton"].all(func(n: String) -> bool: return finishes.has(n)), "Library has sycamore, mahogany, white and carpet finishes")
	suite._assert(["RoomV_Diaper", "RoomV_CurtainSilk", "RoomV_Books", "RoomV_ShadeSilk"].all(func(n: String) -> bool: return finishes.has(n)), "Library has its upholstery, curtains, books and lampshades")
	suite._assert(space.get_node("RoomLighting").transfer != null, "Library uses its baked light")

	# Colliders follow what is drawn, to within a few centimetres.
	var world := space.get_world_3d().direct_space_state
	var hit := func(from: Vector3, to: Vector3) -> Vector3:
		var query := PhysicsRayQueryParameters3D.create(space.to_global(from), space.to_global(to), 2)
		var found: Dictionary = world.intersect_ray(query)
		return space.to_local(found["position"]) if found else Vector3.INF
	var good := true
	for x: float in [-3.6, 3.6]:
		for z: float in [-3.2, 0.0, 3.2]:
			for y_half: Vector2 in [Vector2(0.5, 0.24), Vector2(1.7, 0.2)]:
				var at: Vector3 = hit.call(Vector3(x + 1.2, y_half.x, z), Vector3(x, y_half.x, z))
				good = good and absf(at.x - x - y_half.y) < 0.02
	suite._assert(good, "Six pedestals and columns are solid at the right size")
	suite._assert(absf(hit.call(Vector3(1.8, 0.5, -4), Vector3(1.8, 0.5, -6.2)).z + 5.62) < 0.03 \
			and absf(hit.call(Vector3(1.8, 1.5, -4), Vector3(1.8, 1.5, -6.2)).z + 5.78) < 0.03, "Bookcase is solid, with its shelves set back above the cupboards")

	# The routes stay 1.2 m wide between the furniture, and every seat and table is solid.
	var boxes: PackedVector3Array = space.get_node("InteriorColliders").boxes
	var pieces := 0
	var narrow := INF
	for b in range(0, boxes.size(), 2):
		var at := boxes[b]
		var half := boxes[b + 1] * 0.5
		# Walls, floor and ceiling are longer than any piece of furniture.
		if maxf(half.x, half.z) > 3.0 or at.y > 1.3:
			continue
		pieces += 1
		for route: Array in ROUTES:
			for n in route[1].size() - 1:
				var a: Vector3 = route[1][n]
				var c: Vector3 = route[1][n + 1]
				for step in 101:
					var p := a.lerp(c, step / 100.0)
					narrow = minf(narrow, Vector2(maxf(absf(p.x - at.x) - half.x, 0), maxf(absf(p.z - at.z) - half.z, 0)).length())
	suite._assert(pieces >= 70 and narrow >= 0.6, "Both routes are 1.2 m wide past %d solid pieces (nearest %.2f m)" % [pieces, narrow])
	suite._assert(absf(hit.call(Vector3(-1.98, 1.4, -2.95), Vector3(-1.98, 0.1, -2.95)).y - 0.70) < 0.02 \
			and absf(hit.call(Vector3(8.4, 1.4, -3.175), Vector3(8.4, 0.1, -3.175)).y - 0.75) < 0.02 \
			and absf(hit.call(Vector3(-3.67, 1.4, 5.65), Vector3(-3.67, 0.1, 5.65)).y - 1.08) < 0.02, "A reading table, a writing table and a settee are solid at the right height")

	# Every window can be approached from the loop, to within arm's length of the sill.
	var reached := 0
	for side: float in [-1.0, 1.0]:
		for z: float in [-4.6, -1.75, 1.1, 4.35]:
			var wall := 8.85 if z < 2.6 else 7.25
			main.player.global_position = space.to_global(Vector3(side * 5.8, 0.05, z))
			await suite._walk_to(main.player, space.to_global(Vector3(side * (wall - 0.5), 0.05, z)))
			if wall - absf(space.to_local(main.player.global_position).x) < 0.7:
				reached += 1
	suite._assert(reached == 8, "Every window can be approached (%d of 8)" % reached)

	# Nobody can leave through a window, on either side or beyond the step.
	var player: CharacterBody3D = main.player
	var kept := true
	for spot: Vector3 in [Vector3(8.2, 0.05, -1.75), Vector3(-8.2, 0.05, -1.75), Vector3(6.6, 0.05, 4.35), Vector3(-6.6, 0.05, 4.35)]:
		player.global_position = space.to_global(spot)
		await suite._walk_to(player, space.to_global(spot + Vector3(3.0 * signf(spot.x), 0, 0)))
		kept = kept and absf(space.to_local(player.global_position).x) < (8.85 if spot.z < 2.6 else 7.25)
	suite._assert(kept, "The promenade can be seen but not entered")

	# The brass marker by the bookcase.
	await Story.check_marker(suite, main, space, "LibraryHotspot", LOCATION, Vector3(-0.5, 0.05, -4.2), ROUTES)
