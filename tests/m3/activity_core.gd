extends RefCounted

## Checks for the activity base, its overlay and keyboard control. There is no LOCATION, so
## check() runs once, out on deck. Everything a visitor does here is a real key or mouse event.

const SAMPLE := "res://tests/fixtures/sample_activity.tscn"
const STORY := "sample_bell_story"

var suite: SceneTree
var main: Node
var player: CharacterBody3D
var state: Node


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	player = main.player
	state = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var kept: Dictionary = state.to_save_dict()
	var known: Array = state.discovered_facts.duplicate()
	var done: Array = state.completed_interactions.duplicate()
	var quiet: bool = state.is_reduced_motion()
	state.set_setting("reduced_motion", false, false)
	var story: Dictionary = db.get_fact("welin_davits_lifeboats").duplicate(true)
	story.merge({"id": STORY, "title": "Sample Bell", "interaction_id": "sample_bell"}, true)
	db.facts_by_id[STORY] = story

	await _check_sample("on deck", main.ship_root, Vector3(8.1, 18.95, -64.3), "boat_deck")
	await _check_sample("in a room", null, Vector3(0.0, 1.0, 0.0), "marconi_room")
	await _check_telegraph()
	await _check_looking()
	await _check_panels()
	db.facts_by_id.erase(STORY)
	await _follow_a_message()

	await main.interior_manager.travel_to_location("boat_deck", false, true)
	state.clear_route()
	state.discovered_facts.assign(known)
	state.completed_interactions.assign(done)
	if kept["active_route_id"] != "":
		state.active_route_id = kept["active_route_id"]
		state.active_route_stop = kept["active_route_stop"]
	state.set_setting("reduced_motion", quiet, false)


# --- A small activity, with no change to main.gd ---

func _check_sample(where: String, parent: Node3D, at: Vector3, zone: String) -> void:
	await main.interior_manager.travel_to_location(zone, false, true)
	var indoors: bool = main.interior_manager.is_indoors
	if parent == null:
		parent = main.interior_manager.active_interior_instance
	var bell: MiniInteraction = load(SAMPLE).instantiate()
	var marker: Node3D = bell.get_node(STORY + "_marker")
	marker.interior_target = indoors
	marker.render_layer = 2 if indoors else 1
	bell.position = at
	parent.add_child(bell)
	state.discovered_facts.erase(STORY)
	await _look_at(marker)

	# By keyboard alone.
	suite._assert(player.get_selected_target() == marker and main.can_start_interaction("sample_bell"), "Sample %s: within reach" % where)
	await _tap(KEY_E)
	var overlay: Control = main._overlays.get(bell)
	suite._assert(bell.is_active and overlay != null and overlay.visible and state.is_fact_discovered(STORY)
		and main.camera_rig.get_mode_name() == "inspect" and main.camera_rig.get_active_camera_count() == 1, "Sample %s: E starts it, and records its story at once" % where)
	suite._assert(marker.suppressed and main.camera_rig._inspect_cam.cull_mask == (2 if indoors else 1), "Sample %s: the camera sees the right layer" % where)
	suite._assert(_focus() != null and _focus().text.begins_with("Pull"), "Sample %s: the keyboard starts on its own control" % where)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	suite._assert(bell.pulls == 2 and overlay._status_label.text == "Bell rung 2 times", "Sample %s: works by its key and by its focused button" % where)
	for key: int in [KEY_M, KEY_J, KEY_V, KEY_N]:
		await _tap(key)
	suite._assert(bell.is_active and not main.input_router.has_open_panel() and not state.is_night, "Sample %s: other shortcuts wait until it closes" % where)
	var reached := []
	for i in 5:
		reached.append(_focus().text)
		await _tap(KEY_TAB)
	suite._assert(reached == ["Pull the handle [Down]", "Replay", "Watch demonstration", "Read more", "Step back [Esc]"] and _focus().text == reached[0],
		"Sample %s: Tab goes round every button and back %s" % [where, reached])
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	suite._assert(bell.pulls == 0 and bell.is_active, "Sample %s: Replay returns to the start" % where)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	await suite.create_timer(1.3).timeout
	suite._assert(bell.demo_running and bell.pulls == 2, "Sample %s: the demonstration plays by itself" % where)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	suite._assert(not bell.is_active and main.dossier_panel.visible and main.dossier_panel._current_fact_id == STORY and not marker.suppressed, "Sample %s: Read more opens its story" % where)
	main.dossier_panel._try_btn.pressed.emit()
	await suite.process_frame
	suite._assert(bell.is_active and not main.dossier_panel.visible, "Sample %s: its story starts it again" % where)
	await _tap(KEY_ESCAPE)
	await _check_closed(bell, "Sample %s: Esc" % where)

	# By mouse alone.
	await _look_at(marker)
	await _click(Vector2(960, 540))
	suite._assert(bell.is_active, "Sample %s: a click starts it" % where)
	await _click_button("Pull the handle [Down]")
	suite._assert(bell.pulls == 1, "Sample %s: a click works its control" % where)
	await _click_button("Step back [Esc]")
	await _check_closed(bell, "Sample %s: a click on Step back" % where)

	await _close_at_every_stage(bell, marker, where)
	await _interrupt(bell, marker, zone, where)

	if is_instance_valid(bell):
		main._start_interaction_by_id("sample_bell", bell.get_node(STORY + "_marker"))
		bell.free()
		await suite.process_frame
		suite._assert(_is_free() and not is_instance_valid(overlay), "Sample %s: taking the prop away closes it" % where)
	suite._assert(not main.can_start_interaction("sample_bell"), "Sample %s: gone, so it cannot start" % where)


