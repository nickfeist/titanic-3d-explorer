extends RefCounted

## Checks and review cameras for the "fourth_funnel" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const PAINT := preload("res://scripts/world/finishes/paint.gd")
const Story := preload("res://tests/m2c/story_markers.gd")
const Funnel := preload("res://scripts/interactions/mini_interactions/fourth_funnel.gd")
const LOCATION := "boat_deck"
const FACT := "fourth_funnel_dummy"
const ID := "dummy_funnel_cutaway"
const STAND := Vector3(9.2, 17.88, 46.4)
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(9.9, 17.88, 46.7), 90, 40],
	["marker", Vector3(8.4, 17.88, 49.6), -39, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["deck beside Funnel 4", [Vector3(7.4, 17.88, 37.0), STAND, Vector3(9.2, 17.88, 54.0)]],
]

var suite: SceneTree
var main: Node
var state: Node
var funnel: MiniInteraction
var real: MeshInstance3D


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	await Story.check_story(suite, main, FACT)
	await Story.check_marker(suite, main, null, FACT + "_marker", LOCATION, STAND, ROUTES, FACT)
	for route: Array in ROUTES:
		var points: Array = route[1].duplicate()
		for way in 2:
			main.player.global_position = points[0]
			await suite._physics(4)
			for i in range(1, points.size()):
				await suite._walk_to(main.player, points[i])
			suite._assert(Vector2(main.player.global_position.x, main.player.global_position.z).distance_to(Vector2(points[-1].x, points[-1].z)) < 0.6, "On foot: %s, way %d" % [route[0], way + 1])
			points.reverse()
	_check_words()

	funnel = main._find_interaction(ID)
	real = main.ship_root.get_node("ExteriorVisualSlot").find_child("Funnel4", true, false)
	suite._assert(funnel != null and real != null and funnel._find_ship_funnel() == real and real.visible and not funnel._model.visible, "Funnel: the ship's own stands, and the cutaway is hidden")
	_check_model()
	state.set_setting("reduced_motion", false, false)
	await _check_by_keyboard()
	await _check_by_mouse()
	await _check_demo()
	await _check_ways_out()
	await _check_reduced_motion()
	await _check_layout()
	await _check_freed()
	state.set_setting("reduced_motion", true, false)


## What the brief asks the story to say, with the 1911 and 1912 words kept exact.
func _check_words() -> void:
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact(FACT)
	var body: String = fact["body"]
	suite._assert(["used for ventilating purposes and has also built into it the chimney from the extensive galleys.", "It does not serve fire at all", "went up the dummy funnel", "turbine room", "unlabelled", "Other uses are less sure"].all(
		func(words: String) -> bool: return body.contains(words)), "Funnel story names the rooms served, quotes its sources and gives the disagreement")
	suite._assert(fact["evidence_note"].contains("reconstruction") and Funnel.PATHS[1]["status"].contains("reconstructed") and Funnel.PATHS[0]["status"].contains("assumption"), "Funnel: what is reconstructed says so")


## The closed cutaway must take the place of the ship's funnel without a jump.
func _check_model() -> void:
	var shell := funnel._model.find_child("Funnel4Shell", true, false) as MeshInstance3D
	var cover := funnel._model.find_child("Funnel4Cover", true, false) as MeshInstance3D
	var both := (shell.global_transform * shell.get_aabb()).merge(cover.global_transform * cover.get_aabb())
	var box := real.global_transform * real.get_aabb()
	suite._assert(both.position.distance_to(box.position) < 0.01 and both.end.distance_to(box.end) < 0.01, "Funnel: the cutaway's two halves have the size and place of the ship's funnel")
	var triangles := 0
	for part: MeshInstance3D in funnel._model.find_children("*", "MeshInstance3D", true, false):
		triangles += part.mesh.get_faces().size() / 3
	suite._assert(triangles < 40000 and funnel._model.find_children("*", "CollisionObject3D", true, false).is_empty(), "Funnel: %d triangles, and nothing to walk into" % triangles)
	# The markings must lie inside the funnel they describe.
	var outside := []
	for i in Funnel.PATHS.size():
		for j in funnel._streams[i].multimesh.instance_count:
			var at: Vector3 = funnel.mark_place(i, j).origin
			if absf(at.z - Funnel.centre(at.y) - Funnel.PATHS[i]["ahead"]) > 2.95 or at.x > 0.36 or at.x < -2.1:
				outside.append([i, j])
	suite._assert(outside.is_empty(), "Funnel: every mark lies inside its funnel %s" % [outside])


