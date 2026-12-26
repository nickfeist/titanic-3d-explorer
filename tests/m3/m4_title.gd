extends RefCounted

## The title screen, the ship's menu, and Esc as one step back from everywhere.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_title

const LOCATION := "boat_deck"
const VIEWS := [["arrival", Vector3(8.1, 18.08, -62.5), 18, -4]]
const ROUTES := []
const KitTest := preload("res://tests/m3/m4_ui_kit.gd")
const SAVE := "user://m4_title_test.json"

var suite: SceneTree
var main: Node
var state: Node
var menu: Control
var kit := KitTest.new()  ## Lends its keys and its list of words.
var title: TitleScreen
var hub: ShipMenu
var rooms: Node
var _cameras: Array[String] = []


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	_meet(suite_, main_)
	var kept: Dictionary = state.settings.duplicate()
	var found: Array = state.discovered_facts.duplicate()
	var window: Vector2i = suite.root.size
	var path: String = state.save_path
	state.save_path = SAVE
	state.set_setting("reduced_motion", false, false)
	state.set_setting("text_scale", 1.0, false)
	suite.process_frame.connect(_watch_cameras)
	var splash: String = ProjectSettings.get_setting("application/boot_splash/image")
	suite._assert(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/boot.tscn" and Boot.PICTURE.resource_path == splash
		and FileAccess.file_exists(splash) and ResourceLoader.exists(Boot.MAIN), "The game starts with a picture of the ship, the same one that the engine shows")
	var listed := FileAccess.get_file_as_string("res://assets/materials/shader_list.tscn")
	var missing := _shader_files("res://assets") + _shader_files("res://scripts")
	missing = missing.filter(func(path: String) -> bool: return path not in listed)
	suite._assert(missing.is_empty(), "Every shader is baked into builds. If not, run tools/shaders/build_shader_list.gd: %s" % [missing])
	suite._assert(not TitleScreen.wanted(main) and not title.is_open, "Tests and tools that load main.tscn never meet the title")
	await _check_opening()
	await _check_new_visitor()
	await _check_saves()
	await _check_title_steps()
	await _check_hub()
	await _check_way_back()
	await _check_title_from_a_room()
	await _check_dissolve()
	await _check_fit()
	await _check_still()
	suite.process_frame.disconnect(_watch_cameras)
	suite._assert(_cameras.is_empty(), "Exactly one camera is active throughout %s" % [_cameras.slice(0, 5)])
	for end: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + end))
	suite.root.size = window
	state.save_path = path
	state.settings = kept
	state.settings_changed.emit()
	state.discovered_facts.assign(found)


func _meet(suite_: SceneTree, main_: Node) -> void:
	suite = suite_
	kit.suite = suite_
	main = main_
	menu = main.pause_menu
	title = main.title_screen
	hub = main.ship_menu
	rooms = main.interior_manager
	state = suite.root.get_node("GameState")


func _press(key: Key) -> void:
	await kit._press(key)


func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


func _wait(seconds: float) -> void:
	await suite.create_timer(seconds).timeout


func _watch_cameras() -> void:
	var active: Camera3D = suite.root.get_camera_3d()
	var expected: Camera3D = main.camera_rig._inspect_cam if title.is_open else main.player.camera
	if main.camera_rig.get_active_camera_count() != 1 or active != expected and main.camera_rig.get_mode_name() == "first_person":
		_cameras.append("%d active, %s" % [main.camera_rig.get_active_camera_count(), active])


func _fresh() -> void:
	main._close_all_panels()
	main._resume_zone = ""
	state.discovered_facts.clear()
	state.active_route_id = ""
	state.active_route_stop = 0
	state.has_completed_welcome = false
	state.last_safe_waypoint = "boat_deck"


func _choose(item: Control) -> void:
	item.grab_focus()
	await _press(KEY_ENTER)


func _is_free() -> bool:
	return not title.is_open and not hub.visible and not menu.visible and not main.input_router.has_open_panel() and not main.player.controls_locked and main.player.camera.current


