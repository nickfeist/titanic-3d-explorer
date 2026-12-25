extends RefCounted

## Checks for the shared content sets, slots and saves that every story feature relies on.

const SETS := ["bow", "crows_nest", "bridge", "promenade", "boat_deck", "fourth_funnel", "stern", "marconi_room",
	"grand_staircase", "cafe_parisien", "second_class", "third_class", "boiler_room", "swimming_bath"]
## The stories from before Milestone 3, in the order the Log has always shown them.
const FIRST_STORIES := ["bridge_engine_telegraphs", "welin_davits_lifeboats", "marconi_ice_warnings", "staircase_clock",
	"cafe_parisien_pavement", "second_class_library_sunday", "third_class_piano", "boiler_room_coal"]
const DECK_STORIES := ["bow", "crows_nest", "bridge", "promenade", "boat_deck", "fourth_funnel", "stern"]
const DECK_LIFE := ["bow", "crows_nest", "bridge", "promenade", "boat_deck", "stern"]
## Room, or space of a room -> [story set, life place]. No story slot where the set is empty.
const ROOM_SLOTS := {
	"marconi_room": ["marconi_room", "marconi_room"],
	"grand_staircase": ["grand_staircase", "grand_staircase"],
	"cafe_parisien": ["cafe_parisien", "cafe_parisien"],
	"spaces/second_class_library": ["second_class", "second_class_library"],
	"spaces/second_class_stateroom": ["", "second_class_stateroom"],
	"spaces/third_class_general_room": ["third_class", "third_class_general_room"],
	"spaces/third_class_cabin": ["", "third_class_cabin"],
	"spaces/boiler_room": ["boiler_room", "boiler_room"],
	"spaces/swimming_bath": ["swimming_bath", "swimming_bath"],
}


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	_check_sets(suite)
	_check_split_errors(suite)
	_check_slots(suite, main)
	_check_own_materials(suite)
	_check_relaunch(suite)


func _check_sets(suite: SceneTree) -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	suite._assert(db.content_sets.map(func(s: Dictionary) -> String: return s["id"]) == SETS, "sets.json lists the 14 sets in order")
	var order: Array = db.facts_order.filter(func(id: String) -> bool: return id in FIRST_STORIES)
	suite._assert(order == FIRST_STORIES, "The first eight stories keep their order %s" % [order])
	# A file that sets.json does not list would never be read.
	var expected := SETS.map(func(id: String) -> String: return id + ".json")
	expected.sort()
	for folder in ["facts", "sources"]:
		var found := Array(DirAccess.get_files_at("res://data/" + folder)).filter(func(f: String) -> bool: return f != "sets.json")
		found.sort()
		suite._assert(found == expected, "data/%s has one file for each set" % folder)
	suite._assert(SETS.all(func(id: String) -> bool: return FileAccess.file_exists("res://tests/m3/%s.gd" % id)), "Every set has a test file")


## The mistakes that parallel work on separate files makes likely. Uses a copy of the data.
func _check_split_errors(suite: SceneTree) -> void:
	var root: String = suite.root.get_node("GameState").save_path.trim_suffix(".json") + "_data"
	for folder in ["", "/facts", "/sources"]:
		DirAccess.make_dir_recursive_absolute(root + folder)
		for file in DirAccess.get_files_at("res://data" + folder):
			DirAccess.copy_absolute("res://data" + folder + "/" + file, root + folder + "/" + file)
	var db: Node = load("res://scripts/autoload/fact_database.gd").new()
	db.data_root = root
	db.reload_all()
	suite._assert(db.validate_all().is_empty(), "A copy of the data is valid %s" % [db.validate_all()])
	var davits: Dictionary = db.get_fact("welin_davits_lifeboats").duplicate()
	var source: Dictionary = db.get_source("bot_inq_boats")
	_write(root + "/facts/stern.json", {"facts": [davits]})
	_write(root + "/sources/stern.json", {"sources": [source]})
	davits = davits.duplicate()
	davits["id"] = "misplaced_story"
	_write(root + "/facts/bow.json", {"facts": [davits]})
	DirAccess.remove_absolute(root + "/facts/promenade.json")
	db.reload_all()
	var report := "\n".join(db.validate_all())
	for part: String in ["Duplicate fact id: welin_davits_lifeboats, in %s/facts/boat_deck.json and %s/facts/stern.json" % [root, root],
			"Duplicate source id: bot_inq_boats", "Fact 'misplaced_story' is in zone 'boat_deck'", "Missing data file: %s/facts/promenade.json" % root]:
		suite._assert(part in report, "Reported: %s" % part.replace(root + "/", ""))
	suite._assert(db.facts_order.count("welin_davits_lifeboats") == 1, "A duplicate story is listed once")
	db.free()
	OS.execute("rm", ["-r", ProjectSettings.globalize_path(root)])


