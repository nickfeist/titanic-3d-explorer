extends "res://tests/fixtures/f16_follower.gd"

## Guidance: both routes on foot, by map and by keyboard, resuming them, the path on the floor, and
## the room on the HUD. guidance_ways.gd and guidance_stories.gd check the way itself.

const LOCATION := "boat_deck"
## [name, feet position, yaw, pitch], used for captures.
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
]


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	await _check_routes_on_foot()
	await _check_routes_by_map()
	await _check_resuming()
	await _check_path()
	await _check_layout()
	await _check_missing_stories()


# --- The routes ---

func _check_routes_on_foot() -> void:
	# From the welcome to the end of the second route, with key events only.
	await rooms.travel_to_location("boat_deck", false, true)
	state.discovered_facts.clear()
	state.clear_route()
	main._show_welcome()
	await suite.process_frame
	await suite.process_frame
	await _tap(KEY_ENTER)
	suite._assert(state.active_route_id == "follow_a_message", "By keyboard: the welcome starts Follow a Message")
	await _finish_route("follow_a_message", "By keyboard")
	var strip: String = main.hud.directions()
	suite._assert(strip.contains("Follow a Message: complete") and strip.contains("Next walk: Three Classes") and not main.hud._path.visible,
		"The end of the first route offers the second %s" % strip)
	await _tap(KEY_G)
	suite._assert(state.active_route_id == "three_classes" and state.active_route_stop == 0, "By keyboard: G accepts it")
	await _finish_route("three_classes", "By keyboard")
	suite._assert(main.hud.directions().contains("Three Classes: complete") and not main.hud.directions().contains("Next walk"), "The end of both offers nothing more")
	await _tap(KEY_G)
	suite._assert(state.active_route_id == "" and not main.hud.has_directions(), "By keyboard: G closes it")

	# The second route can also be chosen first.
	state.discovered_facts.clear()
	main._show_welcome()
	await suite.process_frame
	await suite.process_frame
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	await suite._until(func() -> bool: return not main.title_screen.is_open) # The visitor is in a room: it fades.
	suite._assert(state.active_route_id == "three_classes" and state.has_completed_welcome and not main.input_router.has_open_panel(), "By keyboard: the welcome starts Three Classes")
	state.clear_route()


func _finish_route(id: String, how: String) -> void:
	for stop: Dictionary in db.get_route(id)["stops"]:
		var problem := await _follow(stop["fact_id"], true)
		suite._assert(problem == "", "%s: walked to %s %s" % [how, stop["fact_id"], problem])
		if problem != "":
			return
	suite._assert(state.active_route_id == id and state.get_current_route_stop().is_empty() and main.camera_rig.get_mode_name() == "first_person", "%s: finished %s" % [how, id])


## The map's own buttons, pressed by keyboard: start, travel to each stop, then walk the last part.
func _check_routes_by_map() -> void:
	for id: String in db.routes_by_id:
		state.discovered_facts.clear()
		state.clear_route()
		await rooms.travel_to_location("bow", false, true)
		var title: String = db.get_route(id)["title"]
		await _tap(KEY_M)
		await _press_button("Guided walks")
		await _press_button(title)
		suite._assert(state.active_route_id == id and not main.deck_map.visible, "By map: started %s" % title)
		for stop: Dictionary in db.get_route(id)["stops"]:
			await _tap(KEY_M)
			var focused := suite.root.gui_get_focus_owner()
			suite._assert(focused != null and focused.text == "Walk There", "By map: opens on the way to the next stop")
			if stop["zone"] != state.current_zone_id:
				await _press_button("Travel There")
				await suite._until(func() -> bool: return not rooms.is_transferring and state.current_zone_id == stop["zone"])
			else:
				await _tap(KEY_ESCAPE)
			var problem := await _follow(stop["fact_id"])
			suite._assert(problem == "", "By map: reached %s %s" % [stop["fact_id"], problem])
		suite._assert(state.get_current_route_stop().is_empty(), "By map: finished %s" % title)
	state.clear_route()


func _press_button(text: String) -> void:
	await suite.process_frame
	var found := PanelFocus.buttons_named(main.deck_map, text)
	suite._assert(found.size() >= 1, "The map has the button “%s”" % text)
	if found.is_empty():
		return
	PanelFocus.give(main.deck_map, found[0])
	await _tap(KEY_ENTER)