func _check_opening() -> void:
	_fresh()
	main.open_title(TitleScreen.Step.HOME, true)
	await suite.process_frame
	var sea: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("OceanWind"))
	suite._assert(title._black.visible and title._black.modulate.a == 1.0 and title._lockup.modulate.a == 0.0 and sea < -20.0, "The opening starts in black, before the sea is heard")
	await _wait(2.4)
	var middle: bool = title._black.modulate.a < 0.1 and title._lockup.modulate.a > 0.0 and title._home.modulate.a == 0.0
	await _wait(2.0)
	suite._assert(middle and title._opening < 0.0 and title._home.modulate.a == 1.0 and not title._black.visible, "Then the picture, the title and the menu, within 4.5 seconds")
	suite._assert(_focus() == title._items["begin"] and is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("OceanWind"))), "The menu has the keyboard, and the sea is at its own loudness")
	main.open_title(TitleScreen.Step.HOME, true)
	await _wait(0.3)
	await _press(KEY_ENTER)
	await _wait(0.4)
	suite._assert(title._opening < 0.0 and title.step == TitleScreen.Step.HOME and _focus() == title._items["begin"], "Any key skips the opening, and does nothing else")
	main._close_all_panels()


func _check_new_visitor() -> void:
	_fresh()
	main.open_title()
	suite._assert(not title._items["continue"].visible and title._items["begin"].visible, "A new visitor is offered Begin, not Continue")
	await _choose(title._items["begin"])
	suite._assert(title.step == TitleScreen.Step.BEGIN and _focus().text == "Follow a Message", "Begin gives the welcome and its choices")
	await _press(KEY_ESCAPE)
	suite._assert(title.is_open and title.step == TitleScreen.Step.HOME and _focus() == title._items["begin"], "Esc goes back to the title")
	await _press(KEY_ENTER)
	await _choose(title._items["free"])
	suite._assert(_is_free() and state.has_completed_welcome and state.active_route_id == "", "Explore freely: controls work at once, and the visit is recorded")
	var from: Vector3 = main.player.global_position
	Input.action_press("move_forward")
	await _wait(0.4)
	Input.action_release("move_forward")
	suite._assert(from.distance_to(main.player.global_position) > 0.5, "The first step can be taken while the title is still fading")
	suite._assert(FileAccess.file_exists(SAVE), "And there is a save to continue from")


func _check_saves() -> void:
	for save: Dictionary in [
		{"version": 1, "has_completed_welcome": true, "discovered_facts": ["third_class_piano"], "last_safe_waypoint": "stern"},
		{"version": 0, "facts": ["welin_davits_lifeboats", "third_class_piano"], "last_safe_waypoint": "grand_staircase"},
	]:
		_fresh()
		await rooms.travel_to_location("boat_deck", false, true)
		var file := FileAccess.open(SAVE, FileAccess.WRITE)
		file.store_string(JSON.stringify(save))
		file.close()
		suite._assert(state.load_state(), "Version %d of the save loads" % save["version"])
		var zone: String = save["last_safe_waypoint"]
		main._resume_zone = zone
		main.open_title()
		await suite.process_frame
		var words: String = title._items["continue"].hint
		var place: String = suite.root.get_node("FactDatabase").get_location(zone)["name"]
		suite._assert(_focus() == title._items["continue"] and words.begins_with(place) and words.contains("%d of " % state.get_discovery_count()), "Continue comes first and names the place and the stories: %s" % words)
		state.set_zone("boat_deck")
		state.save_state()
		var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		suite._assert(written["last_safe_waypoint"] == zone, "A save made on the title keeps the visitor's place")
		await _press(KEY_ENTER)
		await suite._until(_is_free)
		suite._assert(state.current_zone_id == zone and _is_free(), "Continue goes to %s" % place)
	await rooms.travel_to_location("boat_deck", false, true)


