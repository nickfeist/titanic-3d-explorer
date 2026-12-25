extends RefCounted

## Deck chairs, benches and life preservers, from tools/blender/deck_seats.py. Seated people
## and colliders depend on their places and seat heights, so both are checked here.

const LOCATION := "boat_deck"
## The first is at eye level. The rest are free cameras, 0.5 to 1.5 m from the object.
const VIEWS := [
	["00_officers_bench", Vector3(8.1, 18.08, -62.5), 40, -12],
	{"name": "01_ring_wall", "from": Vector3(7.35, 19.72, -64.2), "to": Vector3(6.68, 19.48, -64.6)},
	{"name": "02_ring_edge", "from": Vector3(6.95, 19.87, -65.1), "to": Vector3(6.68, 19.62, -64.7)},
	{"name": "03_ring_rail", "from": Vector3(7.5, 14.75, -98.4), "to": Vector3(8.25, 14.4, -98.8)},
	{"name": "04_ring_promenade", "from": Vector3(9.9, 16.6, -56.6), "to": Vector3(9.61, 16.6, -57.1)},
	{"name": "05_bench_front", "from": Vector3(8.35, 19.0, -57.5), "to": Vector3(6.98, 18.4, -58.2)},
	{"name": "06_bench_end", "from": Vector3(7.45, 18.85, -56.7), "to": Vector3(6.95, 18.45, -57.4)},
	{"name": "07_bench_foot", "from": Vector3(7.7, 18.4, -56.9), "to": Vector3(7.0, 18.12, -57.45)},
	{"name": "08_bench_promenade", "from": Vector3(10.7, 15.75, -13.0), "to": Vector3(9.48, 15.2, -13.8)},
	{"name": "09_bench_boat_deck", "from": Vector3(5.6, 18.7, 45.3), "to": Vector3(4.75, 18.1, 46.6)},
	{"name": "10_chair_row", "from": Vector3(8.7, 19.05, -1.6), "to": Vector3(7.1, 18.05, -4.0)},
	{"name": "11_chair", "from": Vector3(6.9, 18.85, -28.7), "to": Vector3(5.85, 18.1, -27.8)},
	{"name": "12_chair_rug_hat", "from": Vector3(6.5, 18.75, -24.5), "to": Vector3(5.85, 18.1, -25.6)},
	{"name": "13_chair_arm", "from": Vector3(5.95, 18.65, -27.35), "to": Vector3(5.4, 18.2, -27.8)},
	{"name": "14_passenger", "from": Vector3(8.4, 19.1, -64.3), "to": Vector3(6.95, 18.6, -65.2)},
	{"name": "15_passenger_side", "from": Vector3(7.3, 18.75, -63.9), "to": Vector3(6.95, 18.5, -65.2)},
]

## The top of the seat above the origin of each sort of bench, as it was before the new models.
const SEATS := {"DeckBenchOfficers": 0.455, "DeckBenchPromenade": 0.445, "DeckBenchBoat": 0.46}


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var parts: Array[Node] = main.ship_root.find_children("*", "MeshInstance3D", true, false)
	var old: Array[String] = []
	var found := {"DeckChair": [], "DeckBench": [], "LifeRing": []}
	for part: MeshInstance3D in parts:
		var part_name := String(part.name)
		var sort := part_name.get_slice("_", 0)
		if found.has(sort):
			found[sort].append(part)
			continue
		if part.mesh == null:
			continue
		if part_name.begins_with("Bench") or part_name.begins_with("Lifebuoy") or part_name.begins_with("SeatBearer"):
			old.append(part_name)
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i)
			var finish := material.resource_name if material != null else ""
			if finish in ["chair_cushion", "deck_rug", "straw_boater", "newspaper"] or (finish == "Detail_BuoyRed" and part_name.begins_with("DeckhouseJoinery")):
				old.append("%s: %s" % [part_name, finish])
	suite._assert(old.is_empty(), "The old chairs, benches and life preservers are gone %s" % [old])

	var counts := [found["DeckChair"].size(), found["DeckBench"].size(), found["LifeRing"].size()]
	suite._assert(counts == [104, 54, 18], "The ship keeps 104 deck chairs, 54 benches and 18 life preservers %s" % [counts])
	var shared := []
	for sort: String in found:
		var meshes := {}
		for part: MeshInstance3D in found[sort]:
			meshes[part.mesh] = true
		shared.append(meshes.size())
	suite._assert(shared == [4, 3, 3], "Copies share their meshes: 4 chairs, 3 benches and 3 life preservers %s" % [shared])

	var wrong: Array[String] = []
	var tops := {}
	for part: MeshInstance3D in found["DeckBench"]:
		if not tops.has(part.mesh):
			tops[part.mesh] = _top(part.mesh, 0.10)
		var expected := 0.0
		for sort: String in SEATS:
			if sort in part.mesh.resource_name:
				expected = SEATS[sort]
		if expected == 0.0 or absf(tops[part.mesh] - expected) > 0.012:
			wrong.append("%s %s %.3f" % [part.name, part.mesh.resource_name, tops[part.mesh]])
	suite._assert(wrong.is_empty(), "Every bench keeps its seat height within 12 mm %s" % [wrong])

	# The seats that people and colliders use, at the places they had before.
	var kept := []
	for spot: Vector3 in [Vector3(6.98, 18.14, -65.0), Vector3(6.98, 17.98, -58.2), Vector3(9.48, 14.78, -14.0), Vector3(4.765, 17.678, -26.1)]:
		kept.append(found["DeckBench"].any(func(part: MeshInstance3D) -> bool: return part.global_position.distance_to(spot) < 0.03))
	for spot: Vector3 in [Vector3(5.834, 17.672, -21.3), Vector3(-7.134, 17.672, 6.2)]:
		kept.append(found["DeckChair"].any(func(part: MeshInstance3D) -> bool: return part.global_position.distance_to(spot) < 0.04))
	suite._assert(not kept.has(false), "Benches and chairs stand where they stood %s" % [kept])
	var away := true
	for part: MeshInstance3D in found["DeckChair"] + found["DeckBench"]:
		away = away and part.global_basis.x.x * signf(part.global_position.x) > 0.99
	suite._assert(away, "Every chair and bench faces the sea")


## The highest point of a mesh near the middle of the seat.
func _top(mesh: Mesh, reach: float) -> float:
	var top := -INF
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var low := minf(faces[i].x, minf(faces[i + 1].x, faces[i + 2].x))
		var high := maxf(faces[i].x, maxf(faces[i + 1].x, faces[i + 2].x))
		# The arms are higher than 0.6 m and do not count.
		if low > -reach and high < reach and maxf(faces[i].y, faces[i + 1].y) < 0.6:
			top = maxf(top, maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y)))
	return top