func _write(path: String, content: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(content))
	file.close()


func _check_slots(suite: SceneTree, main: Node) -> void:
	var lost := []
	for spec: Array in [["stories", "Stories", DECK_STORIES], ["life", "Life", DECK_LIFE]]:
		for id: String in spec[2]:
			_check_slot(main.ship_root.get_node_or_null("%s/%s" % [spec[1], id.to_pascal_case()]), spec[0], id, main.ship_root, lost)
	for scene: String in ROOM_SLOTS:
		var room := (load("res://scenes/interiors/%s.tscn" % scene) as PackedScene).instantiate() as Node3D
		if ROOM_SLOTS[scene][0]:
			_check_slot(room.get_node_or_null("Stories"), "stories", ROOM_SLOTS[scene][0], room, lost)
		_check_slot(room.get_node_or_null("Life"), "life", ROOM_SLOTS[scene][1], room, lost)
		room.free()
	suite._assert(lost.is_empty(), "All 29 story and life slots are in place, at their parent's origin %s" % [lost])


func _check_slot(slot: Node3D, folder: String, id: String, parent: Node3D, lost: Array) -> void:
	if slot == null or slot.scene_file_path != "res://scenes/%s/%s.tscn" % [folder, id]:
		lost.append("%s/%s" % [folder, id])
		return
	var at := Transform3D.IDENTITY
	var node: Node = slot
	while node != parent:
		if node is Node3D:
			at = node.transform * at
		node = node.get_parent()
	if at != Transform3D.IDENTITY:
		lost.append("%s/%s is moved" % [folder, id])


func _check_own_materials(suite: SceneTree) -> void:
	var finish := StandardMaterial3D.new()
	finish.resource_name = "RoomV_Brass"
	var root := Node3D.new()
	var parts: Array[MeshInstance3D] = []
	for i in 3:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		part.mesh.material = finish
		parts.append(part)
	root.add_child(parts[0])
	var person := Node3D.new()
	person.add_to_group("own_materials")
	root.add_child(person)
	person.add_child(parts[1])
	parts[1].add_child(parts[2])
	for exterior in [false, true]:
		if exterior:
			finish.resource_name = "deck_planks"
			MaterialEnhancer.enhance_exterior(root)
		else:
			MaterialEnhancer.enhance_interior_or_prop(root)
		suite._assert(parts[0].get_active_material(0) != finish and parts[1].get_active_material(0) == finish and parts[2].get_active_material(0) == finish,
			"own_materials keeps everything under it unchanged %s" % ("on deck" if exterior else "in rooms"))
		parts[0].set_surface_override_material(0, null)
	finish.resource_name = "Room_Oak"
	root.remove_child(parts[0])
	var skipped := MaterialEnhancer.finish_textures(root).is_empty()
	person.remove_from_group("own_materials")
	suite._assert(skipped and not MaterialEnhancer.finish_textures(root).is_empty(), "own_materials loads no room textures")
	parts[0].free()
	root.free()


## Start a second game on a save that is already on disk, as a returning player does.
## It has its own data folder, so no real save is read or written.
func _check_relaunch(suite: SceneTree) -> void:
	var home := OS.get_temp_dir().path_join("titanic_launch_%d" % OS.get_process_id())
	var was := OS.get_environment("HOME")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	var first := _launch()
	var path := str(first.get("path", ""))
	var isolated := path.begins_with(home)
	suite._assert(isolated and first["facts"] == [], "A first launch in an empty folder starts with no discoveries")
	if isolated:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"version": 1, "discovered_facts": ["third_class_piano", "retired_fact", "marconi_ice_warnings"],
			"active_route_id": "follow_a_message", "active_route_stop": 1, "last_safe_waypoint": "stern", "is_night": true}))
		file.close()
		var again := _launch()
		suite._assert(again.get("facts") == ["third_class_piano", "marconi_ice_warnings"], "Discoveries survive a relaunch %s" % [again])
		suite._assert(again.get("route") == "follow_a_message" and again.get("stop") == 1.0 and again.get("waypoint") == "stern" and again.get("night") == true,
			"The route, last place and night survive a relaunch")
	OS.set_environment("HOME", was)
	OS.execute("rm", ["-r", home])


func _launch() -> Dictionary:
	var output := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/fixtures/f02_launch_probe.gd"], output)
	for line: String in str(output[0]).split("\n"):
		if line.begins_with("LAUNCH "):
			return JSON.parse_string(line.trim_prefix("LAUNCH "))
	return {}
