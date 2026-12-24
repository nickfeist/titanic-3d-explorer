extends RefCounted

## Checks and review cameras for the "cafe_parisien" content set: three menus read on screen,
## and their story. Positions are metres from this space's own origin.

const Story := preload("res://tests/m2c/story_markers.gd")
const Menu := preload("res://scripts/interactions/mini_interactions/period_menu.gd")
const LOCATION := "cafe_parisien"
const MENUS := "cafe_parisien_menus"
const AT_TABLE := Vector3(0.0, 0.05, -3.9)
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(0, 0.05, -11.4), 180, -4],
	["menus_table", Vector3(0.0, 0.05, -4.0), -100, -26],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to the menus", [Vector3(0, 0.05, -11.4), Vector3(-0.2, 0.05, -7.0), AT_TABLE]],
]

var suite: SceneTree
var main: Node
var menu: MiniInteraction
var overlay: Control


func check(tests: SceneTree, main_scene: Node, space: Node3D) -> void:
	suite = tests
	main = main_scene
	await Story.check_story(suite, main, MENUS)
	await Story.check_marker(suite, main, space, MENUS + "_marker", LOCATION, AT_TABLE, ROUTES, MENUS)
	menu = main._find_interaction("period_menu")
	suite._assert(menu != null, "The menus are on their table")
	_check_words()
	await _check_by_keyboard()
	await _check_by_mouse()
	await _check_demo()
	await _check_text_sizes()
	await _close_at_every_stage()


## Every card states its date, class, meal and room, and nothing gives it to the café.
func _check_words() -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	var complete := true
	for id: String in Menu.CARDS:
		var card: Dictionary = Menu.CARDS[id]
		complete = complete and Menu.transcript_of(id).contains("April 14, 1912.") and card["class"] != "" and card["meal"] != "" and card["room"].contains("dining saloon")
		complete = complete and card["sources"].all(func(s: String) -> bool: return not db.get_source(s).is_empty() and s in db.get_fact(MENUS)["source_ids"])
	suite._assert(complete and Menu.CARDS.size() == 3, "Each menu has its date, class, meal, dining room and sources")
	# The comparison must hold every dish of its three meals once, in the cards' own words.
	var wrong := []
	for column in 3:
		var id: String = ["first", "second", "third"][column]
		var dishes := []
		var counts := id != "third"
		for line: Array in Menu.CARDS[id]["lines"]:
			if line[0] == "head" and id == "third":
				counts = line[1] == "DINNER."
			elif counts and line[0] in ["row", "fine"]:
				dishes.append_array(line.slice(1))
		var compared := []
		for row: Array in Menu.COMPARE:
			compared.append_array(row[column + 1])
		dishes.sort()
		compared.sort()
		if dishes != compared:
			wrong.append([id, dishes, compared])
	suite._assert(wrong.is_empty(), "The comparison holds every dish once, as printed %s" % [wrong])
	var fact: Dictionary = db.get_fact(MENUS)
	suite._assert(fact["summary"].contains("not this café's") and fact["archival_caption"].contains("not the café's") and Menu.CAFE[1][1].contains("not found a menu"), "The story and pages say that these are not the café's menus")