## Leaving and resuming at any stop, stories found out of order, and saves of every age.
func _check_resuming() -> void:
	var wrong: Array[String] = []
	for id: String in db.routes_by_id:
		var stops: Array = db.get_route(id)["stops"].map(func(s: Dictionary) -> String: return s["fact_id"])
		for found in 1 << stops.size():
			state.discovered_facts.assign(range(stops.size()).filter(func(i: int) -> bool: return found & (1 << i)).map(func(i: int) -> String: return stops[i]))
			var open := range(stops.size()).filter(func(i: int) -> bool: return not found & (1 << i))
			var expected: int = open[0] if not open.is_empty() else stops.size()
			state.start_route(id)
			var started: int = state.active_route_stop
			state.clear_route()
			var left: bool = guide.goal().is_empty()
			state.start_route(id)
			if started != expected or not left or state.active_route_stop != expected:
				wrong.append("%s with %s found: stop %d" % [id, state.discovered_facts, started])
			# A save whose stop was already found, as an older version could leave it.
			var saved: Dictionary = state.to_save_dict()
			saved["active_route_stop"] = 0
			state._apply_loaded_dict(JSON.parse_string(JSON.stringify(saved)))
			var goal: Dictionary = guide.goal()
			if state.active_route_stop != expected or goal.get("id", "") != (stops[expected] if expected < stops.size() else ""):
				wrong.append("%s loaded with %s found: stop %d, goal %s" % [id, state.discovered_facts, state.active_route_stop, goal])
	suite._assert(wrong.is_empty(), "Both routes resume at the first story not found, whatever was found first, and from a save %s" % [wrong])

	# Found out of order while on the route.
	state.discovered_facts.clear()
	state.start_route("three_classes")
	state.mark_fact_discovered("second_class_library_sunday")
	var after_second: int = state.active_route_stop
	state.mark_fact_discovered("staircase_first_class_access")
	suite._assert(after_second == 0 and state.active_route_stop == 2 and guide.goal()["id"] == "third_class_piano", "A stop found early is passed over when its turn comes")

	# A place chosen on the map comes first, then the route goes on.
	guide.to_place("bow")
	var place: Dictionary = guide.goal()
	guide.stop()
	suite._assert(place["id"] == "bow" and guide.goal()["id"] == "third_class_piano" and state.active_route_stop == 2, "Another goal does not lose the route")

	# Saves from before routes, or with a route that no longer exists.
	for save: Dictionary in [{"version": 0, "facts": ["welin_davits_lifeboats"]}, {"version": 1, "discovered_facts": ["third_class_piano"], "has_completed_welcome": true},
			{"version": 1, "active_route_id": "retired_route", "active_route_stop": 2}]:
		var kept: Dictionary = state.settings.duplicate()
		state._apply_loaded_dict(save.duplicate(true))
		await suite.process_frame
		await suite.process_frame
		suite._assert(state.active_route_id == "" and guide.goal().is_empty() and not main.hud.has_directions() and not main.hud._path.visible and state.get_setting("guide_path"),
			"A save with no route shows no directions")
		main._open_map_panel()
		await suite.process_frame
		await _press_button("Guided walks")
		suite._assert(not PanelFocus.buttons_named(main.deck_map, "Follow a Message" if not state.is_fact_discovered("welin_davits_lifeboats") else "Carry on with “Follow a Message”").is_empty(),
			"The map then offers the routes")
		main.deck_map.close_map()
		state.settings = kept
	state.discovered_facts.clear()


# --- The path on the floor ---

