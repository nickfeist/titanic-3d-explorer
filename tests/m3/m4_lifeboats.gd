extends RefCounted

## Lifeboats, cutters, collapsibles, covers, davits and falls, from tools/blender/lifeboats.py.

const DeckColliderBuilder := preload("res://scripts/world/deck_collider_builder.gd")
const LOCATION := "boat_deck"
const VIEWS := [
	["00_boat_from_deck", Vector3(9.6, 17.68, 36.6), 236, -14],
	{"name": "01_planks", "from": Vector3(10.2, 19.2, 32.4), "to": Vector3(11.0, 18.85, 33.3), "fov": 60.0},
	{"name": "02_bow", "from": Vector3(9.7, 19.7, 45.2), "to": Vector3(12.0, 18.85, 47.6), "fov": 65.0},
	{"name": "03_rudder_stern", "from": Vector3(10.4, 19.0, 47.1), "to": Vector3(12.1, 18.7, 45.4), "fov": 62.0},
	{"name": "04_cover_lashings", "from": Vector3(9.9, 20.3, 43.6), "to": Vector3(11.4, 19.3, 42.2), "fov": 62.0},
	{"name": "05_cutter_inside", "from": Vector3(12.0, 20.9, -67.4), "to": Vector3(13.4, 19.0, -69.9), "fov": 62.0},
	{"name": "06_cutter_outside", "from": Vector3(20.5, 20.6, -64.0), "to": Vector3(12.6, 19.7, -69.4), "fov": 55.0},
	{"name": "07_collapsible", "from": Vector3(7.2, 19.9, -66.2), "to": Vector3(9.3, 18.6, -69.0), "fov": 65.0},
	{"name": "08_davit_foot", "from": Vector3(11.5, 19.3, 37.8), "to": Vector3(13.4, 18.1, 37.7), "fov": 60.0},
	{"name": "09_blocks_falls", "from": Vector3(10.4, 20.6, 36.2), "to": Vector3(12.2, 20.55, 37.5), "fov": 70.0},
	["10_row", Vector3(9.4, 17.68, 28.2), 197, 1],
	{"name": "11_row_from_sea", "from": Vector3(27.0, 21.5, 26.0), "to": Vector3(12.0, 18.6, 45.0), "fov": 60.0},
]

## Repeats tools/blender/lifeboats.py: from the centreline, and ship z, of each pair.
const BOATS: Array[Vector2] = [Vector2(10.99, -62.03), Vector2(11.56, -53.53), Vector2(12.26, -45.03),
	Vector2(12.15, 33.47), Vector2(12.15, 41.97), Vector2(12.15, 50.47), Vector2(12.15, 58.97)]
const CUTTER := Vector2(13.4, -69.65)
const COLLAPSIBLES := {"A": Vector2(3.6, -64.63), "B": Vector2(-3.6, -64.63), "C": Vector2(9.2, -68.9), "D": Vector2(-9.2, -68.9)}
const SHAPE := {"HALF_LENGTH": 3.57, "HALF_BEAM": 1.27, "POST": 0.034, "LACE": 0.72, "GRIPE": 1.44}
## What the ship has of each sort, and how many models they share.
const COUNTS := {"Lifeboat": [16, 2], "Collapsible": [4, 2], "BoatGear": [14, 1], "DavitFrame": [22, 2], "DavitArm": [32, 1], "BoatFalls": [4, 4]}
const THWARTS: Array[float] = [-1.42, -0.5, 0.46, 1.36]
const OARS: Array[float] = [0.22, 0.32, 0.42]
const OAR_THICK := 0.048
## The cabs on the wings of the bridge, mirrored to port, with a little to spare.
const WING_CAB := AABB(Vector3(8.6, 18.0, -76.8), Vector3(2.75, 3.4, 3.0))


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var found := {}
	for sort: String in COUNTS:
		found[sort] = []
	var old: Array[String] = []
	for part: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		var sort := String(part.name).get_slice("_", 0)
		if part.mesh != null and found.has(sort):
			found[sort].append(part)
		elif part.name in ["Lifeboats", "Davits"]:
			old.append(String(part.name))
	suite._assert(old.is_empty(), "The old boats and davits are gone %s" % [old])
	for sort: String in COUNTS:
		var meshes := {}
		for part: MeshInstance3D in found[sort]:
			meshes[part.mesh] = true
		suite._assert([found[sort].size(), meshes.size()] == COUNTS[sort],
			"The ship has its %d of %s, sharing %d models %s" % [COUNTS[sort][0], sort, COUNTS[sort][1], [found[sort].size(), meshes.size()]])
	_check_places(suite, main)
	_check_shader(suite, main)
	_check_covers(suite, found["BoatGear"])
	_check_oars(suite, main)
	_check_falls(suite, main, found["BoatFalls"])
	_check_solids(suite, main)


func _check_places(suite: SceneTree, main: Node) -> void:
	var wrong: Array[String] = []
	var places := {}
	for i in 16:
		var at := CUTTER if i < 2 else BOATS[(i - 2) >> 1]
		places["Lifeboat_%02d" % (i + 1)] = Vector2(at.x * (1 if i % 2 == 0 else -1), at.y)
	for id: String in COLLAPSIBLES:
		places["Collapsible_" + id] = COLLAPSIBLES[id]
	for id: String in places:
		var boat := main.ship_root.find_child(id, true, false) as MeshInstance3D
		if boat == null:
			wrong.append(id + " is missing")
			continue
		var p := boat.global_position
		var deck: float = 20.93 if id.right(1) in ["A", "B"] else DeckColliderBuilder.sample_boat_deck_y(p.z) + (0.1 if id in ["Lifeboat_01", "Lifeboat_02"] else 0.0)
		if Vector2(p.x, p.z).distance_to(places[id]) > 0.01 or absf(p.y - deck) > 0.05:
			wrong.append("%s at %s" % [id, p])
	suite._assert(places.size() == 20 and wrong.is_empty(), "All 20 boats are at their places, odd numbers to starboard %s" % [wrong])


