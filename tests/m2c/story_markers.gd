extends RefCounted

## Checks shared by every story marker, on deck and in rooms. Each place's own file calls
## check_marker(), and new stories also call check_story(). See docs/milestone-3/handoffs/F02.md.
## This file names no place, so check() runs once, out on deck, for the three 2C stories.

const FACTS := {
	"second_class": "second_class_library_sunday",
	"third_class": "third_class_piano",
	"boiler_room": "boiler_room_coal",
}


## `space` is the one given to check(): null on deck, where positions are ship coordinates.
## `marker` is the hotspot's node name, `stand` is where a visitor reads it from, in the
## space's own metres, and `routes` is the ROUTES list that the marker must stay clear of.
## `fact_id` may be left out only for the three stories in FACTS.
static func check_marker(suite: SceneTree, main: Node, space: Node3D, marker: String, location: String, stand: Vector3, routes: Array, fact_id := "") -> void:
	var state: Node = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var player: CharacterBody3D = main.player
	var rig: Node = main.camera_rig
	var panel: Control = main.dossier_panel
	var layer := 1 if space == null else 2
	if space == null:
		space = main.ship_root
	if fact_id.is_empty():
		fact_id = FACTS[location]
	# owned = false also finds markers inside the story slots.
	var hotspot := space.find_child(marker, true, false) as Node3D
	suite._assert(hotspot != null and hotspot.fact_id == fact_id and db.has_fact(hotspot.fact_id), "%s has its fact" % marker)
	if hotspot == null:
		return
	var id: String = hotspot.fact_id
	var fact: Dictionary = db.get_fact(id)
	suite._assert(fact["zone"] == location and fact["anchor_id"] == hotspot.anchor_id and hotspot.interior_target == (layer == 2) and hotspot.render_layer == layer,
		"%s belongs to %s" % [marker, location])
	suite._assert(["ApproachMarker", "FocusTarget", "CameraPose"].all(func(n: String) -> bool: return hotspot.get_node_or_null(n) is Marker3D), "%s has its three markers" % marker)

	# The focus camera stands in open air and sees its subject, or something touching it.
	var world := space.get_world_3d().direct_space_state
	var room_for_camera := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	room_for_camera.shape = ball
	room_for_camera.transform.origin = hotspot.get_camera_pose_position()
	room_for_camera.collision_mask = layer
	var ray := PhysicsRayQueryParameters3D.create(hotspot.get_camera_pose_position(), hotspot.get_focus_target_position(), layer)
	ray.hit_from_inside = true
	ray.exclude = [main.player.get_rid()]
	var hit := world.intersect_ray(ray)
	suite._assert(world.intersect_shape(room_for_camera).is_empty() and (hit.is_empty() or hit["position"].distance_to(ray.to) < 0.15), "%s focus camera is clear" % marker)
	# The beacon hangs in open air, off every walking route.
	ball.radius = 0.05
	room_for_camera.transform.origin = hotspot.get_approach_position() + Vector3(0, 0.24, 0)
	var beacon := space.to_local(room_for_camera.transform.origin)
	var nearest := INF
	for route: Array in routes:
		for i in route[1].size() - 1:
			var a: Vector3 = route[1][i]
			var b: Vector3 = route[1][i + 1]
			nearest = minf(nearest, Vector2(beacon.x, beacon.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(beacon.x, beacon.z), Vector2(a.x, a.z), Vector2(b.x, b.z))))
	suite._assert(world.intersect_shape(room_for_camera).is_empty() and nearest > 0.6, "%s beacon is in the open, %.2f m from the nearest route" % [marker, nearest])

	# On foot: look at it, use it, close it, and do the same again.
	var known: Array = state.discovered_facts.duplicate()
	state.discovered_facts.erase(id)
	var before: int = state.get_discovery_count()
	var counts := []
	for visit in 2:
		player.global_position = space.to_global(stand)
		await suite._physics(4)
		var way: Vector3 = hotspot.get_approach_position() - player.head.global_position
		player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
		await suite._physics(8)
		suite._assert(player.is_on_floor() and player.get_selected_target() == hotspot, "%s can be aimed at on foot, visit %d" % [marker, visit + 1])
		main._on_interact_requested()
		# E starts a story's activity, if it has one. Its story is behind "Read more".
		if str(fact.get("interaction_id", "")) != "":
			var activity: MiniInteraction = main._active_interaction
			suite._assert(activity != null and activity.interaction_id == fact["interaction_id"], "%s starts its activity, visit %d" % [marker, visit + 1])
			if activity != null:
				activity.end_interaction(true)
		suite._assert(panel.visible and panel._current_fact_id == id and rig.get_mode_name() == "inspect" and rig.get_active_camera_count() == 1, "%s opens its story, visit %d" % [marker, visit + 1])
		counts.append(state.get_discovery_count() - before)
		if visit == 1:
			await _check_text(suite, state, panel, marker)
		panel.close_dossier()
		await suite.process_frame
	suite._assert(counts == [1, 1] and state.discovered_facts.count(id) == 1, "%s is recorded once after two visits" % marker)
	suite._assert(not panel.visible and rig.get_mode_name() == "first_person" and rig.get_active_camera_count() == 1, "%s hands the view back" % marker)
	state.discovered_facts.assign(known)