func _check_by_keyboard() -> void:
	await _open()
	var overlay: Control = main._overlays[funnel]
	suite._assert(funnel.is_active and overlay.visible and _focus() == overlay._open_button and _is_whole(), "Funnel: E starts it whole, with the keyboard on Open")
	await _tap(KEY_O)
	suite._assert(funnel.section_open and _is_cut() and funnel._model.find_child("Funnel4Cover", true, false).visible, "Funnel: O opens the section and hides the ship's funnel")
	await suite.create_timer(Funnel.LIFT_SECONDS + 0.2).timeout
	suite._assert(is_zero_approx(funnel.cover) and funnel._covers.all(func(p: ShaderMaterial) -> bool: return p.get_shader_parameter("lowest") > 42.9), "Funnel: the starboard side lifts right away")
	suite._assert(funnel._covers.any(func(p: ShaderMaterial) -> bool: return (p.get_shader_parameter("paint") as Color).is_equal_approx(PAINT.BUFF)), "Funnel: the lifted side wears the funnel's own buff")
	for i in 3:
		await _tap([KEY_1, KEY_2, KEY_3][i])
		var button: Button = overlay._path_buttons[i]
		suite._assert(funnel.traced == i and funnel.status.begins_with("%d." % (i + 1)) and button.text.begins_with("▶") and button.text.ends_with("on") and funnel._tags[i].text.begins_with("▶"), "Funnel: %d traces a path and names it in words" % (i + 1))
		var before: Transform3D = funnel.mark_place(i, 3)
		await suite.create_timer(0.3).timeout
		suite._assert(funnel.mark_place(i, 3).origin.y != before.origin.y, "Funnel: path %d moves" % (i + 1))
	await _tap(KEY_3)
	suite._assert(funnel.traced == Funnel.NONE and funnel.section_open, "Funnel: the same key again stops the trace")
	await _tap(KEY_O)
	await suite.create_timer(0.3).timeout
	suite._assert(not funnel.section_open and _is_cut(), "Funnel: the ship's funnel stays hidden while the side comes back")
	await suite.create_timer(Funnel.LIFT_SECONDS).timeout
	suite._assert(_is_whole() and funnel.is_active, "Funnel: then it is whole again")
	await _tap(KEY_2)
	suite._assert(funnel.section_open and funnel.traced == 1 and _is_cut(), "Funnel: choosing a path opens the section first")
	var reached := []
	overlay._open_button.grab_focus()
	for i in 8:
		reached.append(_focus().text.get_slice(" [", 0).trim_prefix("▶ "))
		await _tap(KEY_TAB)
	suite._assert(reached == ["Close the section", "Turbine-room air", "Galley smoke", "Boiler smoke", "Replay", "Watch demonstration", "Read more", "Step back"], "Funnel: Tab reaches every button %s" % [reached])
	funnel.replay()
	suite._assert(_is_whole() and funnel.traced == Funnel.NONE, "Funnel: Replay starts again with the funnel whole")
	await _tap(KEY_ESCAPE)
	await _check_closed("Esc")


func _check_by_mouse() -> void:
	await _open()
	var overlay: Control = main._overlays[funnel]
	await _click(overlay._open_button)
	suite._assert(_is_cut(), "Funnel: a click opens the section")
	for i in 3:
		await _click(overlay._path_buttons[i])
		suite._assert(funnel.traced == i, "Funnel: a click traces path %d" % (i + 1))
	await _click(PanelFocus.buttons_named(overlay, "Step back [Esc]")[0])
	await _check_closed("a click on Step back")