## The numbers in the shader are those of the models.
func _check_shader(suite: SceneTree, main: Node) -> void:
	var code := FileAccess.get_file_as_string("res://assets/materials/cloth_wind.gdshader")
	var number := RegEx.create_from_string("vec2\\((-?[0-9.]+), (-?[0-9.]+)\\)")
	var listed: Array[Vector2] = []
	for hit in number.search_all(code.get_slice("BOATS[7] = {", 1).get_slice("};", 0)):
		listed.append(Vector2(hit.get_string(1).to_float(), hit.get_string(2).to_float()))
	var wrong: Array[String] = []
	for id: String in SHAPE:
		if not is_equal_approx(code.get_slice("const float %s = " % id, 1).to_float(), SHAPE[id]):
			wrong.append(id)
	for i in BOATS.size():
		for side in [1, -1]:
			var number_of := 2 * i + (3 if side > 0 else 4)
			var cover := main.ship_root.find_child("BoatGear_BoatCanvas" + ("" if number_of == 3 else "_%02d" % number_of), true, false) as Node3D
			if cover == null or i >= listed.size() or Vector2(cover.global_position.x, cover.global_position.z).distance_to(Vector2(listed[i].x * side, listed[i].y)) > 0.01:
				wrong.append("the cover of boat %d" % number_of)
	suite._assert(listed == BOATS and wrong.is_empty(), "The wind moves the covers where the boats are %s" % [wrong])


## The cloth clears the hull under it everywhere, so no plank or gunwale shows through.
func _check_covers(suite: SceneTree, covers: Array) -> void:
	var wrong: Array[String] = []
	var cloth: ArrayMesh = (covers[0] as MeshInstance3D).mesh
	var half: float = SHAPE["HALF_LENGTH"]
	for i in cloth.get_surface_count():
		if cloth.surface_get_material(i).resource_name != "BoatCanvas":
			continue
		for v: Vector3 in cloth.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var beam: float = SHAPE["POST"] + (SHAPE["HALF_BEAM"] - SHAPE["POST"]) * pow(maxf(1.0 - pow(minf(absf(v.z) / half, 1.0), 2.7), 0.0), 0.7)
			var sheer := 1.6 + 0.25 * pow(minf(absf(v.z) / half, 1.0), 2.2)
			if absf(v.z) < half and v.y < sheer + 0.02 and absf(v.x) < beam + 0.044:
				wrong.append(str(v))
	suite._assert(wrong.is_empty(), "The covers lie outside the gunwales %s" % [wrong.slice(0, 4)])


## Every oar rests on every thwart below it.
func _check_oars(suite: SceneTree, main: Node) -> void:
	var boat := main.ship_root.find_child("Lifeboat_01", true, false) as MeshInstance3D
	var solid := boat.mesh.generate_triangle_mesh()
	var wrong: Array[String] = []
	var looked := 0
	for z in THWARTS:
		var plain := solid.intersect_ray(Vector3(0.52, 0.9, z), Vector3.DOWN)
		for side in [-1, 1]:
			for x in OARS:
				var top := solid.intersect_ray(Vector3(side * x, 0.9, z), Vector3.DOWN)
				if plain.is_empty() or top.is_empty():
					wrong.append("nothing at %s" % Vector2(side * x, z))
					continue
				var thick: float = top["position"].y - plain["position"].y
				var under := solid.intersect_ray(Vector3(side * x, plain["position"].y - 0.01, z), Vector3.UP)
				looked += 1
				# Looms are 48 mm thick, and blades 14 mm or more about the same middle.
				if thick < 0.02 or thick > OAR_THICK + 0.012 or under.is_empty() or under["position"].y > plain["position"].y + 0.022:
					wrong.append("%s: %.3f" % [Vector2(side * x, z), thick])
	suite._assert(looked == 24 and wrong.is_empty(), "The oars rest on the thwarts of the cutters %s" % [wrong])


func _check_falls(suite: SceneTree, main: Node, falls: Array) -> void:
	var inside := 0
	var corners := 0
	var into: Transform3D = main.ship_root.global_transform.affine_inverse()
	for part: MeshInstance3D in falls:
		for v in part.mesh.get_faces():
			var p := into * part.global_transform * v
			corners += 1
			inside += int(WING_CAB.has_point(Vector3(absf(p.x), p.y, p.z)))
	suite._assert(corners > 1000 and inside == 0, "No fall hangs inside a wing cab of the bridge (%d corners)" % inside)


## Visitors are kept off the boats, and the solids of the two on the deck hold them whole.
func _check_solids(suite: SceneTree, main: Node) -> void:
	var wrong: Array[String] = []
	for side in [-1, 1]:
		var boat := main.ship_root.find_child("Collapsible_" + ("C" if side > 0 else "D"), true, false) as MeshInstance3D
		var body := main.ship_root.find_child("Collapsible%d" % side, true, false) as StaticBody3D
		var size: Vector3 = ((body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size
		var solid := AABB(body.global_position - size / 2.0, size)
		var bounds := boat.global_transform * boat.mesh.get_aabb()
		if not solid.grow(0.03).encloses(bounds) or solid.size.y > bounds.size.y + 0.25:
			wrong.append("%s: solid %s, boat %s" % [boat.name, solid, bounds])
	suite._assert(wrong.is_empty(), "The collapsibles on the deck are solid at their size %s" % [wrong])