func _close_at_every_stage(bell: MiniInteraction, marker: Node, where: String) -> void:
	var stages := {
		"in the same frame": func() -> void: pass,
		"as the camera moves": func() -> void: await suite.create_timer(0.1).timeout,
		"with a key held": func() -> void: _key(KEY_DOWN, true),
		"mid-movement": func() -> void:
			bell.pull()
			await suite.create_timer(0.1).timeout,
		"as the part springs back": func() -> void:
			bell.pull()
			await suite.create_timer(0.5).timeout,
		"early in the demonstration": func() -> void:
			bell.play_captioned_demo()
			await suite.process_frame,
		"late in the demonstration": func() -> void:
			bell.play_captioned_demo()
			await suite.create_timer(1.1).timeout,
		"after Replay": func() -> void:
			bell.pull()
			bell.replay(),
	}
	for stage: String in stages:
		main._start_interaction_by_id("sample_bell", marker)
		await stages[stage].call()
		main._on_exit_interaction()
		_key(KEY_DOWN, false)
		await _check_closed(bell, "Sample %s: closing %s" % [where, stage])
	# Nothing that was waiting may still happen.
	await suite.create_timer(2.1).timeout
	suite._assert(bell.pulls == 0 and bell.get_node("Handle").position == bell.REST and not _is_ringing(), "Sample %s: nothing happens after it closes" % where)


## Everything that takes the visitor elsewhere must end it first.
func _interrupt(bell: MiniInteraction, marker: Node, zone: String, where: String) -> void:
	var panels := {
		"the map": main._open_map_panel, "the Log": main._open_log_panel, "the menu": main._on_toggle_pause,
		"another story": main._open_dossier_for_fact.bind("welin_davits_lifeboats", null),
	}
	for name: String in panels:
		main._start_interaction_by_id("sample_bell", marker)
		bell.pull()
		panels[name].call()
		await suite.process_frame
		suite._assert(not bell.is_active and not _is_ringing() and main.input_router.has_open_panel() and player.controls_locked, "Sample %s: %s ends it" % [where, name])
		await _tap(KEY_ESCAPE)
		await _check_closed(bell, "Sample %s: %s" % [where, name])

	main._start_interaction_by_id("sample_bell", marker)
	bell.pull()
	await main.camera_rig.enter_orbit(true)
	suite._assert(not bell.is_active and not _is_ringing() and main.camera_rig.get_mode_name() == "orbit" and main.camera_rig.get_active_camera_count() == 1
		and not main.can_start_interaction("sample_bell"), "Sample %s: orbit ends it" % where)
	await main.camera_rig.exit_orbit(true)
	main.input_router.sync_controls()
	await _check_closed(bell, "Sample %s: orbit" % where)

	# Leaving a room frees the activity, so only the state left behind can be checked there.
	main._start_interaction_by_id("sample_bell", marker)
	bell.pull()
	await main._on_map_travel_requested("bridge")
	suite._assert(_is_free() and not _is_ringing() and not main.interior_manager.is_indoors, "Sample %s: map travel ends it" % where)
	if zone == "boat_deck":
		suite._assert(not bell.is_active and not main.can_start_interaction("sample_bell"), "Sample %s: too far away to start from the bridge" % where)
		main._start_interaction_by_id("sample_bell")
		suite._assert(not bell.is_active and _is_free(), "Sample %s: a story read far away does not start it" % where)


