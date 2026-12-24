extends RefCounted

## Everyday props set out in finished places, to test and photograph them. F20 to F22 decide
## where props really go. rest() is the useful part for them: it finds the visible surface
## under a point, which can be a few millimetres from the invisible collider.

const SCENES := "res://scenes/props/life/"
const CATALOGUE := "res://assets/models/props/life/catalogue.json"
## Place -> where it is, what is set out as [prop, point to drop from, yaw], and views as
## [name, eye, target], with a narrower field of view in degrees for a close look. Rooms use their own coordinates and the deck uses the ship's.
const PLACES := {
	"library": {"location": "second_class", "transfer": "second_class_library",
		"props": [["book_open", Vector3(1.60, 1.2, -2.74), 15], ["cup_saucer", Vector3(1.95, 1.2, -3.08), 40], ["spectacles", Vector3(1.76, 1.2, -3.08), -20],
			["newspaper_folded", Vector3(2.62, 1.2, 3.20), 20], ["pipe_tobacco", Vector3(2.36, 1.2, 2.98), 0],
			["coat_folded", Vector3(3.42, 0.9, 5.62), 0], ["ladys_hat", Vector3(3.98, 0.9, 5.62), 30], ["travel_bag", Vector3(4.50, 0.3, 4.95), 12]],
		"views": [["near", Vector3(1.55, 1.42, -2.25), Vector3(1.75, 0.72, -2.95), 38], ["near2", Vector3(2.3, 1.45, 3.75), Vector3(2.5, 0.72, 3.1), 38],
			["seat", Vector3(3.8, 1.35, 4.60), Vector3(3.9, 0.40, 5.6)], ["far", Vector3(1.2, 1.62, 3.9), Vector3(3.9, 0.4, 5.6)]]},
	"general_room": {"location": "third_class", "transfer": "third_class_general_room",
		"props": [["playing_cards", Vector3(2.61, 1.2, -1.90), 0], ["enamel_mug", Vector3(2.90, 1.2, -1.66), 40], ["bottle", Vector3(2.32, 1.2, -2.14), 0],
			["toy_horse", Vector3(-4.05, 0.3, 0.55), 20], ["toy_blocks", Vector3(-3.75, 0.3, 0.30), 0], ["spinning_top", Vector3(-3.92, 0.3, 0.10), 50],
			["suitcase", Vector3(-4.75, 0.3, 0.05), 80], ["cabin_trunk", Vector3(-4.78, 0.3, -1.05), 90]],
		"views": [["near", Vector3(2.95, 1.45, -1.25), Vector3(2.61, 0.78, -1.9), 40], ["toys", Vector3(-4.35, 0.75, 1.05), Vector3(-3.92, 0.06, 0.32), 36],
			["luggage", Vector3(-3.2, 1.5, -0.1), Vector3(-4.75, 0.15, -0.6)], ["far", Vector3(-2.0, 1.62, 0.6), Vector3(-4.6, 0.1, -0.3)]]},
	"cabin": {"location": "third_class", "transfer": "third_class_cabin", "arrival": "CabinArrival",
		"props": [["boots_work", Vector3(0.0, 0.3, 0.0), 160], ["toy_blocks", Vector3(0.25, 0.3, 0.15), 0]],
		"views": [["near", Vector3(-0.95, 1.35, 0.0), Vector3(0.12, 0.05, 0.05), 50]]},
	"boiler_room": {"location": "boiler_room", "transfer": "boiler_room",
		"props": [["lunch_tin", Vector3(-1.10, 0.4, -5.10), 15], ["tea_can", Vector3(-1.42, 0.4, -5.02), 60], ["enamel_mug", Vector3(-1.28, 0.4, -4.82), 130],
			["oil_can", Vector3(-2.0, 0.4, -5.05), 20], ["cotton_waste", Vector3(-1.78, 0.4, -4.86), 0], ["spanner", Vector3(-2.0, 0.4, -4.70), 25], ["hammer", Vector3(-1.6, 0.4, -4.62), -30],
			["bucket_steel", Vector3(-0.42, 0.4, -5.0), 0], ["hand_lantern", Vector3(-0.78, 0.4, -5.0), 0]],
		"views": [["near", Vector3(-1.35, 0.85, -4.25), Vector3(-1.2, 0.06, -4.95), 44], ["near2", Vector3(-1.75, 0.9, -4.1), Vector3(-1.85, 0.03, -4.80), 44], ["far", Vector3(1.4, 1.62, -4.1), Vector3(-1.4, 0.2, -4.9)]]},
	"cafe": {"location": "cafe_parisien", "transfer": "cafe_parisien",
		"props": [["cup_saucer", Vector3(1.565, 1.2, -4.09), 70], ["teapot", Vector3(1.80, 1.2, -4.08), 200], ["plate_used", Vector3(1.72, 1.2, -3.68), -80], ["postcards", Vector3(1.385, 1.2, -3.86), 80],
			["umbrella", Vector3(-2.02, 0.4, -5.4), -90], ["bowler_hat", Vector3(1.62, 0.8, -3.235), 20]],
		"views": [["near", Vector3(1.0, 1.42, -3.95), Vector3(1.65, 0.74, -3.88), 45], ["seat", Vector3(0.85, 1.25, -3.6), Vector3(1.62, 0.5, -3.2), 40], ["far", Vector3(-0.6, 1.62, -1.9), Vector3(1.6, 0.6, -3.8)]]},
	"boat_deck": {"location": "boat_deck", "transfer": "",
		"props": [["rug_folded", Vector3(6.98, 19.2, -65.7), 90], ["book_closed", Vector3(6.98, 19.2, -65.2), 70], ["newspaper_folded", Vector3(6.98, 19.2, -64.75), 100],
			["mop", Vector3(6.93, 18.5, -62.9), -90], ["deck_broom", Vector3(6.97, 18.5, -62.4), -90], ["bucket_wood", Vector3(7.35, 18.5, -62.65), 30],
			["rope_coil", Vector3(8.2, 18.5, -62.2), 0], ["rope_quoits", Vector3(7.9, 18.5, -63.3), 0], ["hand_lantern_lit", Vector3(7.6, 18.5, -61.8), 0],
			["suitcase", Vector3(7.2, 18.5, -61.0), 75], ["travel_bag", Vector3(7.6, 18.5, -60.6), 40]],
		"views": [["near", Vector3(7.75, 19.6, -65.2), Vector3(6.95, 18.6, -65.2)], ["near2", Vector3(8.3, 19.3, -63.1), Vector3(7.5, 18.0, -62.5)], ["luggage", Vector3(8.5, 19.2, -60.2), Vector3(7.3, 18.1, -61.0)], ["far", Vector3(8.4, 19.65, -58.6), Vector3(7.3, 18.3, -62.6)]]},
	"marconi": {"location": "marconi_room", "transfer": "",
		"props": [["cup_saucer", Vector3(1.40, 1.3, -1.62), 30], ["boots_work", Vector3(0.0, 0.3, 0.2), 10]],
		"views": [["near", Vector3(1.0, 1.5, -0.7), Vector3(1.5, 0.82, -1.35)]]},
}