func _check_demo() -> void:
	await _open()
	funnel.play_captioned_demo()
	var seen := []
	var watch := func() -> void:
		if funnel.traced != Funnel.NONE and not funnel.traced in seen:
			seen.append(funnel.traced)
	funnel.section_changed.connect(watch)
	await suite._until(func() -> bool: return not funnel.demo_running)
	funnel.section_changed.disconnect(watch)
	suite._assert(seen == [0, 1, 2] and _is_whole() and funnel.is_active, "Funnel: the demonstration shows all three paths, then closes the section")
	funnel.play_captioned_demo()
	await suite.create_timer(4.0).timeout
	await _tap(KEY_3)
	await suite.create_timer(6.0).timeout
	suite._assert(not funnel.demo_running and funnel.traced == 2, "Funnel: a key stops the demonstration and keeps the visitor's choice")
	await _tap(KEY_ESCAPE)
	await _check_closed("Esc after the demonstration")


## Each way out is taken with the section open, and again while it is lifting and closing.
func _check_ways_out() -> void:
	var save := "user://fourth_funnel_test_save.json"
	var kept: Dictionary = state.to_save_dict().duplicate(true)
	state.save_state(save)
	var ways := {
		"closing": func() -> void: funnel.end_interaction(),
		"Read more": func() -> void:
			funnel.end_interaction(true)
			await suite.process_frame
			suite._assert(real.visible and not funnel._model.visible and main.dossier_panel.visible, "Funnel: whole behind its story")
			main.dossier_panel.close_dossier(),
		"Esc": func() -> void: await _tap(KEY_ESCAPE),
		"the map": func() -> void:
			main._open_map_panel()
			main.deck_map.close_map(),
		"another story": func() -> void:
			main._open_dossier_for_fact("welin_davits_lifeboats", null)
			main.dossier_panel.close_dossier(),
		"travelling on deck": func() -> void:
			await main.interior_manager.travel_to_location("bow", false, true)
			main.interior_manager.travel_to_location("boat_deck", false, true),
		"travelling indoors": func() -> void:
			await main.interior_manager.travel_to_location("cafe_parisien", false, true)
			suite._assert(real.visible and not funnel._model.visible, "Funnel: whole while the visitor is indoors")
			await main.interior_manager.exit_current_interior(false, true),
		"entering orbit": func() -> void:
			main.camera_rig.enter_orbit(true)
			await suite.process_frame
			suite._assert(real.visible and not funnel._model.visible and main.camera_rig.get_mode_name() == "orbit", "Funnel: whole in the orbit view")
			await main.camera_rig.exit_orbit(true),
		"a night change": func() -> void:
			state.set_night(true, false)
			await suite.process_frame
			suite._assert(real.visible and not funnel._model.visible, "Funnel: whole after nightfall")
			state.set_night(false, false),
		"loading a save": func() -> void: state.load_state(save),
	}
	for way: String in ways:
		for stage: String in ["open", "lifting", "closing again"]:
			main.player.global_position = STAND
			await suite._until(func() -> bool: return not main.interior_manager.is_transferring)
			state.set_setting("reduced_motion", false, false)
			main._start_interaction_by_id(ID, main._find_hotspot_by_fact(FACT))
			funnel.open_section()
			await suite.create_timer(0.3 if stage == "lifting" else 1.5).timeout
			if stage == "open":
				funnel.trace(2)
			elif stage == "closing again":
				funnel.close_section()
				await suite.create_timer(0.3).timeout
			var was_cut := _is_cut()
			await ways[way].call()
			await suite._until(func() -> bool: return not main.interior_manager.is_transferring)
			suite._assert(was_cut, "Funnel: cut open before %s, %s" % [way, stage])
			await _check_closed("%s, %s" % [way, stage])
	await suite.create_timer(2.0).timeout
	await _check_closed("waiting")
	state._apply_loaded_dict(kept)
	for file: String in [save, save + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _check_reduced_motion() -> void:
	state.set_setting("reduced_motion", true, false)
	await _open()
	await _tap(KEY_1)
	suite._assert(_is_cut() and is_zero_approx(funnel.cover), "Funnel: with reduced motion the section opens at once")
	var still := true
	for i in 3:
		funnel.trace(i)
		var before := _places(i)
		await suite.create_timer(0.5).timeout
		still = still and _places(i) == before
	suite._assert(still, "Funnel: with reduced motion the marks hold still")
	# The marks are told apart by shape and size, not only by colour.
	var sizes := Funnel.PATHS.map(func(p: Dictionary) -> Vector3: return Funnel._mark(p["shape"]).get_aabb().size)
	suite._assert(sizes[0] != sizes[1] and sizes[1] != sizes[2] and sizes[0] != sizes[2]
		and funnel.mark_place(2, 3).basis.get_scale().x > 1.9 * funnel.mark_place(1, 3).basis.get_scale().x, "Funnel: each path has its own shape, and the chosen one is larger")
	await _tap(KEY_O)
	suite._assert(_is_whole(), "Funnel: with reduced motion it closes at once")
	await _tap(KEY_ESCAPE)
	await _check_closed("Esc with reduced motion")


## Both funnels, their names and labels stay on screen, clear of the panel and of each other.
func _check_layout() -> void:
	var was: float = state.get_setting("text_scale", 1.0)
	var window: Vector2i = suite.root.size
	suite.root.size = Vector2i(1920, 1080)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		await _open()
		funnel.trace(1) # The longest status line.
		await suite.process_frame
		await suite.process_frame
		var camera := main.get_viewport().get_camera_3d() as Camera3D
		var overlay: Control = main._overlays[funnel]
		var panel := overlay.get_global_rect()
		var screen := overlay.get_viewport_rect()
		var card: Rect2 = main.hud._status_card.get_global_rect()
		var toast := Rect2(20, screen.size.y - 146, 360, 126)
		var hidden := []
		for ahead: float in [0.0, Funnel.WORKING]:
			for y: float in [21.0, 31.0, 42.5]:
				for side: float in [-3.7, 3.7]:
					var at := camera.unproject_position(Vector3(0.3, y, Funnel.centre(y) + ahead + side))
					if not screen.has_point(at) or panel.has_point(at):
						hidden.append([ahead, y, side, at])
		suite._assert(hidden.is_empty() and screen.encloses(panel) and not panel.intersects(card) and not panel.intersects(toast), "Funnel: at %d%% text both funnels are clear of the panel %s %s" % [size * 100, panel, hidden])
		var boxes: Array[Rect2] = []
		for label: Label3D in funnel._tags + funnel._titles:
			boxes.append(_label_box(label, camera, screen))
		var clash := []
		for i in boxes.size():
			if not screen.encloses(boxes[i]) or boxes[i].intersects(panel) or boxes[i].intersects(main.hud._controls.get_child(0).get_global_rect()):
				clash.append([i, boxes[i]])
			for j in i:
				if boxes[i].intersects(boxes[j]):
					clash.append([i, j])
		suite._assert(clash.is_empty(), "Funnel: at %d%% text every label is clear %s" % [size * 100, clash])
		await _tap(KEY_ESCAPE)
	suite.root.size = window
	state.set_setting("text_scale", was, false)


func _label_box(label: Label3D, camera: Camera3D, screen: Rect2) -> Rect2:
	var font := ThemeDB.fallback_font
	var need := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, label.font_size)
	# A fixed-size label is drawn as if it stood one metre from the camera.
	var scale := label.pixel_size * screen.size.y / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	return Rect2(camera.unproject_position(label.global_position) - need * scale * 0.5, need * scale)