func _check_path() -> void:
	var path: GuidePath = main.hud._path
	var cue: GuideCue = main.hud._cue
	await rooms.travel_to_location("boat_deck", false, true)
	guide.to_place("stern")
	await suite._physics(12)
	suite._assert(path.visible and path.layers == 1 and path.points.size() > 20, "The path shows while guiding")
	suite._assert(_flat(path.ahead(0.0)) < 1.0 and path.left > 10.0, "It starts at the visitor's feet")
	# The words agree with the way, all round, and come only when the path is out of view.
	var off: Array[String] = []
	for i in 8:
		var ahead: Vector3 = path.ahead() - player.head.global_position
		player.set_look_angles(atan2(-ahead.x, -ahead.z) + i * TAU / 8.0, 0.0)
		await suite._physics(80)
		var words := cue._label.text if cue.visible else ""
		if words != ("" if path.is_in_view(player.camera) else "The path " + GuideCue.WORDS[i]):
			off.append("%d: %s" % [i, words])
		if i == 0 and cue.visible or i == 4 and not cue.visible:
			off.append("%d: cue %s" % [i, cue.visible])
	suite._assert(off.is_empty(), "Words tell where the path is, only when it is out of view %s" % [off])
	# Easy to switch off, and remembered.
	await _tap(KEY_G)
	suite._assert(not path.visible and not cue.visible and not state.get_setting("guide_path") and main.hud._route_panel.visible and main.hud._route_keys.get_child(0).label.text == "Show the path", "G hides the path and keeps the directions")
	await _tap(KEY_M)
	await _press_button("Guided walks")
	await _press_button("Path on the floor")
	await _tap(KEY_M)
	await suite.process_frame
	suite._assert(path.visible and state.get_setting("guide_path"), "The map shows it again")
	# Out of the way of panels, activities and the ship view.
	await _tap(KEY_J)
	await suite.process_frame
	var hidden := not path.visible
	await _tap(KEY_J)
	await main.camera_rig.enter_orbit(true)
	await suite.process_frame
	hidden = hidden and not path.visible
	await main.camera_rig.exit_orbit(true)
	suite._assert(hidden, "The path hides behind panels and in the ship view")
	await _tap(KEY_M)
	await _press_button("Stop Guiding")
	await suite.process_frame
	suite._assert(not path.visible and not cue.visible and not main.hud.has_directions(), "Stop Guiding ends it")
	await _check_path_on_floors()


## From every point of the walks towards a far goal, the path lies on a floor and has no gap or jump.
func _check_path_on_floors() -> void:
	var path: GuidePath = main.hud._path
	var wrong: Array[String] = []
	var laid := 0
	for spec: Array in [["ship", "stern"], ["ship", "bow"], ["grand_staircase", "bow"], ["second_class/Library", "bow"], ["third_class/General Room", "bow"], ["boiler_room/Boiler Room 6", "bow"], ["swimming_bath/Swimming Bath", "bow"]]:
		await _go_to_space(spec[0])
		for id: String in guide._nodes:
			if guide._nodes[id]["place"] != spec[0]:
				continue
			player.global_position = _world(guide._nodes[id]["at"])
			player.velocity = Vector3.ZERO
			await suite._physics(3)
			guide.to_place(spec[1])
			path.step(1.0, true)
			if not path.visible:
				continue # Already there, or at the door itself.
			laid += 1
			if path.layers != (2 if rooms.is_indoors else 1):
				wrong.append("%s: layer" % id)
			for i in path.points.size():
				var at := path.points[i]
				var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.3, path.layers, [player.get_rid()])
				if player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					wrong.append("%s to %s: no floor at %s" % [id, spec[1], at])
					break
				if i > 0 and absf(at.y - path.points[i - 1].y) > 0.35:
					wrong.append("%s to %s: jumps at %s" % [id, spec[1], at])
					break
	guide.stop()
	suite._assert(laid > 60 and wrong.is_empty(), "The path lies on the floor, over decks and stairs (%d laid) %s" % [laid, wrong.slice(0, 12)])


## Nothing on the HUD leaves the screen or covers anything else, at any text size.
func _check_layout() -> void:
	var hud: Control = main.hud
	hud._notice.forget()
	main.passage.card.dismiss()
	await suite._until(func() -> bool: return not main.passage.card.visible)
	var long := "Lookout: “Iceberg right ahead.” The bridge answers “Thank you.” The caption goes on for long enough to need two whole lines at the largest size of text, as some do."
	var clashes: Array[String] = []
	var tallest := 0.0
	state.start_route("three_classes")
	for size: float in [0.9, 1.0, 1.15, 1.3]:
		state.set_setting("text_scale", size, false)
		hud.update_target_prompt(main._find_hotspot_by_fact("welin_davits_lifeboats"))
		hud._on_discovery_added("welin_davits_lifeboats")
		hud._on_caption_posted(long, 60.0)
		if main.passage.card.visible:
			main.passage.card.dismiss()
		var away: Vector3 = player.head.global_position - hud._path.ahead()
		player.set_look_angles(atan2(-away.x, -away.z), 0.0) # Away from the path, so that the words show.
		for i in 60: # The last name and the last news leave first.
			await suite.process_frame
		hud.update_target_prompt(main._find_hotspot_by_fact("welin_davits_lifeboats"))
		main.passage.card.announce("Second-Class Library & Stateroom", "C-Deck & E-Deck, Aft")
		await suite._until(func() -> bool: return main.passage.card.modulate.a >= 1.0)
		var shown := {"place": main.passage.card, "directions": hud._route_panel, "cue": hud._cue, "prompt": hud._prompt_panel, "caption": hud._caption_panel, "news": hud._notice}
		tallest = hud._caption_panel.size.y
		for a: String in shown:
			var box: Rect2 = shown[a].get_global_rect()
			if not shown[a].is_visible_in_tree() or not suite.root.get_visible_rect().encloses(box):
				clashes.append("%s at %.2f: %s" % [a, size, box])
			for b: String in shown:
				if a < b and box.intersects(shown[b].get_global_rect()):
					clashes.append("%s covers %s at %.2f" % [a, b, size])
	suite._assert(tallest > 60.0 and clashes.is_empty(), "The HUD fits the screen at every text size, with a caption of two lines %s" % [clashes])
	state.set_setting("text_scale", 1.0, false)
	hud._on_caption_posted("", 0.001)
	hud.update_target_prompt(null)
	suite._assert(RecallSheet.WALKING.any(func(row: Array) -> bool: return row[0] == ["look_left", "look_right", "look_up", "look_down"] and row[1].begins_with("Look")), "The list of keys names the arrow keys")