func _check_closed(bell: MiniInteraction, how: String) -> void:
	await suite.process_frame
	suite._assert(not bell.is_active and _is_free() and not _is_ringing(), how + " leaves one camera, free movement and no sound")


func _is_free() -> bool:
	return main._active_interaction == null and not main.input_router.has_active_interaction() and not main.input_router.has_open_panel() \
		and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1 and player.camera.current \
		and not player.controls_locked and _focus() == null


func _is_ringing() -> bool:
	return suite.root.get_node("AudioManager").find_children("*", "AudioStreamPlayer", true, false).any(
		func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream.resource_path.contains("telegraph"))


# --- The telegraph, now on the shared base ---

func _check_telegraph() -> void:
	await main.interior_manager.travel_to_location("bridge", false, true)
	var telegraph: Node = main._find_interaction("engine_telegraph")
	var marker: Node = main._find_hotspot_by_fact("bridge_engine_telegraphs")
	telegraph.set_order_index(6)
	await suite.create_timer(1.0).timeout
	main._start_interaction_by_id("engine_telegraph", marker)
	await suite.process_frame
	await suite.process_frame
	suite._assert(_focus() != null and _focus().words() == "FULL\nAHEAD" and _focus().is_on(), "Telegraph: the keyboard starts on the current order")
	await _tap(KEY_RIGHT)
	suite._assert(telegraph.get_current_order_label() == "HALF AHEAD" and telegraph.get_reply_order_label() == "FULL AHEAD", "Telegraph: arrow keys still move the lever")
	await suite.create_timer(1.1).timeout
	suite._assert(telegraph.get_reply_order_label() == "HALF AHEAD" and main.telegraph_overlay._status_label.text.ends_with("HALF AHEAD"), "Telegraph: the Engine Room replies")
	telegraph.play_captioned_demo()
	await suite.create_timer(0.3).timeout
	suite._assert(telegraph.get_current_order_label() == "STOP", "Telegraph: the demonstration rings Stop first")
	await suite.create_timer(1.6).timeout
	suite._assert(telegraph.get_current_order_label() == "FULL ASTERN", "Telegraph: then Full Astern")
	await _tap(KEY_ESCAPE)
	suite._assert(telegraph.get_reply_order_label() == "FULL ASTERN", "Telegraph: closing before the reply leaves both pointers agreeing")
	await suite.create_timer(1.0).timeout
	suite._assert(_is_free() and not _is_ringing(), "Telegraph: nothing rings after it closes")
	telegraph._reset()


# --- Turning with the arrow keys ---

func _check_looking() -> void:
	await main.interior_manager.travel_to_location("boat_deck", false, true)
	var was: float = state.get_setting("keyboard_look_speed")
	var turned := {}
	for speed: float in [60.0, 120.0]:
		state.set_setting("keyboard_look_speed", speed, false)
		player.set_look_angles(0.0, 0.0)
		var spot := player.global_position
		await _hold(KEY_RIGHT, 0.8)
		turned[speed] = -rad_to_deg(player.rotation.y)
		suite._assert(Vector2(spot.x - player.global_position.x, spot.z - player.global_position.z).length() < 0.02, "The Right arrow does not walk")
	suite._assert(turned[60.0] > 25.0 and turned[60.0] < 60.0 and turned[120.0] > turned[60.0] * 1.6, "The Right arrow turns right at the chosen speed %s" % turned)
	state.set_setting("keyboard_look_speed", was, false)
	await _hold(KEY_UP, 0.3)
	suite._assert(player.head.rotation.x > 0.05, "The Up arrow looks up")
	player.set_look_angles(0.0, 0.0)
	var from := player.global_position
	await _hold(KEY_W, 0.5)
	suite._assert(from.z - player.global_position.z > 1.0, "W walks")
	main._on_toggle_pause()
	await _hold(KEY_LEFT, 0.2)
	suite._assert(is_zero_approx(player.rotation.y), "The view holds still behind a panel")
	main.ship_menu.close()


