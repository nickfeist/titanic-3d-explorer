extends RefCounted

## Cranes, capstans, cargo winches, hatches and anchor cables, from tools/blender/deck_machinery.py.

const LOCATION := "bow"
## The first is at eye level. The rest are free cameras.
const VIEWS := [
	["00_forecastle", Vector3(2.4, 14.98, -119.2), 180, -8],
	{"name": "01_crane", "from": Vector3(9.8, 16.4, -87.6), "to": Vector3(4.1, 13.6, -91.6), "fov": 72.0},
	{"name": "02_cab", "from": Vector3(7.7, 15.3, -91.9), "to": Vector3(5.3, 14.7, -94.0), "fov": 60.0},
	{"name": "03_jib_head", "from": Vector3(4.6, 17.5, -86.6), "to": Vector3(3.0, 16.9, -87.5), "fov": 55.0},
	{"name": "04_hook", "from": Vector3(1.5, 13.9, -86.6), "to": Vector3(2.0, 13.5, -87.3), "fov": 60.0},
	{"name": "05_pedestal_foot", "from": Vector3(3.5, 12.2, -92.6), "to": Vector3(5.1, 11.3, -94.0)},
	{"name": "06_capstan", "from": Vector3(2.5, 16.5, -116.7), "to": Vector3(3.66, 15.4, -118.1)},
	{"name": "07_winch_hatch", "from": Vector3(3.9, 16.1, -111.0), "to": Vector3(2.2, 15.0, -113.0)},
	{"name": "08_cable", "from": Vector3(1.0, 16.7, -125.4), "to": Vector3(2.0, 15.5, -127.2), "fov": 60.0},
	{"name": "09_forecastle_wide", "from": Vector3(0.0, 21.5, -99.0), "to": Vector3(0.0, 14.5, -116.0)},
	{"name": "10_forward_well", "from": Vector3(0.0, 18.8, -78.5), "to": Vector3(0.0, 12.6, -91.0)},
	{"name": "11_aft_well", "from": Vector3(-8.5, 17.0, 104.5), "to": Vector3(0.5, 12.8, 94.0)},
	{"name": "12_hatch_foremast", "from": Vector3(-2.9, 12.5, -87.4), "to": Vector3(-0.4, 11.1, -89.8)},
	{"name": "13_hatch_forward_aft", "from": Vector3(3.0, 11.9, -85.3), "to": Vector3(1.2, 10.8, -83.4)},
	{"name": "14_hatch_mainmast", "from": Vector3(2.3, 11.6, 97.0), "to": Vector3(0.3, 10.3, 95.3)},
	{"name": "15_hatch_aft_aft", "from": Vector3(-3.1, 11.4, 96.6), "to": Vector3(-1.3, 10.4, 98.4)},
	{"name": "16_gangway", "from": Vector3(2.6, 12.0, -88.7), "to": Vector3(0.9, 11.3, -90.5)},
	{"name": "17_anchor", "from": Vector3(2.5, 16.7, -115.0), "to": Vector3(0.1, 15.0, -116.7)},
	{"name": "18_anchor_shackle", "from": Vector3(-1.3, 15.6, -115.6), "to": Vector3(0.0, 14.85, -115.0), "fov": 60.0},
	{"name": "19_anchor_crown", "from": Vector3(-1.7, 16.4, -119.9), "to": Vector3(0.0, 15.1, -117.9)},
]

