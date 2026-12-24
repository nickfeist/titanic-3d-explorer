extends RefCounted

## The rails and stair handrails of the open decks, from tools/blender/railings.py, and the solid
## shapes that stand for them.

const DeckColliderBuilder := preload("res://scripts/world/deck_collider_builder.gd")
const LOCATION := "boat_deck"
## The first is at eye level. The rest are free cameras, 0.5 to 1.5 m from the object.
const VIEWS := [
	["00_straight_run", Vector3(12.9, 17.7, -12.0), 215, -22],
	{"name": "01_post_foot", "from": Vector3(13.3, 18.25, -2.1), "to": Vector3(13.95, 17.9, -2.75)},
	{"name": "02_corner", "from": Vector3(12.8, 19.4, 74.7), "to": Vector3(13.7, 18.7, 75.65)},
	{"name": "03_davit_gap", "from": Vector3(12.7, 19.1, 45.2), "to": Vector3(13.95, 18.3, 46.2), "fov": 65.0},
	{"name": "04_stair_top", "from": Vector3(6.6, 15.5, -97.7), "to": Vector3(7.9, 14.3, -96.3), "fov": 65.0},
	{"name": "05_stair_foot", "from": Vector3(6.2, 12.3, -90.6), "to": Vector3(6.75, 11.3, -92.0), "fov": 65.0},
	{"name": "06_bow_point", "from": Vector3(0.7, 17.6, -132.0), "to": Vector3(0.0, 16.7, -133.5), "fov": 65.0},
	{"name": "07_stern_curve", "from": Vector3(0.9, 15.7, 132.6), "to": Vector3(1.8, 14.8, 134.0), "fov": 65.0},
	{"name": "08_officers_roof", "from": Vector3(5.7, 22.3, -62.2), "to": Vector3(6.54, 21.6, -63.4), "fov": 65.0},
	{"name": "09_docking_bridge", "from": Vector3(6.3, 18.3, 124.2), "to": Vector3(6.4, 17.4, 123.0), "fov": 75.0},
	{"name": "10_someone_leaning", "from": Vector3(12.9, 16.5, -7.7), "to": Vector3(13.8, 15.9, -6.5), "fov": 65.0},
	{"name": "11_landing", "from": Vector3(9.1, 14.0, 92.5), "to": Vector3(10.2, 12.6, 91.55), "fov": 75.0},
]