func _check_title_steps() -> void:
	main.open_title()
	await _choose(title._items["walks"])
	suite._assert(title.step == TitleScreen.Step.WALKS and _focus().text == "Follow a Message" and _focus().note != "", "Guided walks lists each walk with its length")
	await suite.process_frame
	await suite.process_frame
	suite._assert(title._hint.text == _focus().hint and title._hint.text.length() > 60, "The walk in focus is described")
	await _press(KEY_ESCAPE)
	suite._assert(_focus() == title._items["walks"], "Esc: from the walks to the title")
	await _choose(title._items["credits"])
	await _press(KEY_DOWN)
	suite._assert(title._paper.visible and title._credits.scroll_vertical > 0 and _focus() == title._credits_back, "Credits can be read by key")
	await _press(KEY_ESCAPE)
	suite._assert(not title._paper.visible and _focus() == title._items["credits"], "Esc: from the credits to the title")
	await _choose(title._items["settings"])
	suite._assert(menu.visible and title.is_open and _focus() == menu._tabs, "Settings opens over the title")
	for key: Key in [KEY_M, KEY_J]:
		await _press(key)
	suite._assert(not main.deck_map.visible and not main.captains_log.visible, "The map and the Log do not open over the title")
	await _press(KEY_ESCAPE)
	suite._assert(not menu.visible and title._page.visible and _focus() == title._items["settings"], "Esc: from Settings to the title")
	var night: bool = state.is_night
	await _press(KEY_N)
	suite._assert(state.is_night != night, "N changes day and night on the title")
	await _press(KEY_N)
	await _press(KEY_ESCAPE)
	suite._assert(title._page.is_asking() and _focus().text == "Stay", "Esc on the title asks before it quits")
	await _press(KEY_ESCAPE)
	suite._assert(title.is_open and not title._page.is_asking() and _focus() != null, "Esc again stays")
	suite._assert(title.quit_requested.is_connected(main._quit) and hub.quit_requested.is_connected(main._quit), "Quit saves and closes the game")
	await _choose(title._items["walks"])
	await _choose(title._walks.get_node("three_classes"))
	await suite._until(_is_free)
	suite._assert(state.active_route_id == "three_classes" and _is_free(), "A walk chosen on the title starts")
	state.clear_route()


func _check_hub() -> void:
	await _press(KEY_ESCAPE)
	var place: String = suite.root.get_node("FactDatabase").get_location(state.current_zone_id)["name"]
	suite._assert(hub.visible and _focus() == hub._items["resume"] and hub._place.text == place and hub._date.text.begins_with("14 April 1912"), "Esc opens the ship's menu, with the place, the date and the time")
	var seen := {}
	for i in hub._items.size():
		seen[_focus()] = true
		await _press(KEY_DOWN)
	suite._assert(seen.size() == hub._items.size(), "The arrow keys reach every item")
	await _choose(hub._items["resume"])
	suite._assert(_is_free(), "Resume goes back to the walk")
	for way: Array in [["chart", main.deck_map], ["log", main.captains_log], ["settings", menu]]:
		await _press(KEY_ESCAPE)
		await _choose(hub._items[way[0]])
		await suite.process_frame
		suite._assert(way[1].visible and not hub.visible and main.input_router.get_top_panel() == way[1], "The ship's menu opens %s" % way[0])
		await _press(KEY_ESCAPE)
		suite._assert(not way[1].visible and hub.visible and _focus() == hub._items[way[0]], "Esc in %s goes back to the ship's menu, on the same item" % way[0])
		await _press(KEY_ESCAPE)
		suite._assert(_is_free(), "And Esc again to the walk")
	await _press(KEY_ESCAPE)
	await _choose(hub._items["walks"])
	suite._assert(hub._walks.visible and _focus().text == "Follow a Message", "The ship's menu lists the walks")
	await _press(KEY_ESCAPE)
	suite._assert(hub.visible and _focus() == hub._items["walks"], "Esc goes back to the menu")
	await _press(KEY_ENTER)
	await _press(KEY_ENTER)
	suite._assert(_is_free() and state.active_route_id == "follow_a_message", "A walk chosen there starts")
	state.clear_route()
	await _press(KEY_ESCAPE)
	await _choose(hub._items["safe"])
	await suite._until(_is_free)
	suite._assert(_is_free() and state.current_zone_id == state.last_safe_waypoint, "Return to safe spot does so")
	await _press(KEY_ESCAPE)
	await _choose(hub._items["chart"])
	await suite.process_frame
	main.deck_map._start_guiding("place", "stern")
	await suite.process_frame
	suite._assert(_is_free() and main.hud.guide.chosen_id == "stern", "Asking the way on the chart goes straight to the walk")
	main.hud.guide.stop()