## How many of each the ship has, as in the source model, and how many different meshes they share.
const COUNTS := {"CargoCrane": [8, 1], "Capstan": [4, 1], "CargoWinch": [6, 1], "CargoHatch": [7, 7], "AnchorCables": [1, 1], "CentreAnchor": [1, 1]}
## Where the masts pass through two of the hatches, and how far their canvas coats reach.
const MASTS: Array[Vector2] = [Vector2(0.0, -90.5), Vector2(0.0, 95.5)]
const COAT := 0.6
## Of a crane, in its own axes: the head sheave's height, where the fall hangs, and the hook's lowest point.
const FALL := Vector3(7.25, 6.38, 0.0)
const HOOK_Y := 2.5
## What the solids of each sort have in their names.
const SOLIDS := {"CargoCrane": "CraneBase", "Capstan": "Capstan", "CargoWinch": "CargoWinch"}


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var found := {}
	for sort: String in COUNTS:
		found[sort] = []
	var old: Array[String] = []
	for part: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		var sort := String(part.name).get_slice("_", 0)
		if part.mesh == null:
			continue
		if found.has(sort):
			found[sort].append(part)
			continue
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i)
			if material != null and material.resource_name in ["crane_buff", "cab_glass"]:
				old.append(String(part.name))
			if material != null and material.resource_name == "hatch_tarpaulin":
				old.append(String(part.name))
	suite._assert(old.is_empty(), "The old cranes and hatches are gone %s" % [old])
	for sort: String in COUNTS:
		var meshes := {}
		for part: MeshInstance3D in found[sort]:
			meshes[part.mesh] = true
		suite._assert([found[sort].size(), meshes.size()] == COUNTS[sort],
			"The ship has its %d of %s, sharing %d models %s" % [COUNTS[sort][0], sort, COUNTS[sort][1], [found[sort].size(), meshes.size()]])
	_check_falls(suite, found["CargoCrane"])
	_check_tarpaulins(suite, found["CargoHatch"])
	await _check_solids(suite, main, found)


## Looking straight down on a hatch, there is canvas everywhere but at a mast.
func _check_tarpaulins(suite: SceneTree, hatches: Array) -> void:
	var bare: Array[String] = []
	var looked := 0
	for hatch: MeshInstance3D in hatches:
		var cover: TriangleMesh = null
		var rest: Array[TriangleMesh] = []
		for i in hatch.mesh.get_surface_count():
			var one := ArrayMesh.new()
			one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hatch.mesh.surface_get_arrays(i))
			if hatch.mesh.surface_get_material(i).resource_name == "hatch_tarpaulin":
				cover = one.generate_triangle_mesh()
			else:
				rest.append(one.generate_triangle_mesh())
		if cover == null:
			bare.append("%s has no tarpaulin" % hatch.name)
			continue
		# The brackets, cleats and wedges stand up to 0.13 m outside the coaming.
		var half := hatch.mesh.get_aabb().size / 2.0 - Vector3(0.2, 0.0, 0.2)
		for ix in 25:
			for iz in 25:
				var from := Vector3(lerpf(-half.x, half.x, ix / 24.0), 3.0, lerpf(-half.z, half.z, iz / 24.0))
				var at := hatch.global_transform * from
				if MASTS.any(func(mast: Vector2) -> bool: return mast.distance_to(Vector2(at.x, at.z)) < COAT):
					continue
				if absf(from.z) > 1.95 and hatch.mesh.get_aabb().size.z > 4.5:
					continue  # The trunk of the mainmast makes this hatch's box longer than its lid.
				looked += 1
				var hit := cover.intersect_ray(from, Vector3.DOWN)
				if hit.is_empty() or hit["position"].y < 0.6 or rest.any(func(other: TriangleMesh) -> bool:
						var above := other.intersect_ray(from, Vector3.DOWN)
						return not above.is_empty() and above["position"].y > hit["position"].y):
					bare.append("%s at %s" % [hatch.name, from])
	suite._assert(looked > 3500 and bare.is_empty(), "A tarpaulin covers the whole of every hatch: %d places looked at %s" % [looked, bare.slice(0, 5)])


## From the sheave down to the hook there is metal at every height, and the wire hangs plumb.
func _check_falls(suite: SceneTree, cranes: Array) -> void:
	var loose: Array[String] = []
	var heads: Array[Vector3] = []
	for crane: MeshInstance3D in cranes:
		var spans: Array[Vector2] = []
		var faces := crane.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
			if Vector2(middle.x - FALL.x, middle.z).length() < 0.2 and middle.y < FALL.y:
				spans.append(Vector2(minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)), maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y))))
		spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var reached := spans[0].x if spans else INF
		var low := reached
		for span in spans:
			if span.x <= reached + 0.005:
				reached = maxf(reached, span.y)
		if absf(low - HOOK_Y) > 0.03 or reached < FALL.y - 0.1 or crane.global_basis.y.normalized().dot(Vector3.UP) < 0.99999:
			loose.append("%s: from %.2f up to %.2f" % [crane.name, low, reached])
		heads.append(crane.global_transform * FALL)
	suite._assert(cranes.size() == 8 and loose.is_empty(), "Every crane's hook hangs plumb on its wire from the jib's head %s" % [loose])
	var near := INF
	for i in heads.size():
		for j in i:
			near = minf(near, heads[i].distance_to(heads[j]))
	suite._assert(near > 1.2, "The heads of facing jibs stay clear of each other: %.2f m" % near)


