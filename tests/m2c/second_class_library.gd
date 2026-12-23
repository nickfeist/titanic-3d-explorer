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
	["olympic_photograph", Vector3(7.4, 0.05, 1.2), 82, -1],
	["window_close", Vector3(7.7, 0.05, -1.75), -90, -6],
	["aft_window", Vector3(5.9, 0.05, 4.9), -115, -3],
	["ceiling", Vector3(1.5, 0.05, 2.2), 25, 24],
	["dado_close", Vector3(8.1, 0.05, -0.3), -90, -22],
	["bookcase_close", Vector3(0.6, 0.05, -4.6), 12, -6],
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

	# Half of the room budget is for the empty room. F08 may raise this to the full 742,279.
	var triangles := 0
	var finishes := {}
	for mi: MeshInstance3D in space.get_node("LibraryMesh").find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			triangles += mi.mesh.surface_get_array_index_len(i) / 3
			finishes[mi.mesh.surface_get_material(i).resource_name] = true
	suite._assert(triangles > 100000 and triangles <= 371139, "Empty library keeps to half the triangle budget (%d)" % triangles)
	suite._assert(["Room_Sycamore", "Room_Mahogany", "Room_White", "Room_Wilton"].all(func(n: String) -> bool: return finishes.has(n)), "Library has sycamore, mahogany, white and carpet finishes")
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

	# Nobody can leave through a window, on either side or beyond the step.
	var player: CharacterBody3D = main.player
	var kept := true
	for spot: Vector3 in [Vector3(8.2, 0.05, -1.75), Vector3(-8.2, 0.05, -1.75), Vector3(6.6, 0.05, 4.35), Vector3(-6.6, 0.05, 4.35)]:
		player.global_position = space.to_global(spot)
		await suite._walk_to(player, space.to_global(spot + Vector3(3.0 * signf(spot.x), 0, 0)))
		kept = kept and absf(space.to_local(player.global_position).x) < (8.85 if spot.z < 2.6 else 7.25)
	suite._assert(kept, "The promenade can be seen but not entered")