## Where a rail stands: on the deck below its middle line, away from the posts.
const RAILS := {
	"Boat Deck": Vector3(13.955, 17.678, 10.4), "Promenade": Vector3(13.99, 14.783, 10.9),
	"break of the forecastle": Vector3(0.7, 13.64, -96.43), "Docking Bridge": Vector3(0.7, 16.52, 124.90),
	"end of the Boat Deck": Vector3(0.7, 17.86, 75.69), "break of the poop": Vector3(0.7, 12.81, 102.53),
	"terrace": Vector3(0.7, 15.15, 86.82), "brow": Vector3(0.7, 15.72, -80.70),
}
const DAVITS: Array[Vector2] = [Vector2(-74.40, -73.56), Vector2(-71.33, -65.81), Vector2(-58.25, -57.31), Vector2(-49.75, -48.81),
	Vector2(-41.25, -40.41), Vector2(28.85, 29.69), Vector2(37.25, 38.19), Vector2(45.75, 46.69), Vector2(54.25, 55.19), Vector2(62.75, 63.59)]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var rails: Array[MeshInstance3D] = []
	for part: MeshInstance3D in main.ship_root.find_children("RailingsAndStays_Rail_*", "MeshInstance3D", true, false):
		rails.append(part)
	suite._assert(rails.size() >= 20, "The rails are in stretches that can be skipped: %d" % rails.size())

	var wrong: Array[String] = []
	for place: String in RAILS:
		for side: float in [-1.0, 1.0]:
			var foot: Vector3 = RAILS[place] * Vector3(side, 1, 1)
			var top := _hit(rails, foot + Vector3(0, 1.5, 0), foot + Vector3(0, 0.9, 0))
			if absf(top.y - foot.y - 1.04) > 0.012:
				wrong.append("%s: %.3f" % [place, top.y - foot.y])
	suite._assert(wrong.is_empty(), "The top of every rail is 1.04 m above its deck %s" % [wrong])

	var inside: Array[String] = []
	for davit in DAVITS:
		for part_way: float in [0.02, 0.25, 0.5, 0.75, 0.98]:
			var z := lerpf(davit.x, davit.y, part_way)
			var y := DeckColliderBuilder.sample_boat_deck_y(z)
			for side: float in [-1.0, 1.0]:
				for height: float in [0.25, 0.5, 0.75, 1.0]:
					if _hit(rails, Vector3(side * 14.4, y + height, z), Vector3(side * 11.0, y + height, z)) != Vector3.INF:
						inside.append("%.1f, %.2f, %.1f" % [side, height, z])
	suite._assert(inside.is_empty(), "No rail passes through a davit frame or a cutter %s" % [inside])

	await suite.physics_frame
	var space: PhysicsDirectSpaceState3D = main.ship_root.get_world_3d().direct_space_state
	var hollow: Array[String] = []
	var solid := 0
	for part: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		var sort := String(part.name).get_slice("_", 0)
		if sort not in ["CowlVent", "DeckTelegraph"] or (sort == "DeckTelegraph" and part.global_position.z > -76.0):
			continue
		# The inner pair stands in the only way across the bridge: see deck_collider_builder.gd.
		if sort == "DeckTelegraph" and absf(part.global_position.x) < 5.0:
			continue
		solid += 1
		var query := PhysicsPointQueryParameters3D.new()
		query.position = part.global_position + Vector3.UP * 0.9
		query.collision_mask = 1
		if space.intersect_point(query).is_empty():
			hollow.append(String(part.name))
	suite._assert(solid == 15 and hollow.is_empty(), "All 13 cowl vents and the telegraphs on the bridge wings are solid: %d %s" % [solid, hollow])

	# At knee and chest height, no way out is as wide as a visitor's shoulders.
	var open: Array[String] = []
	for side: float in [-1.0, 1.0]:
		var tries: Array[PackedVector3Array] = []
		for i in 380:
			var z := -76.3 + i * 0.4
			tries.append(PackedVector3Array([Vector3(side * 8.9, DeckColliderBuilder.sample_boat_deck_y(z), z), Vector3(side * 5.4, 0, 0)]))
		for i in 230:
			var z := -18.6 + i * 0.4
			tries.append(PackedVector3Array([Vector3(side * 12.9, DeckColliderBuilder.sample_a_deck_y(z), z), Vector3(side * 1.4, 0, 0)]))
		for i in 88:
			var z := -132.0 + i * 0.4
			tries.append(PackedVector3Array([Vector3(0, DeckColliderBuilder.sample_forecastle_y(z), z), Vector3(side * 10.0, 0, 0)]))
		for i in 78:
			var z := 102.8 + i * 0.4
			tries.append(PackedVector3Array([Vector3(side * 0.2, DeckColliderBuilder.sample_poop_deck_y(z), z), Vector3(side * 13.0, 0, 0)]))
		for x: float in [0.0, 0.4, 0.8]:
			tries.append(PackedVector3Array([Vector3(side * x, 15.75, -131.6), Vector3(0, 0, -2.2)]))
			tries.append(PackedVector3Array([Vector3(side * x, 13.9, 133.2), Vector3(0, 0, 1.6)]))
			tries.append(PackedVector3Array([Vector3(side * (9.8 + x * 0.8), 11.70, 92.1), Vector3(0, 0, -1.4)]))
			tries.append(PackedVector3Array([Vector3(side * x, 16.52, 123.9), Vector3(0, 0, -1.4)]))
		for ray in tries:
			for height: float in [0.35, 0.9]:
				var from := ray[0] + Vector3.UP * height
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ray[1], 1)).is_empty():
					open.append("%.1v" % from)
	suite._assert(open.is_empty(), "Every rail and every gap for a davit is closed to a visitor %s" % [open.slice(0, 12)])


## The nearest place where a line meets a rail, or INF.
func _hit(rails: Array[MeshInstance3D], from: Vector3, to: Vector3) -> Vector3:
	var best := Vector3.INF
	for part in rails:
		if not (part.global_transform * part.get_aabb()).grow(0.01).intersects_segment(from, to):
			continue
		var into := part.global_transform.affine_inverse()
		var found := part.mesh.generate_triangle_mesh().intersect_segment(into * from, into * to)
		if not found.is_empty():
			var at: Vector3 = part.global_transform * (found["position"] as Vector3)
			if best == Vector3.INF or from.distance_to(at) < from.distance_to(best):
				best = at
	return best
