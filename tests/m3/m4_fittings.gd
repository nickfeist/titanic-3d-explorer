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
	{"name": "09_telegraph_bridge", "from": Vector3(5.3, 20.1, -75.2), "to": Vector3(4.2, 19.4, -76.05), "fov": 65.0},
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
		if part_name.begins_with("RailingsAndStays_Graphite"):
			wires.append(part.global_transform * part.mesh.get_faces())
	suite._assert(old.is_empty(), "The old vents, hawsers and lamps are gone %s" % [old])

	for sort: String in COUNTS:
		var meshes := {}
		for part: MeshInstance3D in found[sort]:
			meshes[part.mesh] = true
		suite._assert([found[sort].size(), meshes.size()] == COUNTS[sort],
			"The ship keeps its %d of %s, sharing %d models %s" % [COUNTS[sort][0], sort, COUNTS[sort][1], [found[sort].size(), meshes.size()]])

	var boxes: Array[AABB] = []
	for shape: CollisionShape3D in main.ship_root.find_children("*", "CollisionShape3D", true, false):
		if shape.shape is BoxShape3D and String(shape.get_parent().name).trim_prefix("Vent") in ["1", "-1"]:
			var size: Vector3 = (shape.shape as BoxShape3D).size
			boxes.append(AABB(shape.global_position - size / 2.0, size))
	var inside := 0
	for box in boxes:
		for part: MeshInstance3D in found["CowlVent"]:
			var bounds := part.global_transform * part.mesh.get_aabb()
			if box.grow(0.3).has_point(part.global_position + Vector3.UP):
				# The top of the cowl is above the head of a visitor.
				var fits := bounds.position.x >= box.position.x and bounds.end.x <= box.end.x and bounds.position.z >= box.position.z and bounds.end.z <= box.end.z
				inside += int(fits)
	suite._assert(boxes.size() == 2 and inside == 2, "The two forward vents stay inside their colliders %s" % [[boxes.size(), inside]])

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


func _cuts(faces: PackedVector3Array, a: Vector3, b: Vector3) -> bool:
	for i in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false