# --- Every panel can be used from the keyboard ---

func _check_panels() -> void:
	state.discovered_facts.assign(["bridge_engine_telegraphs"])
	await _tap(KEY_J)
	suite._assert(main.captains_log.visible and _focus() is FolioCard.Mount and _focus().card.found, "Log: opens on a story to read")
	await _check_tab_order(main.captains_log, "Log")
	await _tap(KEY_J)
	state.discovered_facts.clear()
	await _tap(KEY_J)
	suite._assert(PanelFocus.is_in(main.captains_log), "Log: has the keyboard when it is empty")
	await _tap(KEY_ESCAPE)

	await _tap(KEY_M)
	suite._assert(main.deck_map.visible and _focus().text == "Travel Here", "Map: opens on a place to go")
	await _check_tab_order(main.deck_map, "Map")
	await _tap(KEY_M)
	main._open_map_panel("stern")
	await suite.process_frame
	await _tap(KEY_ENTER)
	await _until(func() -> bool: return state.current_zone_id == "stern" and not main.interior_manager.is_transferring)
	suite._assert(state.current_zone_id == "stern" and _is_free(), "Map: opens on the place asked for, and Enter travels there")

	await _tap(KEY_ESCAPE)
	suite._assert(main.ship_menu.visible and _focus().text == "Resume", "Menu: opens on Resume")
	await _check_tab_order(main.ship_menu, "Ship's menu")
	main.ship_menu._items["settings"].grab_focus()
	await _tap(KEY_ENTER)
	await _check_tab_order(main.pause_menu, "Menu")
	var slider: HSlider = main.pause_menu._key_look_slider
	var was: float = state.get_setting("keyboard_look_speed")
	slider.grab_focus()
	await _tap(KEY_RIGHT)
	suite._assert(is_equal_approx(state.get_setting("keyboard_look_speed"), was + 10.0), "Menu: arrow keys set the turning speed")
	await _tap(KEY_LEFT)
	slider.release_focus()
	await _tap(KEY_TAB)
	suite._assert(PanelFocus.is_in(main.pause_menu), "Menu: Tab brings back a lost keyboard focus")
	await _tap(KEY_ESCAPE)
	suite._assert(main.ship_menu.visible and not main.pause_menu.visible and _focus().text == "Settings", "Menu: Esc in Settings goes back to the ship's menu")
	await _tap(KEY_ESCAPE)
	suite._assert(_is_free(), "Menu: Esc closes it")


## Tab must visit every control, stay inside the panel, and show where it is.
func _check_tab_order(panel: Control, name: String) -> void:
	var all := PanelFocus.controls_in(panel)
	var seen := {}
	var hidden := []
	for i in all.size():
		var at := _focus()
		if at == null or not panel.is_ancestor_of(at):
			break
		seen[at] = true
		await suite.process_frame
		var outline: Rect2 = main.get_node("UILayer/PanelFocus")._outline_rect()
		if not outline.has_area() or not panel.get_global_rect().encloses(outline):
			hidden.append(at)
		await _tap(KEY_TAB)
	suite._assert(all.size() > 3 and seen.size() == all.size() and hidden.is_empty(), "%s: Tab shows each of its %d controls in turn (%d reached, %s hidden)" % [name, all.size(), seen.size(), hidden])


# --- The guided route from start to finish, with key events only ---