func _check_by_keyboard() -> void:
	await _open()
	overlay = main._overlays[menu]
	suite._assert(menu.is_active and overlay.visible and _focus() == overlay._next and menu.page == 0, "Menus: E opens the first page, with the keyboard on Next")
	var seen := []
	for i in Menu.PAGES.size():
		seen.append(Menu.PAGES[menu.page])
		var text := _page_text()
		if Menu.CARDS.has(Menu.PAGES[menu.page]):
			var card: Dictionary = menu.card()
			var said: bool = card["lines"].all(func(line: Array) -> bool: return line.slice(1).all(func(t: String) -> bool: return t in text))
			var beside := "\n".join(_texts(overlay._facts))
			suite._assert(said and text.contains("MODERN COPY") and text.contains("NOT FROM THIS CAFÉ") and beside.contains(card["class"]) and beside.contains(card["meal"]) and beside.contains(card["room"]) and beside.contains("14 April 1912"),
				"Menus: the %s page shows every line as text, and what it is" % Menu.PAGES[menu.page])
		else:
			suite._assert(text.contains("café") and not overlay._toggle.visible, "Menus: the %s page is text, and names the café" % Menu.PAGES[menu.page])
		await _tap(KEY_RIGHT)
	suite._assert(seen == Menu.PAGES and menu.page == Menu.PAGES.size() - 1 and _focus() != null and _focus().is_visible_in_tree() and not _focus().disabled, "Menus: the right arrow turns every page and stops at the last %s" % [seen])
	for i in 4:
		await _tap(KEY_LEFT)
	suite._assert(menu.page == 1, "Menus: the left arrow turns back")

	overlay._tabs[1].grab_focus()
	await _tap(KEY_RIGHT)
	suite._assert(_focus() == overlay._tabs[2], "Menus: the keyboard follows from one page's name to the next")
	await _tap(KEY_LEFT)

	# Every line can be reached and enlarged, in the card's own order.
	overlay._tabs[1].grab_focus()
	var printed := []
	for line: Array in menu.card()["lines"]:
		if line[0] in ["row", "fine"]:
			printed.append_array(line.slice(1))
	var reached := []
	var hidden := []
	for i in printed.size():
		await _tap(KEY_DOWN)
		await suite.process_frame
		reached.append(overlay._large.text)
		if not overlay._scroll.get_global_rect().grow(2).encloses(_focus().get_global_rect()):
			hidden.append(_focus().text)
	suite._assert(reached == printed and hidden.is_empty(), "Menus: the down arrow enlarges all %d lines in order, each in view %s" % [printed.size(), hidden])
	await _tap(KEY_TAB)
	suite._assert(_focus() == overlay._toggle, "Menus: Tab leaves the card")
	await _tap(KEY_T)
	suite._assert(menu.transcript and "\n".join(_texts(overlay._page_box)).contains(Menu.transcript_of("first")), "Menus: T shows the plain transcript")
	overlay._scroll.scroll_vertical = 0
	await _tap(KEY_PAGEDOWN)
	suite._assert(overlay._scroll.scroll_vertical > 100, "Menus: Page Down scrolls it")
	await _tap(KEY_RIGHT)
	suite._assert(menu.page == 2 and menu.transcript, "Menus: the transcript stays on for the next card")
	await _tap(KEY_ESCAPE)
	await _check_closed("by Esc")


func _check_by_mouse() -> void:
	await _open()
	var missed := []
	for i in [3, 0, 5, 1]:
		await _click(overlay._tabs[i])
		if menu.page != i:
			missed.append(i)
	suite._assert(missed.is_empty(), "Menus: a click on a page's name opens it %s" % [missed])
	await _click(overlay._items[1])
	suite._assert(menu.item == "Cockie Leekie" and overlay._large.text == "Cockie Leekie", "Menus: a click enlarges a dish")
	await _click(overlay._toggle)
	suite._assert(menu.transcript, "Menus: a click shows the transcript")
	await _click(overlay._toggle)
	await _click(overlay._next)
	suite._assert(not menu.transcript and menu.page == 2, "Menus: clicks bring the page back and turn it")
	await _click(PanelFocus.buttons_named(overlay, "Step back [Esc]")[0])
	await _check_closed("by a click")


func _check_demo() -> void:
	await _open()
	menu.play_captioned_demo()
	var seen := {}
	var watch := func() -> void: seen[[menu.page, menu.transcript, menu.item != ""]] = true
	menu.menu_changed.connect(watch)
	await suite._until(func() -> bool: return not menu.demo_running)
	menu.menu_changed.disconnect(watch)
	suite._assert(range(1, 6).all(func(i: int) -> bool: return seen.has([i, false, false])) and seen.has([1, false, true]) and seen.has([1, true, false]), "Menus: the demonstration shows every page, an enlarged dish and the transcript")
	menu.play_captioned_demo()
	await suite.create_timer(3.5).timeout
	await _tap(KEY_RIGHT)
	var there: int = menu.page
	await suite.create_timer(6.0).timeout
	suite._assert(not menu.demo_running and there == 2 and menu.page == 2, "Menus: a key press takes over from the demonstration")
	await _tap(KEY_ESCAPE)
	await _check_closed("after the demonstration")