## M and J from the deck, and from one page to another. Each Esc undoes one step.
func _check_way_back() -> void:
	for way: Array in [[KEY_M, main.deck_map], [KEY_J, main.captains_log]]:
		await _press(way[0])
		await suite.process_frame
		var opened: bool = way[1].visible
		await _press(KEY_ESCAPE)
		suite._assert(opened and _is_free(), "%s opens its page directly, and Esc closes it" % OS.get_keycode_string(way[0]))
	state.discovered_facts.assign(["welin_davits_lifeboats"])
	await _press(KEY_ESCAPE)
	await _choose(hub._items["log"])
	await suite.process_frame
	await _press_card(main.captains_log)
	var steps := [main.dossier_panel.visible]
	main.dossier_panel.close_dossier()
	await suite.process_frame
	suite._assert(steps[0] and hub.visible, "Closing a story with its button goes back to the ship's menu")
	await _choose(hub._items["log"])
	await suite.process_frame
	await _press_card(main.captains_log)
	await _press(KEY_ESCAPE)
	suite._assert(main.captains_log.visible and not main.dossier_panel.visible, "Esc: from a story to the Log it was opened from")
	await suite.process_frame
	await _press_card(main.captains_log, true)
	suite._assert(main.deck_map.visible, "From the Log to the map")
	await _press(KEY_J)
	await _press(KEY_M)
	await _press(KEY_J)
	var count := 0
	while not _is_free() and count < 8:
		await _press(KEY_ESCAPE)
		await suite.process_frame
		count += 1
	suite._assert(_is_free() and count <= 4, "However the pages were opened, Esc leads back to the walk (%d steps)" % count)
	main.input_router.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await suite.process_frame
	suite._assert(_is_free() and not suite.paused, "Losing the window's focus opens and pauses nothing")


## The first story found in the Log: opens it, or asks where it is on the chart.
func _press_card(log_panel: Control, on_chart := false) -> void:
	var at: int = log_panel._cards.find_custom(func(c: FolioCard) -> bool: return c.found)
	if at >= 0:
		(log_panel._cards[at].chart if on_chart else log_panel._cards[at].mount).pressed.emit()
	await suite.process_frame


func _check_title_from_a_room() -> void:
	await rooms.travel_to_location("marconi_room", false, true)
	var at: Vector3 = main.player.global_position
	await _press(KEY_ESCAPE)
	await _choose(hub._items["title"])
	await suite._until(func() -> bool: return title.is_open)
	suite._assert(title.is_open and main.ship_root.visible and not hub.visible and _focus() == title._items["continue"], "Title screen, from a room, shows the ship")
	suite._assert(title._items["continue"].hint.begins_with("Marconi"), "Continue names the room")
	await _wait(1.0)
	await _press(KEY_ENTER)
	await _press(KEY_ESCAPE)
	await suite._until(_is_free)
	suite._assert(_is_free() and rooms.is_indoors and not main.ship_root.visible and at.distance_to(main.player.global_position) < 0.2, "Continue returns to the same spot in the room, and Esc on the way does no harm")
	await _wait(1.0)
	suite._assert(not title._black.visible and main.hud.modulate.a == 1.0, "The black lifts, and the walking display is back")
	await rooms.travel_to_location("boat_deck", false, true)


func _check_dissolve() -> void:
	main.open_title()
	await _wait(TitleScreen.HOLD - 1.0)
	suite._assert(title.framing == 1 and title._dissolve.visible and title._dissolve_view != null, "One view dissolves into the next")
	await _wait(TitleScreen.CROSS)
	suite._assert(not title._dissolve.visible and title._dissolve_view == null, "The second picture is drawn only while it fades")
	await _choose(title._items["continue"])
	suite._assert(_is_free() and title._dissolve.visible, "On deck the title dissolves into the visitor's view")
	await _wait(TitleScreen.STEP_IN + 0.3)
	suite._assert(not title._dissolve.visible, "And is gone soon after")