## If the story's scene goes while the section is open, the ship keeps its funnel.
func _check_freed() -> void:
	await _open()
	await _tap(KEY_2)
	suite._assert(_is_cut(), "Funnel: cut open before its scene goes")
	var stories: Node = funnel.get_parent()
	var holder := stories.get_parent()
	var place := stories.get_index()
	holder.remove_child(stories)
	suite._assert(real.visible and not funnel.is_active and main._active_interaction == null, "Funnel: whole after its scene is taken away")
	stories.free()
	await suite.process_frame
	suite._assert(real.visible and main.camera_rig.get_mode_name() == "first_person" and not main.player.controls_locked, "Funnel: whole after its scene is freed")
	var again: Node = load("res://scenes/stories/fourth_funnel.tscn").instantiate()
	again.name = "FourthFunnel"
	holder.add_child(again)
	holder.move_child(again, place)
	funnel = main._find_interaction(ID)
	await _open()
	await _tap(KEY_1)
	suite._assert(_is_cut(), "Funnel: works again when its scene comes back")
	await _tap(KEY_ESCAPE)
	await _check_closed("Esc in the new scene")


# --- Tools ---

func _is_whole() -> bool:
	return real.visible and not funnel._model.visible and not funnel.section_open


func _is_cut() -> bool:
	return funnel._model.visible and not real.visible