## At every text size the panel stays on screen, keeps its size, and cuts nothing off sideways.
func _check_text_sizes() -> void:
	var state: Node = suite.root.get_node("GameState")
	var was: float = state.get_setting("text_scale", 1.0)
	var window: Vector2i = suite.root.size
	suite.root.size = Vector2i(1920, 1080)
	for size: float in [0.9, 1.0, 1.15, 1.3]:
		state.set_setting("text_scale", size, false)
		await _open()
		var problems := []
		for i in Menu.PAGES.size():
			menu.open_page(i)
			for plain: bool in ([false, true] if Menu.CARDS.has(Menu.PAGES[i]) else [false]):
				if menu.transcript != plain:
					menu.toggle_transcript()
				if menu.card() != {} and not plain:
					# The longest line of all, enlarged.
					menu.enlarge(menu.card()["lines"][-1][1])
				await suite.process_frame
				await suite.process_frame
				var box: Rect2 = overlay.get_global_rect()
				if not overlay.get_viewport_rect().encloses(box) or box.end.y > 1010 or box.size.x > 1242:
					problems.append(["panel", i, plain, box])
				var page: Rect2 = overlay._scroll.get_global_rect()
				for part: Control in overlay._page_box.find_children("*", "Control", true, false):
					var r := part.get_global_rect()
					if r.position.x < page.position.x - 1 or r.end.x > page.end.x + 1:
						problems.append(["page", i, part.get("text")])
			if menu.transcript:
				menu.toggle_transcript()
		suite._assert(problems.is_empty(), "Menus: at %d%% text every page fits %s" % [size * 100, problems])
		await _tap(KEY_ESCAPE)
	suite.root.size = window
	state.set_setting("text_scale", was, false)


func _close_at_every_stage() -> void:
	suite.root.get_node("GameState").set_setting("reduced_motion", false, false)
	var stages := {
		"in the same frame": func() -> void: pass,
		"as the folder opens": func() -> void: await suite.create_timer(0.2).timeout,
		"with a dish enlarged": func() -> void:
			menu.open_page(1)
			menu.enlarge("Pastry"),
		"in the transcript": func() -> void:
			menu.open_page(3)
			menu.toggle_transcript(),
		"during the demonstration": func() -> void:
			menu.play_captioned_demo()
			await suite.create_timer(4.0).timeout,
	}
	for stage: String in stages:
		main._start_interaction_by_id("period_menu", main._find_hotspot_by_fact(MENUS))
		await stages[stage].call()
		main._on_exit_interaction()
		await _check_closed(stage)
	await suite.create_timer(6.0).timeout
	await _check_closed("and waiting")
	suite.root.get_node("GameState").set_setting("reduced_motion", true, false)


func _check_closed(how: String) -> void:
	await suite.process_frame
	suite._assert(not menu.is_active and not overlay.visible and menu.page == 0 and menu.item == "" and not menu.transcript and is_zero_approx(menu._cover.rotation.x)
		and main._active_interaction == null and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1
		and not main.player.controls_locked, "Menus: closing %s leaves the folder shut and one camera" % how)


# --- Tools ---

## Walks up, looks at the marker and presses E.
func _open() -> void:
	var marker: Node3D = main._find_hotspot_by_fact(MENUS)
	main.player.global_position = marker.get_parent().to_global(AT_TABLE)
	await suite._physics(4)
	var way: Vector3 = marker.get_approach_position() - main.player.head.global_position
	main.player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)
	await _tap(KEY_E)


func _texts(root: Node) -> Array:
	return root.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c is Label or c is Button).map(func(c: Control) -> String: return c.text)


func _page_text() -> String:
	return "\n".join(_texts(overlay._page_box))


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


## Positions are in the interface's own units, which the window may scale.
func _click(button: Control) -> void:
	await suite.process_frame
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = suite.root.get_final_transform() * button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


## Photographs the pages and the story. Called by tests/capture_m3.gd.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	main = main_scene
	suite = tool
	var state: Node = tool.root.get_node("GameState")
	menu = main._find_interaction("period_menu")
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		main._start_interaction_by_id("period_menu", main._find_hotspot_by_fact(MENUS))
		overlay = main._overlays[menu]
		# By night the pages look the same, so one is enough.
		for i in (range(Menu.PAGES.size()) if time == "day" else [1]):
			menu.open_page(i)
			await tool._settle(2)
			if menu.card() != {}:
				overlay._items[-1 if menu.page == 3 else 1].grab_focus()
			await tool._settle(12)
			await tool._capture("menus_%s_%d_%s" % [Menu.PAGES[i], size * 100, time])
		if time == "day":
			menu.open_page(3)
			menu.toggle_transcript()
			await tool._settle(12)
			await tool._capture("menus_transcript_%d_%s" % [size * 100, time])
		main._on_exit_interaction()
		main._open_dossier_for_fact(MENUS, main._find_hotspot_by_fact(MENUS))
		await tool.create_timer(0.7).timeout
		await tool._capture("menus_story_%d_%s" % [size * 100, time])
		main.dossier_panel.close_dossier()
	state.set_setting("text_scale", 1.0, false)