## Every solid stands where its model does, at its size, and no walk brushes against one.
func _check_solids(suite: SceneTree, main: Node, found: Dictionary) -> void:
	await suite.physics_frame
	var wrong: Array[String] = []
	var solids: Array[RID] = []
	for sort: String in SOLIDS:
		for part: MeshInstance3D in found[sort]:
			var bounds := part.global_transform * part.mesh.get_aabb()
			var want := bounds.get_center() if sort == "CargoWinch" else part.global_position
			var body: StaticBody3D = null
			for other: StaticBody3D in main.ship_root.find_children("*%s*" % SOLIDS[sort], "StaticBody3D", true, false):
				if Vector2(other.global_position.x - want.x, other.global_position.z - want.z).length() < 0.08:
					body = other
			if body == null:
				wrong.append("%s has no solid" % part.name)
				continue
			solids.append(body.get_rid())
			var shape: Shape3D = (body.get_child(0) as CollisionShape3D).shape
			var size := shape.get_debug_mesh().get_aabb().size
			var foot := body.global_position.y - size.y / 2.0
			if absf(foot - part.global_position.y) > 0.1:
				wrong.append("%s: its solid starts %.2f m from its foot" % [part.name, foot - part.global_position.y])
			var width := 1.20 if sort == "CargoCrane" else 1.24 if sort == "Capstan" else bounds.size.x
			if absf(size.x - width) > 0.06:
				wrong.append("%s: its solid is %.2f m wide, not %.2f" % [part.name, size.x, width])
	suite._assert(solids.size() == 18 and wrong.is_empty(), "Cranes, capstans and winches are solid where they stand %s" % [wrong])

	# The hatches and the anchor are solid from side to side, and count for the walks below.
	var open: Array[String] = []
	var point := PhysicsPointQueryParameters3D.new()
	point.collision_mask = 1
	var places := {}
	for hatch: MeshInstance3D in found["CargoHatch"]:
		places[hatch] = [Vector3(0, 0.4, 0), Vector3(1.8, 0.4, 1.0), Vector3(-1.8, 0.4, 1.0), Vector3(1.8, 0.4, -1.0), Vector3(-1.8, 0.4, -1.0)]
	places[found["CentreAnchor"][0]] = [Vector3(0, 0.4, -0.9), Vector3(1.1, 0.4, -0.9), Vector3(-1.1, 0.4, -0.9), Vector3(1.0, 0.6, 0.4), Vector3(-1.0, 0.6, 0.4), Vector3(0, 0.4, 1.2)]
	for part: MeshInstance3D in places:
		for spot: Vector3 in places[part]:
			point.position = part.global_transform * spot
			var hits: Array[Dictionary] = main.ship_root.get_world_3d().direct_space_state.intersect_point(point)
			if hits.is_empty():
				open.append("%s at %s" % [part.name, spot])
			for hit in hits:
				if hit["rid"] not in solids:
					solids.append(hit["rid"])
	suite._assert(open.is_empty(), "Every hatch and the centre anchor are solid %s" % [open])

	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.35
	query.shape = ball
	query.collision_mask = 1
	var space: PhysicsDirectSpaceState3D = main.ship_root.get_world_3d().direct_space_state
	var ways: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/walkways.json"))
	var close: Array[String] = []
	for walk: Array in ways["walks"]:
		var a: Dictionary = ways["nodes"][walk[0]]
		var b: Dictionary = ways["nodes"][walk[1]]
		if a["place"] != "ship" or b["place"] != "ship":
			continue
		var from := Vector3(a["at"][0], a["at"][1], a["at"][2])
		var to := Vector3(b["at"][0], b["at"][1], b["at"][2])
		var steps := ceili(from.distance_to(to) / 0.25)
		for i in steps + 1:
			query.transform.origin = from.lerp(to, i / float(steps)) + Vector3(0, 0.6, 0)
			if space.intersect_shape(query, 8).any(func(hit: Dictionary) -> bool: return hit["rid"] in solids):
				close.append("%s to %s" % [walk[0], walk[1]])
				break
	suite._assert(close.is_empty(), "Every walk passes the machinery with 0.35 m to spare %s" % [close])
