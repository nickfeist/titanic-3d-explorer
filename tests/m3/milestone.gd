extends RefCounted

## How much of Milestone 3 exists: its 28 stories with the swimming bath's three, 7 activities and 2 routes.
## It always reports progress, and fails for unfinished work only when run with
##   godot --headless --script res://tests/run.gd -- --part=m3 --only=milestone --milestone-complete
## A story or activity that is present but misplaced, or not planned, always fails.

## Set -> its stories, from section 5 of docs/MILESTONE_3_PLAN.md.
const STORIES := {
	"bow": ["bow_centre_anchor", "bow_riveted_hull", "bow_cargo_and_mail"],
	"crows_nest": ["crows_nest_lookouts", "crows_nest_three_bells"],
	"bridge": ["bridge_engine_telegraphs", "bridge_captain_and_watch", "bridge_steering_gear"],
	"promenade": ["promenade_glass_screen"],
	"boat_deck": ["welin_davits_lifeboats", "boat_deck_whistle", "boat_deck_gymnasium"],
	"fourth_funnel": ["fourth_funnel_dummy"],
	"stern": ["stern_third_class_deck", "stern_propellers"],
	"marconi_room": ["marconi_ice_warnings", "marconi_distress_calls"],
	"grand_staircase": ["staircase_clock", "staircase_glass_dome", "staircase_first_class_access"],
	"cafe_parisien": ["cafe_parisien_pavement", "cafe_parisien_menus"],
	"second_class": ["second_class_library_sunday", "second_class_survival"],
	"third_class": ["third_class_piano", "third_class_gates"],
	"boiler_room": ["boiler_room_coal", "boiler_room_watertight_doors"],
	"swimming_bath": ["swimming_bath_sea_water", "swimming_bath_gracie", "swimming_bath_deck_doors"], # Added after Milestone 4
}
## Activity -> the story it unlocks.
const ACTIVITIES := {
	"engine_telegraph": "bridge_engine_telegraphs",
	"morse_key": "marconi_distress_calls",
	"lookout_bell": "crows_nest_three_bells",
	"dummy_funnel_cutaway": "fourth_funnel_dummy",
	"watertight_door": "boiler_room_watertight_doors",
	"period_menu": "cafe_parisien_menus",
	"piano": "third_class_piano",
}
const ROUTES := 2


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	# Every marker and activity, by the place it is in: "" for the ship, else the room's ID.
	var markers := {}
	var activities := {}
	_find(main.ship_root, "", markers, activities)
	for place: Dictionary in db.get_all_locations():
		if place["zone_type"] == "interior":
			var room := (load(place["scene_path"]) as PackedScene).instantiate()
			_find(room, place["id"], markers, activities)
			room.free()

	var planned := []
	var missing := []
	var wrong := []
	for content_set: String in STORIES:
		for id: String in STORIES[content_set]:
			planned.append(id)
			if not db.has_fact(id):
				missing.append(id)
				continue
			var zone: String = db.get_fact(id)["zone"]
			var place := zone if db.get_location(zone)["zone_type"] == "interior" else ""
			if db._files["Fact" + id] != "res://data/facts/%s.json" % content_set:
				wrong.append("%s belongs in data/facts/%s.json" % [id, content_set])
			if markers.get(id, []) != [place]:
				wrong.append("%s needs one marker in %s, found %s" % [id, zone, markers.get(id, [])])
	for fact: Dictionary in db.get_all_facts():
		if fact["id"] not in planned:
			wrong.append("%s is not one of the 31 planned stories" % fact["id"])
	for id: String in markers:
		if not db.has_fact(id):
			wrong.append("A marker names the unknown story '%s'" % id)
	suite._assert(wrong.is_empty(), "Every story is in its own set, with one marker in the right place %s" % [wrong])

	var idle := []
	wrong = []
	for id: String in ACTIVITIES:
		var linked: bool = db.get_fact(ACTIVITIES[id]).get("interaction_id", "") == id
		if not activities.has(id) and not linked:
			idle.append(id)
		elif activities.get(id, []) != [ACTIVITIES[id]] or not linked:
			wrong.append("%s must be in one scene with fact_id %s, and that story must have its interaction_id" % [id, ACTIVITIES[id]])
	for id: String in activities:
		if not ACTIVITIES.has(id):
			wrong.append("%s is not one of the 7 planned activities" % id)
	suite._assert(wrong.is_empty(), "Every activity is linked to its story %s" % [wrong])

	var routes: int = db.routes_by_id.size()
	print("  Milestone 3: %d of %d stories, %d of %d activities, %d of %d routes" % [
		planned.size() - missing.size(), planned.size(), ACTIVITIES.size() - idle.size(), ACTIVITIES.size(), routes, ROUTES])
	if "--milestone-complete" in OS.get_cmdline_user_args():
		suite._assert(missing.is_empty(), "All %d stories are present, missing %s" % [planned.size(), missing])
		suite._assert(idle.is_empty(), "All %d activities are present, missing %s" % [ACTIVITIES.size(), idle])
		suite._assert(routes >= ROUTES, "All %d routes are present" % ROUTES)


func _find(node: Node, place: String, markers: Dictionary, activities: Dictionary) -> void:
	if node is MiniInteraction:
		activities.get_or_add(node.interaction_id, []).append(node.fact_id)
	elif node.has_method("get_approach_position") and node.get("fact_id") != null:
		markers.get_or_add(node.fact_id, []).append(place)
	for child in node.get_children():
		_find(child, place, markers, activities)
