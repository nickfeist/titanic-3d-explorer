extends "res://tests/fixtures/f23_visit.gd"

## Both routes from the first screen to the last stop, with key events only, the sound turned
## down in the menu and the captions on. The activities on the way are used too, and every
## sound that matters has its caption. guidance.gd checks the directions themselves.

const KEYS := {"engine_telegraph": KEY_DOWN, "morse_key": KEY_D, "piano": KEY_A}

var _used: Array[String] = []
var _silent: Array[String] = []


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	state.reset_progress()
	var kept: Dictionary = state.settings.duplicate()
	state.has_completed_welcome = false
	main._show_welcome()
	await suite.process_frame
	await suite.process_frame
	await _tap(KEY_ENTER)
	suite._assert(state.active_route_id == "follow_a_message" and _not_free() == "", "Enter on the first screen starts Follow a Message")
	await _mute()
	await _walk_route("follow_a_message")
	await _tap(KEY_G)
	await _walk_route("three_classes")
	await _tap(KEY_G)
	suite._assert(state.active_route_id == "" and state.get_discovery_count() == 6 and _not_free() == "", "Both routes are finished, and the visitor is free")
	suite._assert(_used.has("engine_telegraph") and _used.has("piano") and _silent.is_empty(), "With the sound off, every sound of %s has a caption on the screen %s" % [_used, _silent])
	state.settings = kept
	state.settings_changed.emit()
	state.reset_progress()


## The volume in the menu, all the way down with the Left arrow. Captions are on from the start.
func _mute() -> void:
	await _tap(KEY_ESCAPE)
	for i in 20:
		if suite.root.gui_get_focus_owner() == main.ship_menu._items["settings"]:
			break
		await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	var menu: Control = main.pause_menu
	suite._assert(menu.visible, "Settings opens from the ship's menu by key")
	var slider: HSlider = menu._master_slider
	await _tap(KEY_E)  # From Looking to Sound.
	for i in 60:
		if suite.root.gui_get_focus_owner() == slider:
			break
		await _tap(KEY_TAB)
	for i in 40:
		if slider.value > slider.min_value:
			await _tap(KEY_LEFT)
	suite._assert(state.get_setting("master_volume") == 0.0 and AudioServer.is_bus_mute(0) or AudioServer.get_bus_volume_db(0) < -60.0, "The sound is turned off in the menu with E, Tab and the Left arrow")
	suite._assert(state.get_setting("captions") and menu._captions_cb.button_pressed, "Captions are on")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	suite._assert(_not_free() == "", "Esc twice goes back to the walk")


func _walk_route(id: String) -> void:
	for stop: Dictionary in db.get_route(id)["stops"]:
		var problem := await _follow(stop["fact_id"], true)
		suite._assert(problem == "" and _not_free() == "", "%s: %s by key %s %s" % [id, stop["fact_id"], problem, _not_free()])
		if problem != "":
			return
	suite._assert(state.active_route_id == id and state.get_current_route_stop().is_empty(), "%s is finished" % id)


## At each stop, uses the activity if there is one, before Esc.
func _close_story(keys: bool) -> void:
	await suite.process_frame
	var activity: MiniInteraction = main._active_interaction
	if activity != null and KEYS.has(activity.interaction_id):
		_used.append(activity.interaction_id)
		var last: String = ""
		captions.clear()
		await _tap(KEYS[activity.interaction_id])
		for i in 150: # Long enough for the Engine Room to reply.
			for key: String in activity._sounds:
				if key != last and captions.is_empty():
					_silent.append(key)
				last = key
			if not captions.is_empty() and not (main.hud._caption_panel.visible and main.hud._caption_label.text in captions):
				_silent.append("“%s” is not on the screen" % captions[-1])
			await suite.process_frame
		if activity._sounds.is_empty():
			_silent.append("%s makes no sound" % activity.interaction_id)
		elif captions.size() < activity._sounds.size():
			_silent.append("%d captions for %s" % [captions.size(), activity._sounds])
	await super(keys)
	if main._active_interaction != null or main.input_router.has_open_panel():
		await _tap(KEY_ESCAPE)