## A story or stop whose data has not arrived is not offered, and does no harm.
func _check_missing_stories() -> void:
	suite._assert(not guide.to_story("not_a_story") and not guide.to_place("not_a_place"), "An unknown story or place is refused")
	await rooms.travel_to_location("boat_deck", false, true)
	db.routes_by_id["sample"] = {"id": "sample", "title": "Sample", "description": "", "stops": [{"fact_id": "not_built_yet", "zone": "marconi_room", "direction_hint": ""}]}
	state.start_route("sample")
	var goal: Dictionary = guide.goal()
	suite._assert(goal["kind"] == "place" and goal["id"] == "marconi_room" and guide.current_step() != "", "A stop with no story yet leads to its place")
	# A story in the data with no marker yet, in a room and on deck.
	for spec: Array in [["marconi_room", "marconi_ice_warnings"], ["bow", "welin_davits_lifeboats"]]:
		var fact: Dictionary = db.get_fact(spec[1]).duplicate()
		fact["id"] = "sample_story"
		fact["zone"] = spec[0]
		db.facts_by_id["sample_story"] = fact
		guide.to_story("sample_story")
		suite._assert(guide.steps().size() > 1 and not guide.pointer().is_empty(), "A story with no marker yet leads to %s" % spec[0])
		guide.stop()
	db.facts_by_id.erase("sample_story")
	state.clear_route()
	db.routes_by_id.erase("sample")


## The HUD and the map as a visitor sees them. See tests/capture_m3.gd.
func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	_set_up(tool, main_)
	var hud: Control = main.hud
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		var tag := "%s_%d" % [time, roundi(size * 100.0)]
		await rooms.travel_to_location("boat_deck", false, true)
		state.discovered_facts.clear()
		state.start_route("three_classes")
		player.set_look_angles(deg_to_rad(-35.0), deg_to_rad(-4.0))
		await tool._settle(24)
		await tool._capture("guide_route_" + tag)
		main._open_map_panel()
		await tool._settle(12)
		await tool._capture("guide_map_" + tag)
		main.deck_map.close_map()
		main._open_map_panel("grand_staircase")
		await tool._settle(12)
		await tool._capture("guide_map_stories_" + tag)
		main.deck_map.close_map()
		player.global_position = Vector3(6.6, 17.85, -45.53)
		player.set_look_angles(deg_to_rad(90.0), 0.0)
		hud._on_caption_posted("Lookout: “Iceberg right ahead.” The bridge answers “Thank you.” The caption goes on for long enough to need two whole lines at the largest size of text, as some do.", 60.0)
		await tool._settle(24)
		await tool._capture("guide_door_" + tag)
		hud._on_caption_posted("", 0.001)
		state.discovered_facts.assign(db.get_route("follow_a_message")["stops"].map(func(s: Dictionary) -> String: return s["fact_id"]))
		state.start_route("follow_a_message")
		await tool._settle(12)
		await tool._capture("guide_offer_" + tag)
		state.clear_route()
		await rooms.travel_to_location("grand_staircase", false, true)
		guide.to_story("staircase_first_class_access")
		await tool._settle(24)
		await tool._capture("guide_room_" + tag)
		guide.stop()
	await rooms.travel_to_location("boat_deck", false, true)
	state.set_setting("text_scale", 1.0, false)
	main._show_welcome()
	await tool._settle(24)
	await tool._capture("guide_welcome_" + time)
	main._close_all_panels()
	state.discovered_facts.clear()
