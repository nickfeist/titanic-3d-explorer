extends RefCounted

## Cowl and mushroom vents, bollards, hawsers, fairleads, telegraphs and lamps on the open
## decks, from tools/blender/deck_fittings.py.

const LOCATION := "boat_deck"
## The first is at eye level. The rest are free cameras, 0.5 to 1.5 m from the object.
const VIEWS := [
	["00_boat_deck", Vector3(8.1, 18.08, -62.5), 180, -6],
	{"name": "01_cowl_mouth", "from": Vector3(7.5, 20.0, -50.5), "to": Vector3(8.0, 19.35, -49.2)},
	{"name": "02_cowl_foot", "from": Vector3(9.1, 18.7, -47.7), "to": Vector3(8.1, 18.1, -48.5)},
	{"name": "03_cowl_guy", "from": Vector3(-7.0, 20.3, -15.2), "to": Vector3(-8.4, 19.6, -16.6), "fov": 65.0},
	{"name": "04_mushroom", "from": Vector3(9.1, 19.15, 10.2), "to": Vector3(8.4, 18.4, 11.0)},
	{"name": "05_bollards", "from": Vector3(3.5, 15.6, -114.0), "to": Vector3(4.4, 14.9, -115.0)},
	{"name": "06_hawser", "from": Vector3(5.2, 14.9, -99.6), "to": Vector3(5.9, 13.9, -100.5)},
	{"name": "07_fairlead", "from": Vector3(6.6, 14.9, -101.9), "to": Vector3(7.25, 14.1, -102.8)},
	{"name": "08_telegraph", "from": Vector3(5.9, 17.95, 123.1), "to": Vector3(6.44, 17.6, 123.95)},
	{"name": "09_telegraph_bridge", "from": Vector3(9.1, 20.1, -75.2), "to": Vector3(8.0, 19.4, -76.05), "fov": 65.0},
	{"name": "10_lamp", "from": Vector3(13.0, 20.2, 3.4), "to": Vector3(13.74, 20.0, 4.0)},
	{"name": "11_ceiling_lamp", "from": Vector3(11.2, 16.85, 1.4), "to": Vector3(11.8, 17.36, 2.0)},
]

## How many the ship had before the new models, and how many different meshes they share.
const COUNTS := {"CowlVent": [13, 2], "MushroomVent": [16, 1], "Bollards": [22, 2], "Hawser": [8, 1],
	"Fairlead": [6, 1], "DeckTelegraph": [9, 1], "LampPost": [36, 2], "CeilingLamp": [30, 1]}


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var found := {}
	for sort: String in COUNTS:
		found[sort] = []
	var old: Array[String] = []
	var wires: Array[PackedVector3Array] = []
	for part: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var part_name := String(part.name)
		var sort := part_name.get_slice("_", 0)
		if found.has(sort):
			found[sort].append(part)
			continue
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i)
			var finish := material.resource_name if material != null else ""
			# Throats, coils and dials that are still joined to the big meshes.
			if finish == "cowl_red" or (part_name.begins_with("DeckhouseJoinery") and finish == "Hemp") \
					or (part_name.begins_with("BoatGear") and finish.begins_with("Nightglow")):
				old.append("%s: %s" % [part_name, finish])
		if part_name.begins_with("RailingsAndStays_") and part_name.contains("Graphite"):
			wires.append(part.global_transform * part.mesh.get_faces())
	suite._assert(old.is_empty(), "The old vents, hawsers and lamps are gone %s" % [old])

	for sort: String in COUNTS:
		var meshes := {}
		for part: MeshInstance3D in found[sort]:
			meshes[part.mesh] = true
		suite._assert([found[sort].size(), meshes.size()] == COUNTS[sort],
			"The ship keeps its %d of %s, sharing %d models %s" % [COUNTS[sort][0], sort, COUNTS[sort][1], [found[sort].size(), meshes.size()]])

	await _check_vent_solids(suite, main, found["CowlVent"])

	var touching: Array[String] = []
	for part: MeshInstance3D in found["CowlVent"]:
		var shape := part.mesh.create_trimesh_shape()
		var into := part.global_transform.affine_inverse()
		var bounds := part.mesh.get_aabb()
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		for wire in wires:
			for i in range(0, wire.size(), 3):
				var a := into * wire[i]
				var b := into * wire[i + 1]
				if bounds.intersects_segment(a, b) and _cuts(faces, a, b):
					touching.append(String(part.name))
					break
	suite._assert(not wires.is_empty() and touching.is_empty(), "No cowl vent touches a guy wire %s" % [touching])


## Every vent and its solid must have the same place, size and shape, and no walk that the
## directions use may brush against one.
func _check_vent_solids(suite: SceneTree, main: Node, vents: Array) -> void:
	await suite.physics_frame
	var space: PhysicsDirectSpaceState3D = main.ship_root.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.05
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	var wrong: Array[String] = []
	for part: MeshInstance3D in vents:
		var body: StaticBody3D = null
		for other: StaticBody3D in main.ship_root.find_children("CowlVent_*", "StaticBody3D", true, false):
			if other.global_position.distance_to(part.global_position) < 0.05:
				body = other
		if body == null:
			wrong.append("%s has no solid" % part.name)
			continue
		var bounds := part.global_transform * part.mesh.get_aabb()
		var solid := AABB(body.global_position, Vector3.ZERO)
		for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			for point in (shape.shape as ConvexPolygonShape3D).points:
				solid = solid.expand(shape.global_transform * point)
		if not bounds.grow(0.05).encloses(solid):
			wrong.append("%s: its solid is larger than it is, %s and %s" % [part.name, solid, bounds])
		var outside := 0
		var faces := part.mesh.get_faces()
		for i in range(0, faces.size(), 30):
			query.transform.origin = part.global_transform * faces[i]
			if query.transform.origin.y < part.global_position.y + 0.1:
				continue
			if not space.intersect_shape(query, 8).any(func(hit: Dictionary) -> bool: return hit["collider"] == body):
				outside += 1
		if outside > 0:
			wrong.append("%s: %d points stand out of its solid" % [part.name, outside])
	suite._assert(vents.size() == 13 and wrong.is_empty(), "The solid of every cowl vent has its shape %s" % [wrong])

	var ways: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/walkways.json"))
	var close: Array[String] = []
	for walk: Array in ways["walks"]:
		var ends: Array[Vector3] = []
		for id: String in [walk[0], walk[1]]:
			if ways["nodes"][id]["place"] == "ship":
				ends.append(Vector3(ways["nodes"][id]["at"][0], ways["nodes"][id]["at"][1], ways["nodes"][id]["at"][2]))
		if ends.size() < 2:
			continue
		for part: MeshInstance3D in vents:
			var gap := part.global_position.distance_to(Geometry3D.get_closest_point_to_segment(part.global_position, ends[0], ends[1]))
			if gap < 1.15:
				close.append("%s to %s: %.2f m from %s" % [walk[0], walk[1], gap, part.name])
	suite._assert(close.is_empty(), "Every walk passes 1.15 m or more from the middle of a cowl vent %s" % [close])


func _cuts(faces: PackedVector3Array, a: Vector3, b: Vector3) -> bool:
	for i in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false