static var _meshes: Dictionary = {}


static func catalogue() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE))


## The visible surface below a point, both in the coordinates of `home`. Props, glass and
## anything in `skip` are ignored. Returns Vector3.INF where there is nothing within `reach`.
static func rest(home: Node3D, from: Vector3, reach := 3.0, skip: Array = []) -> Vector3:
	var a := home.global_transform * from
	var best := Vector3.INF
	for part: MeshInstance3D in home.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree() or skip.any(func(n: Node) -> bool: return n == part or n.is_ancestor_of(part)):
			continue
		var box := part.global_transform * part.get_aabb()
		if not box.grow(0.01).intersects_segment(a, a + Vector3.DOWN * reach):
			continue
		if part.name == &"Contact" or part.name == &"Panes" or part.name == &"Blockers":
			continue
		if not _meshes.has(part.mesh):
			_meshes[part.mesh] = part.mesh.generate_triangle_mesh()
		var tri: TriangleMesh = _meshes[part.mesh]
		if tri == null:
			continue
		var back := part.global_transform.affine_inverse()
		var hit := tri.intersect_ray(back * a, (back.basis * Vector3.DOWN).normalized())
		if hit.is_empty():
			continue
		var at: Vector3 = part.global_transform * (hit["position"] as Vector3)
		if at.y > a.y - reach and (best == Vector3.INF or at.y > best.y):
			best = at
	return best if best == Vector3.INF else home.global_transform.affine_inverse() * best


static func clear_meshes() -> void:
	_meshes.clear()


## Set out a place's props under `parent` as a life scene would hold them.
static func set_out(home: Node3D, parent: Node3D, place: String) -> Array[Node3D]:
	var made: Array[Node3D] = []
	for entry: Array in PLACES[place]["props"]:
		var thing: Node3D = (load(SCENES + entry[0] + ".tscn") as PackedScene).instantiate()
		thing.set_meta("prop", entry[0])
		var spot := rest(home, entry[1], 3.0, made)
		thing.position = entry[1] if spot == Vector3.INF else spot
		thing.set_meta("rested", spot != Vector3.INF)
		thing.rotation.y = deg_to_rad(entry[2])
		parent.add_child(thing)
		made.append(thing)
	return made