## Every word of the title's steps and the ship's menu, at every size of window and text.
func _check_fit() -> void:
	var wrong := []
	var faint := []
	var least := 99.0
	var db: Node = suite.root.get_node("FactDatabase")
	var zone: String = state.current_zone_id
	var names: Array = db.get_all_locations().map(func(l: Dictionary) -> Array: return [str(l["name"]).length(), l["id"]])
	names.sort()
	state.current_zone_id = names[-1][1]
	var waypoint: String = state.last_safe_waypoint
	state.last_safe_waypoint = names[-1][1]
	state.save_to_slot(1, {}) # So that the title has every item it can have.
	state.last_safe_waypoint = waypoint
	var pages := {
		"home": [title._page, func() -> void: title.show_step(TitleScreen.Step.HOME)],
		"begin": [title._page, func() -> void: title.show_step(TitleScreen.Step.BEGIN)],
		"walks": [title._page, func() -> void: title.show_step(TitleScreen.Step.WALKS)],
		"load": [title._page, func() -> void: title.show_step(TitleScreen.Step.LOAD)],
		"ask": [title._page, func() -> void: title.show_step(TitleScreen.Step.HOME); title.step_back()],
		"hub": [hub._page, func() -> void: main._close_all_panels(); main._on_toggle_pause()],
		"hub walks": [hub._page, func() -> void: hub._show_walks()],
		"hub save": [hub._page, func() -> void: hub._show_games("save")],
	}
	for shape: Vector2i in KitTest.SHAPES:
		suite.root.size = shape
		for size: float in KitTest.SCALES:
			state.set_setting("text_scale", size, false)
			main.open_title()
			for id: String in pages:
				pages[id][1].call()
				var page: KitPage = pages[id][0]
				for i in 2:
					await suite.process_frame
				var hint := title._hint if page == title._page else hub._hint
				var longest := ""
				for item: Control in PanelFocus.controls_in(page):
					if item is KitItem and item.hint.length() > longest.length():
						longest = item.hint
					if item is KitItem and item.note != "" and KitType.width(KitType.ITEM, item.text) + item.note_width() + 40.0 > item.size.x:
						wrong.append("no room for the note of %s at %s" % [item.text, size])
				hint.text = longest
				for i in 3:
					await suite.process_frame
				var screen: Rect2 = page.get_viewport_rect()
				var words := kit._words_in(page)
				for label: Array in words:
					label.append(label[1].size.x)
				for label: Label in page.find_children("*", "Label", true, false):
					for word: Array in words:
						if label is KitText and word[1] == label.get_global_rect() and label.get_line_count() == 1:
							word[4] = KitType.width(label.style, label.text)
				for i in words.size():
					var rect: Rect2 = words[i][1]
					var name: String = "%s at %s, %s, %s" % [str(words[i][0]).left(30), size, shape, id]
					if not screen.grow(-24.0).encloses(rect) or words[i][3]:
						wrong.append("cut: " + name)
					for j in i:
						if rect.grow(-2.0).intersects(words[j][1]):
							wrong.append("%s over %s" % [name, str(words[j][0]).left(30)])
					if words[i][2] != null:
						# A label may be wider than its words.
						rect.size.x = minf(rect.size.x, words[i][4])
						var ground: Color = page.hardest_ground(Rect2(rect.position / screen.size, rect.size / screen.size))
						var ratio := Kit.contrast(ground.blend(words[i][2]), ground)
						least = minf(least, ratio)
						if ratio < 4.5:
							faint.append("%s %.2f" % [name, ratio])
			main._close_all_panels()
	suite._assert(wrong.is_empty(), "Title and ship's menu: nothing is cut off or overlaps %s" % [wrong.slice(0, 10)])
	suite._assert(faint.is_empty(), "Title and ship's menu: contrast of 4.5 or more against a white sky (least %.2f) %s" % [least, faint.slice(0, 8)])
	state.current_zone_id = zone
	DirAccess.remove_absolute(ProjectSettings.globalize_path(state.slot_path(1)))
	state.set_setting("text_scale", 1.0, false)
	suite.root.size = KitTest.SHAPES[0]