func _follow_a_message() -> void:
	await main.interior_manager.travel_to_location("boat_deck", false, true)
	player.set_look_angles(deg_to_rad(18.0), 0.0)
	state.discovered_facts.clear()
	state.clear_route()
	main._show_welcome()
	await suite.process_frame
	await suite.process_frame
	suite._assert(_focus() != null and _focus().text.begins_with("Follow a Message"), "Route: the welcome opens on the guided walk")
	await _tap(KEY_ENTER)
	suite._assert(state.active_route_id == "follow_a_message" and state.active_route_stop == 0 and _is_free(), "Route: Enter starts it")

	await _steer_to(Vector3(7.9, 0, -70.0))
	await _steer_to(Vector3(5.6, 0, -73.8))
	await _face(main._find_hotspot_by_fact("bridge_engine_telegraphs"))
	await _tap(KEY_E)
	suite._assert(state.active_route_stop == 1 and main._active_interaction != null, "Route: walked to the telegraph and used it")
	await _tap(KEY_DOWN)
	await _tap(KEY_ESCAPE)

	await _steer_to(Vector3(7.9, 0, -70.0))
	await _steer_to(Vector3(8.0, 0, -64.5))
	await _face(main._find_hotspot_by_fact("welin_davits_lifeboats"))
	await _tap(KEY_E)
	suite._assert(state.active_route_stop == 2 and main.dossier_panel.visible, "Route: walked to the davits and read their story")
	await _tap(KEY_ESCAPE)

	await _steer_to(Vector3(7.5, 0, -57.0))
	await _steer_to(Vector3(4.4, 0, -52.0))
	await _face(main.find_child("MarconiEntranceDoor", true, false))
	await _tap(KEY_E)
	await _until(func() -> bool: return main.interior_manager.is_indoors and not main.interior_manager.is_transferring)
	await _face(main._find_hotspot_by_fact("marconi_ice_warnings"))
	await _tap(KEY_E)
	suite._assert(state.active_route_stop == 3 and main.dossier_panel.visible and state.get_current_route_stop().is_empty(), "Route: entered the Marconi Room and finished it")
	await _tap(KEY_ESCAPE)
	suite._assert(_is_free(), "Route: free to go on exploring")


## Turns with the arrow keys until the target is in the middle of the view.
func _face(target: Node3D) -> void:
	await _turn_to(target.get_approach_position(), 1.5, true)
	await suite._physics(8)
	suite._assert(player.get_selected_target() == target, "Route: %s is in view, using the arrow keys" % target.name)


func _turn_to(point: Vector3, within_deg: float, pitch: bool) -> void:
	var held := 0
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		var way: Vector3 = point - player.head.global_position
		var yaw := rad_to_deg(angle_difference(player.rotation.y, atan2(-way.x, -way.z)))
		var tilt := rad_to_deg(atan2(way.y, Vector2(way.x, way.z).length()) - player.head.rotation.x) if pitch else 0.0
		var want: int = 0
		if absf(yaw) > within_deg:
			want = KEY_LEFT if yaw > 0.0 else KEY_RIGHT
		elif absf(tilt) > within_deg:
			want = KEY_UP if tilt > 0.0 else KEY_DOWN
		if want != held:
			if held != 0:
				_key(held, false)
			if want != 0:
				_key(want, true)
			held = want
		if want == 0:
			return
		await suite.process_frame
	_key(held, false)


## Walks with W and stops to turn with the arrow keys whenever the heading is off.
func _steer_to(point: Vector3) -> void:
	var left := func() -> float: return Vector2(point.x - player.global_position.x, point.z - player.global_position.z).length()
	var deadline := Time.get_ticks_msec() + 15000
	while left.call() > 0.5 and Time.get_ticks_msec() < deadline:
		await _turn_to(point, 2.0, false)
		_key(KEY_W, true)
		await suite._physics(12)
		_key(KEY_W, false)
		await suite.process_frame
	suite._assert(left.call() <= 0.5, "Route: walked to %s, and stands at %s" % [point, player.global_position])


# --- Events ---

func _key(code: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _tap(code: int) -> void:
	_key(code, true)
	await suite.process_frame
	_key(code, false)
	await suite.process_frame
	await suite.process_frame


func _hold(code: int, seconds: float) -> void:
	_key(code, true)
	await suite.create_timer(seconds).timeout
	_key(code, false)
	await suite.process_frame


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = suite.root.get_final_transform() * at
		event.global_position = event.position
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


func _click_button(text: String) -> void:
	var button := PanelFocus.buttons_named(main._overlay_for(main._active_interaction), text)[0]
	await _click(button.get_global_rect().get_center())


func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


func _look_at(marker: Node3D) -> void:
	await suite._physics(8)
	var way: Vector3 = marker.get_approach_position() - player.head.global_position
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)


func _until(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while not done.call() and Time.get_ticks_msec() < deadline:
		await suite.process_frame