## At the largest text size the panel must keep its size, so that only its text scrolls.
static func _check_text(suite: SceneTree, state: Node, panel: Control, marker: String) -> void:
	var was: float = state.get_setting("text_scale", 1.0)
	var fits := true
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		for view in 2:
			await suite.process_frame
			await suite._until(func() -> bool: return panel._media_rect.texture != null)
			var need := panel.get_combined_minimum_size()
			fits = fits and need.x <= 1120.0 and need.y <= 780.0
			panel._toggle_media_view()
	suite._assert(fits and panel._media_rect.texture != null, "%s story fits its panel at the default and largest text" % marker)
	state.set_setting("text_scale", was, false)


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var state: Node = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var problems: Array = db.validate_all()
	suite._assert(problems.is_empty(), "Data validator reports no errors %s" % [problems])
	for zone: String in FACTS:
		suite._assert(db.get_fact(FACTS[zone]).get("zone") == zone, "%s keeps its 2C story" % zone)
		await check_story(suite, main, FACTS[zone])


## Every field is filled, the sources are complete, and the Log opens the story once found.
static func check_story(suite: SceneTree, main: Node, id: String) -> void:
	var state: Node = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var fact: Dictionary = db.get_fact(id)
	suite._assert(not fact.is_empty(), "%s is in the data" % id)
	if fact.is_empty():
		return
	var blank := ["title", "category", "prompt_question", "prompt_action", "headline_stat", "summary", "body", "did_you_know", "evidence_note",
		"archival_image", "archival_caption", "archival_alt", "blueprint_diagram", "blueprint_alt"].filter(func(k: String) -> bool: return str(fact.get(k, "")).strip_edges().is_empty())
	suite._assert(blank.is_empty(), "%s has every field %s" % [id, blank])
	var sources: Array = db.get_sources_for_fact(id)
	suite._assert(sources.size() == fact["source_ids"].size() and sources.all(func(s: Dictionary) -> bool: return s["url"].begins_with("https://") and s["year"] != null and s["reference"] != ""),
		"%s sources all have a link, a year and a reference" % id)

	# From the Log: hidden until found, then opened with its own button. With no other
	# discoveries, the only button in the list is this story's.
	var known: Array = state.discovered_facts.duplicate()
	var log_panel: Control = main.captains_log
	log_panel._zone_filter = fact["zone"]
	state.discovered_facts.clear()
	main._open_log_panel()
	var closed_book := _read_buttons(log_panel).is_empty()
	log_panel.close_log()
	state.mark_fact_discovered(id)
	state.mark_fact_discovered(id)
	main._open_log_panel()
	await suite.process_frame
	var buttons := _read_buttons(log_panel)
	if buttons.size() == 1:
		buttons[0].pressed.emit()
	suite._assert(closed_book and buttons.size() == 1 and main.dossier_panel.visible and main.dossier_panel._current_fact_id == id
		and state.discovered_facts.count(id) == 1, "%s opens from the Log once found" % id)
	var listed: String = main.dossier_panel._sources_label.text
	suite._assert(main.dossier_panel._sources_head.text == "Sources" and listed != "" and not listed.contains(".0)") and sources.all(func(s: Dictionary) -> bool: return listed.contains("(%d)" % int(s["year"]))),
		"%s lists its sources with whole years" % id)
	main.dossier_panel.close_dossier()
	await suite.process_frame
	log_panel._zone_filter = "all"
	state.discovered_facts.assign(known)


static func _read_buttons(log_panel: Control) -> Array:
	return log_panel._cards.filter(func(c: FolioCard) -> bool: return c.found).map(func(c: FolioCard) -> Button: return c.mount)