func _check_still() -> void:
	state.set_setting("reduced_motion", true, false)
	main.open_title()
	await suite.process_frame
	var at: Transform3D = main.camera_rig._inspect_cam.global_transform
	await _wait(1.5)
	suite._assert(at.is_equal_approx(main.camera_rig._inspect_cam.global_transform) and title._page.content.position == Vector2.ZERO, "Reduced motion: the camera stands still, and pages only fade")
	state.set_setting("reduced_motion", false, false)
	await _wait(0.5)
	suite._assert(not at.is_equal_approx(main.camera_rig._inspect_cam.global_transform), "Otherwise it drifts")
	main._close_all_panels()


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	_meet(tool, main_)
	var kept: Dictionary = state.settings.duplicate()
	var found: Array = state.discovered_facts.duplicate()
	tool.root.size = Vector2i(1920, 1080)
	state.set_setting("reduced_motion", false, false)
	state.discovered_facts.assign(["welin_davits_lifeboats", "third_class_piano", "bridge_engine_telegraphs"])
	main._close_all_panels()
	main.open_title()
	for i in TitleScreen.FRAMINGS.size():
		title._end_dissolve()
		title.framing = i
		title._clock = TitleScreen.HOLD * 0.45
		await tool._settle(50)
		await _shoot(tool, "title_%s_%s" % [TitleScreen.FRAMINGS[i]["name"], time])
	title.framing = 0
	title._clock = 1.0
	title.show_step(TitleScreen.Step.WALKS)
	await tool._settle(40)
	await _shoot(tool, "title_walks_" + time)
	title.show_step(TitleScreen.Step.BEGIN)
	await tool._settle(40)
	await _shoot(tool, "title_begin_" + time)
	title.show_step(TitleScreen.Step.CREDITS)
	await tool._settle(40)
	await _shoot(tool, "title_credits_" + time)
	title.show_step(TitleScreen.Step.HOME)
	tool.root.size = Vector2i(2560, 1440)
	await tool._settle(40)
	await _shoot(tool, "title_1440_" + time)
	tool.root.size = Vector2i(1920, 1080)
	title._items["continue"].pressed.emit()
	await _wait(0.5)
	await _shoot(tool, "step_in_" + time)
	await _wait(1.0)
	main._on_toggle_pause()
	await tool._settle(50)
	await _shoot(tool, "hub_" + time)
	hub._show_walks()
	await tool._settle(40)
	await _shoot(tool, "hub_walks_" + time)
	hub.step_back()
	state.set_setting("text_scale", 1.3, false)
	tool.root.size = Vector2i(1280, 720)
	await tool._settle(40)
	await _shoot(tool, "hub_720_large_" + time)
	main.open_title()
	await tool._settle(50)
	await _shoot(tool, "title_720_large_" + time)
	main._close_all_panels()
	tool.root.size = Vector2i(1920, 1080)
	state.set_setting("text_scale", 1.0, false)
	main._open_settings()
	await tool._settle(40)
	await _shoot(tool, "settings_" + time)
	main._close_all_panels()
	state.settings = kept
	state.settings_changed.emit()
	state.discovered_facts.assign(found)
	await tool._settle(20)


func _shoot(tool: SceneTree, label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := tool.root.get_texture().get_image()
	if frame == null or frame.save_jpg(tool.out.path_join("m4_title_%s.jpg" % label), 0.93) != OK:
		tool.failed = true
		push_error("Unable to save " + label)


func _shader_files(folder: String) -> Array:
	var found := []
	for entry in ResourceLoader.list_directory(folder):
		if entry.ends_with("/"):
			found += _shader_files(folder.path_join(entry))
		elif entry.get_extension() == "gdshader":
			found.append(folder.path_join(entry))
	return found
