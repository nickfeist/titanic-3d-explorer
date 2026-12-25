extends RefCounted

## Checks and review cameras for the first-class swimming bath.
## All positions are metres from this space's own origin.

const LOCATION := "swimming_bath"
const SPACE := "Swimming Bath"
const ARRIVAL := &""
const SURFACE := "linoleum"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(-0.3, 0.05, 6.2), -12, -8],
	["browne", Vector3(0.9, 0.05, 4.4), -2, -14],
	["forward_corner", Vector3(-1.9, 0.05, -6.2), 208, -14],
	["down_the_bath", Vector3(1.2, 0.05, -6.3), 180, -20],
	["stair", Vector3(1.3, 0.05, -6.2), 235, -42],
	["starboard_walk", Vector3(3.5, 0.05, 3.6), 14, -8],
	["ports", Vector3(-1.9, 0.05, -1.5), -90, -6],
	["dressing_boxes", Vector3(-1.9, 0.05, 1.4), 60, -6],
	["open_box", Vector3(-1.9, 0.05, 2.19), 90, -12],
	["showers", Vector3(-1.3, 0.05, 5.0), 80, -4],
	["clock", Vector3(1.9, 0.05, -6.2), 0, 4],
	["sign", Vector3(-0.3, 0.05, -6.2), 0, 4],
	["gauge", Vector3(0.35, 0.05, 4.2), 0, -16],
	["exit_door", Vector3(-0.1, 0.05, 4.4), 184, -3],
	["ceiling", Vector3(-1.9, 0.05, 4.2), -20, 16],
	["water", Vector3(-1.9, 0.05, 0.6), -68, -38],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["round the bath", [Vector3(-0.3, 0.05, 6.2), Vector3(-0.3, 0.05, 4.65), Vector3(-2.0, 0.05, 4.65), Vector3(-2.0, 0.05, -6.35), Vector3(3.5, 0.05, -6.35), Vector3(3.5, 0.05, 4.2), Vector3(0.85, 0.05, 4.4)]],
	["the showers", [Vector3(-2.0, 0.05, 4.65), Vector3(-2.0, 0.05, 6.4)]],
]


func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var room: Node3D = main.interior_manager.active_interior_instance
	var sea: Node3D = room.get_node("LocalOceanHorizon")
	suite._assert(absf(space.global_position.y - sea.global_position.y - 1.2) < 0.01, "The floor of the bath's room is 1.2 m above the sea")
	var mesh: Node3D = space.get_node("BathMesh")
	var triangles := 0
	for mi: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			triangles += mi.mesh.surface_get_array_index_len(i) / 3
	suite._assert(triangles > 100000 and triangles < 300000, "The room is detailed, and within a room's limit (%d triangles)" % triangles)

	_check_water(suite, space, sea)
	await _check_reduced_motion(suite, space)
	await _check_rail(suite, main, space)
	await _check_eyes(suite, main, space, mesh)

	# The way out is behind the visitor, a step away.
	var door: Node3D = space.get_node("SwimmingBathExitDoor")
	var loc: Dictionary = suite.root.get_node("FactDatabase").get_location(LOCATION)
	var spawn := Vector3(loc["spawn_position"][0], loc["spawn_position"][1], loc["spawn_position"][2])
	suite._assert(spawn.distance_to(door.position) < 1.3 and is_equal_approx(loc["spawn_yaw_deg"], -12.0), "The visitor arrives beside the door, looking down the bath")


## The water has the size in The Shipbuilder and the depth on Olympic's sign, and the sea
## outside, which is higher than its bottom, stays out of it.
func _check_water(suite: SceneTree, space: Node3D, sea: Node3D) -> void:
	var water: PoolWater = space.get_node("Water")
	suite._assert(absf(water.size.y - 9.144) < 0.01 and absf(water.size.x - 4.267) < 0.01, "The bath is 30 by 14 feet")
	suite._assert(absf(water.position.y + 0.69) < 0.01 and absf(water.position.y + 2.05 - 1.36) < 0.01, "The water is 4 feet 5½ inches deep forward (%.3f)" % (water.position.y + 2.05))
	var hollow: Rect2 = sea.hollow
	var at := Vector2(water.position.x, water.position.z)
	suite._assert(hollow.encloses(Rect2(at - water.size / 2.0, water.size)), "The sea is held away from the whole bath")
	var side := space.to_local(Vector3(space.global_position.x + 4.04, 0, 0)).x
	suite._assert(hollow.end.x < side + 4.0, "The sea is still there a little way outside the portholes")