func _check_closed(how: String) -> void:
	await suite.process_frame
	var marks: Array = funnel._streams + funnel._tags + funnel._titles + funnel._lines
	suite._assert(_is_whole() and not funnel.is_active and is_equal_approx(funnel.cover, 1.0) and not marks.any(func(m: Node3D) -> bool: return m.visible)
		and main._active_interaction == null and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1
		and not main.player.controls_locked, "Funnel: whole again after %s" % how)


func _places(path: int) -> Array:
	return range(funnel._streams[path].multimesh.instance_count).map(func(i: int) -> Transform3D: return funnel.mark_place(path, i))


## Walks up, looks at the marker and presses E.
func _open() -> void:
	var marker: Node3D = main._find_hotspot_by_fact(FACT)
	main.player.global_position = STAND
	await suite._physics(4)
	var way: Vector3 = marker.get_approach_position() - main.player.head.global_position
	main.player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)
	await _tap(KEY_E)
	# The camera takes a moment to arrive.
	await suite.create_timer(0.6).timeout


func _focus() -> Control:
	return main.get_viewport().gui_get_focus_owner()


func _tap(code: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


func _click(control: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		# The window may scale the interface.
		event.position = suite.root.get_final_transform() * control.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


## Photographs of the activity, its three paths and its story, at both text sizes.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	var settings: Node = tool.root.get_node("GameState")
	var hotspot: Node = main_scene._find_hotspot_by_fact(FACT)
	main_scene.player.global_position = STAND
	for size: float in [1.0, 1.3]:
		settings.set_setting("text_scale", size, false)
		main_scene._start_interaction_by_id(ID, hotspot)
		var shown: Node = main_scene._active_interaction
		await tool._settle(24)
		await tool._capture("funnel_shut_%s_%d" % [time, size * 100])
		for path in [-1, 0, 1, 2]:
			shown.open_section()
			shown.trace(path)
			await tool._settle(12)
			await tool._capture("funnel_path%d_%s_%d" % [path + 1, time, size * 100])
		shown.end_interaction(true)
		await tool._settle(24)
		await tool._capture("funnel_story_%s_%d" % [time, size * 100])
		main_scene.dossier_panel._toggle_media_view()
		await tool._settle(12)
		await tool._capture("funnel_diagram_%s_%d" % [time, size * 100])
		main_scene.dossier_panel.close_dossier()
	settings.set_setting("text_scale", 1.0, false)
	# Half way up: the starboard side as it lifts, seen from the standing point itself.
	settings.set_setting("reduced_motion", false, false)
	main_scene._start_interaction_by_id(ID, hotspot)
	main_scene._active_interaction.open_section()
	await tool.create_timer(0.75).timeout
	await tool._capture("funnel_lifting_" + time)
	settings.set_setting("reduced_motion", true, false)
	main_scene._active_interaction.stop_work()
	main_scene._active_interaction.cover = 0.0
	main_scene.get_node("UILayer").hide()
	main_scene.camera_rig._set_single_camera(main_scene.camera_rig._player_cam)
	main_scene.player.set_look_angles(deg_to_rad(86), deg_to_rad(36))
	await tool._settle(24)
	await tool._capture("funnel_from_standing_point_" + time)
	main_scene.get_node("UILayer").show()
	main_scene._active_interaction.end_interaction()
	# The marker is photographed next, as it looks before its story is found.
	settings.discovered_facts.erase(FACT)
	settings.settings_changed.emit()
