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
	["from_door", Vector3(-0.95, 0.05, 0), -90, -8],
	["porthole", Vector3(0.75, 0.05, 0), -90, 0],
	["porthole_close", Vector3(1.0, 0.05, 0), -90, 0],
	["exit_door", Vector3(0.95, 0.05, 0), 90, -6],
	["basin", Vector3(-0.85, 0.05, -0.45), 176, -18],
	["berth_forward", Vector3(-0.4, 0.05, 0.1), -52, -22],
	["berth_aft", Vector3(-0.4, 0.05, -0.1), 232, -22],
	["blanket", Vector3(0.0, 0.05, 0.1), -20, -58],
	["rack_and_hooks", Vector3(-0.9, 0.05, 0.4), 0, 8],
	["ceiling", Vector3(-0.8, 0.05, 0.1), -80, 30],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to porthole", [Vector3(-0.95, 0.05, 0), Vector3(1.0, 0.05, 0)]],
	["hooks to basin", [Vector3(-0.9, 0.05, -0.7), Vector3(-0.9, 0.05, 0.4)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var sea: Node3D = main.interior_manager.active_interior_instance.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 1.7) < 0.01, "Cabin floor is 1.7 m above the sea")
	var mesh: Node3D = space.get_node("CabinMesh")
	var triangles := 0
	for mi: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			triangles += mi.mesh.surface_get_array_index_len(i) / 3
	suite._assert(triangles > 20000 and triangles < 100000, "Cabin leaves room for the General Room (%d triangles)" % triangles)

	# At least 0.9 m clear between the berths, from the lobby to the ship's side.
	var state := space.get_world_3d().direct_space_state
	var player: CharacterBody3D = main.player
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 2
	query.exclude = [player.get_rid()]
	var gap := BoxShape3D.new()
	gap.size = Vector3(1.8, 1.4, 0.9)
	query.shape = gap
	query.transform = Transform3D(Basis.IDENTITY, space.to_global(Vector3(0.4, 0.8, 0)))
	suite._assert(state.intersect_shape(query).is_empty(), "Cabin has 0.9 m clear between the berths")

	# Wherever the visitor can stand, nothing visible comes close enough for the camera's
	# near plane to cut it, whichever way it turns. The model itself is tested here, not
	# the simpler walking colliders. The corners of the near plane are 0.14 m from the eye.
	var skin := StaticBody3D.new()
	skin.collision_layer = 1 << 19
	skin.collision_mask = 0
	space.add_child(skin)
	for mi: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
		if mi.name != "Blockers":
			var col := CollisionShape3D.new()
			col.shape = mi.mesh.create_trimesh_shape()
			(col.shape as ConcavePolygonShape3D).backface_collision = true
			skin.add_child(col)
			col.global_transform = mi.global_transform
	await suite._physics(2)
	var body := CapsuleShape3D.new()
	body.radius = 0.33
	body.height = 1.70
	var eye := SphereShape3D.new()
	eye.radius = 0.16
	var spots := 0
	var clipped: Array[Vector3] = []
	for ix in range(-14, 15):
		for iz in range(-12, 13):
			var at := Vector3(ix * 0.1, 0, iz * 0.1)
			query.shape = body
			query.collision_mask = 2
			query.transform = Transform3D(Basis.IDENTITY, space.to_global(at + Vector3(0, 0.88, 0)))
			if not state.intersect_shape(query, 1).is_empty():
				continue
			spots += 1
			query.shape = eye
			query.collision_mask = 1 << 19
			for height: float in [1.57, 1.66]:
				query.transform = Transform3D(Basis.IDENTITY, space.to_global(at + Vector3(0, height, 0)))
				if not state.intersect_shape(query, 1).is_empty():
					clipped.append(at)
	# Prove that the test can see the model: an eye on a berth's post must be caught.
	query.transform = Transform3D(Basis.IDENTITY, space.to_global(Vector3(-0.47, 1.5, 0.53)))
	suite._assert(not state.intersect_shape(query, 1).is_empty(), "The camera check finds a berth post")
	suite._assert(spots > 50 and clipped.is_empty(), "Camera clears berths, walls, pipes and rack at %d standing spots %s" % [spots, clipped])
	skin.queue_free()

	# The passage door is within reach on arrival.
	var door: Node3D = space.get_node("GeneralRoomPassage")
	var arrival: Node3D = space.get_node("CabinArrival")
	suite._assert(arrival.position.distance_to(door.position) < 1.0 and -arrival.global_basis.z.x > 0.99, "CabinArrival faces the porthole, with the door within reach")