func _check_reduced_motion(suite: SceneTree, space: Node3D) -> void:
	var state: Node = suite.root.get_node("GameState")
	var water: PoolWater = space.get_node("Water")
	var was: bool = state.is_reduced_motion()
	state.set_setting("reduced_motion", true, false)
	var still := water.clock
	await suite._physics(6)
	var rests := water.clock == still
	state.set_setting("reduced_motion", false, false)
	await suite._until(func() -> bool: return water.clock != still)
	suite._assert(rests and water.clock != still, "The water moves, and rests with reduced motion on")
	state.set_setting("reduced_motion", was, false)


## Walking straight at the bath from each side ends at the rail, still on the floor.
func _check_rail(suite: SceneTree, main: Node, space: Node3D) -> void:
	var player: CharacterBody3D = main.player
	var fell: Array[String] = []
	for spec: Array in [["port", Vector3(-2.0, 0.05, 1.0), -90.0], ["aft", Vector3(0.85, 0.05, 4.4), 0.0], ["starboard", Vector3(3.5, 0.05, 1.0), 90.0], ["forward", Vector3(0.4, 0.05, -6.35), 180.0], ["the stair", Vector3(2.55, 0.05, -6.35), 180.0]]:
		player.global_position = space.to_global(spec[1])
		player.velocity = Vector3.ZERO
		await suite._physics(4)
		await suite._walk(player, spec[2], 60)
		var at := space.to_local(player.global_position)
		if at.y < -0.05 or not player.is_on_floor() or Rect2(-1.29, -5.53, 4.27, 9.144).has_point(Vector2(at.x, at.z)):
			fell.append("%s: %s" % [spec[0], at])
	suite._assert(fell.is_empty(), "The rail keeps visitors out of the water on every side %s" % [fell])


## Wherever the visitor can stand, nothing that is drawn comes close enough for the camera's
## near plane to cut it. The model itself is tested here, not the simpler colliders.
func _check_eyes(suite: SceneTree, main: Node, space: Node3D, mesh: Node3D) -> void:
	var state := space.get_world_3d().direct_space_state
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
	var query := PhysicsShapeQueryParameters3D.new()
	query.exclude = [main.player.get_rid()]
	var body := CapsuleShape3D.new()
	body.radius = 0.33
	body.height = 1.70
	var eye := SphereShape3D.new()
	eye.radius = 0.16
	var spots := 0
	var clipped: Array[Vector3] = []
	for ix in range(-40, 41):
		for iz in range(-72, 73):
			var at := Vector3(ix * 0.1, 0, iz * 0.1)
			query.shape = body
			query.collision_mask = 2
			query.transform = Transform3D(Basis.IDENTITY, space.to_global(at + Vector3(0, 0.88, 0)))
			if not state.intersect_shape(query, 1).is_empty():
				continue
			var under := PhysicsRayQueryParameters3D.create(space.to_global(at + Vector3.UP * 0.2), space.to_global(at + Vector3.DOWN * 0.1), 2)
			if state.intersect_ray(under).is_empty():
				continue # Over the water, where nobody can stand.
			spots += 1
			query.shape = eye
			query.collision_mask = 1 << 19
			for height: float in [1.57, 1.66]:
				query.transform = Transform3D(Basis.IDENTITY, space.to_global(at + Vector3(0, height, 0)))
				if not state.intersect_shape(query, 1).is_empty() and at not in clipped:
					clipped.append(at)
	# Prove that the test can see the model: an eye in a column must be caught.
	query.transform = Transform3D(Basis.IDENTITY, space.to_global(Vector3(-1.38, 1.6, 0.0)))
	suite._assert(not state.intersect_shape(query, 1).is_empty(), "The camera check finds a column")
	suite._assert(spots > 800 and clipped.is_empty(), "The camera clears everything at %d standing spots %s" % [spots, clipped.slice(0, 12)])
	skin.queue_free()
