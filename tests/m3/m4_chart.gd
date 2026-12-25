extends RefCounted

## The Chart: the drawing, the side sheet and the way between them.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_chart

const LOCATION := "boat_deck"
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
]
const ROUTES := []

var suite: SceneTree
var main: Node
var state: Node


var chart: Control
var drawing: ChartDrawing
var sheet: ChartSheet
var db: Node

const SCALES := [0.9, 1.0, 1.3]
const SHAPES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(1280, 800), Vector2i(1440, 1080), Vector2i(3440, 1440)]


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	suite = suite_
	main = main_
	chart = main.deck_map
	drawing = chart._drawing
	sheet = chart._sheet
	state = suite.root.get_node("GameState")
	db = suite.root.get_node("FactDatabase")
	var kept: Dictionary = state.settings.duplicate()
	var found: Array = state.discovered_facts.duplicate()
	var window: Vector2i = suite.root.size
	state.set_setting("reduced_motion", false, false)
	state.set_setting("text_scale", 1.0, false)
	state.discovered_facts.assign(["welin_davits_lifeboats"])
	_check_art()
	await _check_places_by_keyboard()
	await _check_steps()
	await _check_actions()
	await _check_view()
	await _check_route()
	await _check_orbit_and_night()
	await _check_layout()
	await _check_reduced_motion()
	suite.root.size = window
	state.settings = kept
	state.settings_changed.emit()
	state.clear_route()
	state.discovered_facts.assign(found)
	state.save_state()
	await main.interior_manager.travel_to_location(LOCATION, false, true)


func _open(zone := "") -> void:
	main._open_map_panel(zone)
	for i in 3:
		await suite.process_frame


## The pictures and the script must agree on what part of the ship they show.
func _check_art() -> void:
	var wrong := []
	for part: Array in [["profile", ChartDrawing.PROFILE], ["plan", ChartDrawing.PLAN]]:
		for size: Array in [["far", 2048], ["mid", 4096], ["near", 8192]]:
			var art: Texture2D = load(ChartDrawing.ART + "%s_%s.png" % [part[0], size[0]])
			var high: float = size[1] * (part[1].y - part[1].x) / (ChartDrawing.LENGTH.y - ChartDrawing.LENGTH.x)
			if art.get_width() != size[1] or absf(art.get_height() - high) > 1.0:
				wrong.append("%s_%s is %s" % [part[0], size[0], art.get_size()])
	suite._assert(wrong.is_empty(), "The drawings have the size and span the chart expects %s" % [wrong])
	# Each cut-open room is drawn where its place is marked.
	var report := FileAccess.get_file_as_string("res://tools/ui/build_chart.py")
	for room: String in chart.ROOMS:
		var at: Vector3 = chart.ROOMS[room]
		var inside: bool = report.contains("%s, %s, %s)" % [_plain(at.x), _plain(at.y), _plain(at.z)]) or report.contains("(%s, %s, %s)" % [_plain(at.x), "%.2f" % at.y, _plain(at.z)])
		suite._assert(inside, "The maker draws %s at %s" % [room, at])


func _plain(value: float) -> String:
	return String.num(value, 2) if String.num(value, 2).contains(".") else "%.1f" % value


func _check_places_by_keyboard() -> void:
	await _press(KEY_M)
	suite._assert(chart.visible and _focus() == drawing and drawing.chosen_zone == "boat_deck" and sheet.plate.text == "Travel Here", "M opens the chart on the place where the visitor stands")
	await _wait(0.4)
	suite._assert(is_zero_approx(main.hud.modulate.a), "Nothing of the walking display shows behind the chart")
	var seen := {drawing.chosen_zone: true}
	var astray := []
	for press: Key in [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_UP]:
		for i in 14 if press in [KEY_LEFT, KEY_RIGHT] else 1:
			var was := drawing.chosen_zone
			var from := drawing._pin_rects[was].get_center() as Vector2
			if press in [KEY_LEFT, KEY_RIGHT] and drawing.neighbour(was, Vector2.LEFT if press == KEY_LEFT else Vector2.RIGHT) == "":
				break
			await _press(press)
			var to := drawing._pin_rects[drawing.chosen_zone].get_center() as Vector2
			seen[drawing.chosen_zone] = true
			var ahead: Vector2 = {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}[press]
			if was == drawing.chosen_zone or (to - from).dot(ahead) <= 0.0 or _focus() != drawing or sheet.zone != drawing.chosen_zone:
				astray.append("%s, %s, %s" % [was, OS.get_keycode_string(press), drawing.chosen_zone])
	suite._assert(seen.size() == db.get_all_locations().size() and astray.is_empty(), "The arrow keys reach all %d places, each in the direction pressed %s" % [seen.size(), astray])
	drawing.choose("bow")
	await _press(KEY_RIGHT)
	suite._assert(_focus() == sheet.plate, "Past the bow, the right arrow goes on to the side sheet")
	await _press(KEY_DOWN)
	suite._assert(_focus() is KitItem and _focus().text == "Guide me", "Down goes through its actions")
	await _press(KEY_LEFT)
	suite._assert(_focus() == drawing and drawing.chosen_zone == "bow", "Left goes back to the drawing, at the same place")
	await _press(KEY_UP)
	suite._assert(_focus() == chart._walks, "Up from the upper row reaches the guided walks")
	await _press(KEY_DOWN)
	suite._assert(_focus() == drawing, "Down comes back")

	# Everything the old map told is still told.
	var missing := []
	for loc: Dictionary in db.get_all_locations():
		drawing.choose(loc["id"])
		var told := _told()
		var counts: Vector2i = state.get_zone_discovery_counts(loc["id"])
		for words: String in [loc["name"], loc["deck"], loc["nearest_landmark"], sheet.decks_line] + (["%d of %d found" % [counts.x, counts.y]] if counts.y > 0 else []):
			if words == "" or not words in told:
				missing.append("%s: %s" % [loc["id"], words])
		sheet._go_to(ChartSheet.Step.WAYS)
		told = _told()
		for way: String in loc["connections"]:
			if not way.replace(" ↔ ", " to ") in told:
				missing.append("%s: %s" % [loc["id"], way])
		chart.step_back()
		if sheet.find_child("Stories", true, false) != null:
			sheet._go_to(ChartSheet.Step.STORIES)
			told = _told()
			for fact: Dictionary in db.get_facts_by_zone(loc["id"]):
				if not Guide.story_name(fact["id"]) in told:
					missing.append("%s: story %s" % [loc["id"], fact["id"]])
			chart.step_back()
	suite._assert(missing.is_empty(), "Each place tells its name, deck, landmark, stories, decks from here and ways in %s" % [missing])
	await _press(KEY_M)
	suite._assert(not chart.visible and not main.input_router.has_open_panel(), "M closes the chart")


func _told() -> Array:
	var told := []
	for node: Node in sheet.find_children("*", "", true, false):
		if node is Label or node is Button:
			told.append(node.text)
			if node is KitItem:
				told.append(node.note)
	return told


func _check_steps() -> void:
	await _press(KEY_ESCAPE)
	main.ship_menu._items["chart"].grab_focus()
	await _press(KEY_ENTER)
	await suite.process_frame
	suite._assert(chart.visible and not main.ship_menu.visible, "The ship's menu opens the chart in its place")
	var lost := []
	for name: String in ["Stories", "Ways in"]:
		(sheet.find_child(name, true, false) as Control).grab_focus()
		await _press(KEY_ENTER)
		if sheet.step == ChartSheet.Step.PLACE or not PanelFocus.is_in(chart):
			lost.append(name)
		await _press(KEY_ESCAPE)
		if not chart.visible or sheet.step != ChartSheet.Step.PLACE or _focus() == null or _focus().name != name:
			lost.append("back from " + name)
	suite._assert(lost.is_empty(), "Esc leaves the stories and the ways in for the place, on the item that led there %s" % [lost])
	chart._walks.grab_focus()
	await _press(KEY_ENTER)
	suite._assert(sheet.step == ChartSheet.Step.WALKS and PanelFocus.is_in(sheet), "Guided walks open on the side sheet")
	var pointer: bool = state.get_setting("guide_pointer", true)
	var switch := sheet.find_child("Pointer while walking", true, false) as KitItem
	switch.grab_focus()
	await _press(KEY_ENTER)
	suite._assert(state.get_setting("guide_pointer", true) != pointer and switch.note == ("Off" if pointer else "On") and _focus() == switch, "The pointer switches, and says so")
	state.set_setting("guide_pointer", pointer)
	await suite.process_frame
	suite._assert(PanelFocus.is_in(chart), "A change of the settings does not lose the keyboard")
	await _press(KEY_ESCAPE)
	suite._assert(chart.visible and sheet.step == ChartSheet.Step.PLACE and PanelFocus.is_in(chart), "Esc leaves the walks")
	await _press(KEY_ESCAPE)
	await suite.process_frame
	suite._assert(not chart.visible and main.ship_menu.visible and _focus().text == "Chart", "The next Esc goes back to the ship's menu")
	await _press(KEY_ESCAPE)
	await _wait(0.4)
	suite._assert(main.hud.modulate.a == 1.0 and not main.input_router.has_open_panel(), "The last one goes back to the deck")


func _check_actions() -> void:
	# From the ship's menu: Guide me goes straight to the walk, with the display back.
	await _press(KEY_ESCAPE)
	main.ship_menu._items["chart"].grab_focus()
	await _press(KEY_ENTER)
	await suite.process_frame
	drawing.choose("stern")
	(sheet.find_child("Guide me", true, false) as Control).grab_focus()
	await _press(KEY_ENTER)
	await _wait(0.4)
	suite._assert(main.hud.guide.chosen_id == "stern" and not main.input_router.has_open_panel() and main.hud.modulate.a == 1.0, "Guide me sets out at once")
	await _open()
	suite._assert(sheet.step == ChartSheet.Step.WAY and drawing.chosen_zone == "stern" and drawing.text == "Walk There" and chart._way.visible, "The chart then opens on the way there")
	await _press(KEY_LEFT)
	drawing.choose("bridge")
	suite._assert(sheet.step == ChartSheet.Step.PLACE and drawing.text == "Travel Here", "Another place shows its own sheet")
	chart._way.grab_focus()
	await _press(KEY_ENTER)
	suite._assert(sheet.step == ChartSheet.Step.WAY and drawing.chosen_zone == "stern", "Directions come back from any place")
	(sheet.find_child("Stop Guiding", true, false) as Control).grab_focus()
	await _press(KEY_ENTER)
	suite._assert(main.hud.guide.goal().is_empty() and not chart.visible, "Stop Guiding does")

	await _open()
	drawing.choose("bridge")
	sheet._go_to(ChartSheet.Step.STORIES)
	await suite.process_frame
	var story := _focus() as KitItem
	await _press(KEY_ENTER)
	suite._assert(story != null and main.hud.guide.chosen_kind == "story" and db.get_fact(main.hud.guide.chosen_id)["zone"] == "bridge", "Choosing a story guides to it")
	main.hud.guide.stop()

	for id: String in db.routes_by_id:
		state.start_route(id)
		await _open()
		chart._walks.grab_focus()
		await _press(KEY_ENTER)
		var leave := PanelFocus.buttons_named(sheet, "Leave “%s”" % db.get_route(id)["title"])
		if not leave.is_empty():
			leave[0].grab_focus()
			await _press(KEY_ENTER)
		suite._assert(leave.size() == 1 and state.active_route_id == "" and not chart.visible, "Leaving the walk %s" % id)

	await _press(KEY_M)
	drawing.choose("bridge")
	await _press(KEY_ENTER)
	await suite._until(func() -> bool: return state.current_zone_id == "bridge" and not main.interior_manager.is_transferring)
	suite._assert(state.current_zone_id == "bridge" and not main.input_router.has_open_panel(), "Enter on the drawing travels to the place chosen")
	await main.interior_manager.travel_to_location(LOCATION, false, true)


func _check_view() -> void:
	await _open()
	for i in 3:
		await _press(KEY_E)
	await _wait(1.2)
	var middle := drawing.size / 2.0
	suite._assert(drawing._close > 4.0 and drawing._pin_rects["boat_deck"].get_center().distance_to(middle) < drawing.size.y * 0.3 and _focus() == drawing, "E comes near the chosen place (%.1f times)" % drawing._close)
	await _press(KEY_DOWN)
	await _wait(1.2)
	suite._assert(drawing.chosen_zone == "boiler_room" and drawing._label_rects.has("boiler_room") and Rect2(Vector2.ZERO, drawing.size).encloses(drawing._label_rects["boiler_room"]), "Close by, the view follows to the next place")
	var was := drawing._middle
	await _hold(KEY_D, 0.3)
	suite._assert(drawing._middle.x > was.x + 5.0, "D moves the view along the ship")
	for i in 6:
		await _press(KEY_Q)
	await _wait(1.2)
	suite._assert(drawing._close == 1.0 and drawing._label_rects.size() == db.get_all_locations().size(), "Q goes back to the whole ship")
	var spot := middle - Vector2(200, 0)
	var at := drawing.global_position + spot
	var under := drawing._to_sheet(spot)
	for i in 8:
		_mouse(at, MOUSE_BUTTON_WHEEL_UP, true)
	await _wait(1.2)
	suite._assert(drawing._close > 2.0 and drawing._to_view(under).distance_to(spot) < 45.0, "The wheel comes nearer where the mouse points")
	was = drawing._middle
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	for i in 5:
		var drag := InputEventMouseMotion.new()
		drag.position = at + Vector2(-20.0 * (i + 1), 0)
		drag.global_position = drag.position
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		suite.root.push_input(drag, true)
	_mouse(at + Vector2(-100, 0), MOUSE_BUTTON_LEFT, false)
	await suite.process_frame
	suite._assert(drawing._middle.x > was.x + 3.0 and drawing.chosen_zone == "boiler_room", "Dragging moves the sheet, and chooses nothing")
	chart.close_map()


## The dotted line runs from the visitor through the points of the way, all on the ship.
func _check_route() -> void:
	var wrong := []
	for loc: Dictionary in db.get_all_locations():
		if loc["id"] == LOCATION:
			continue
		main.hud.guide.to_place(loc["id"])
		await _open()
		var line := drawing.route
		var goal: Vector3 = db.vec3_from_array(loc["ship_position"])
		if line.size() < 2 or line[0].distance_to(drawing.here_at) > 0.1 or line[-1].distance_to(goal) > 32.0 or absf(line[-1].y - goal.y) > 4.0:
			wrong.append("%s: %s" % [loc["id"], [line.size(), line[-1] if line.size() > 0 else null, goal]])
		for point in line:
			if absf(point.x) > 14.5 or absf(point.z) > 134.6:
				wrong.append("%s leaves the ship at %s" % [loc["id"], point])
		chart.close_map()
	main.hud.guide.stop()
	suite._assert(wrong.is_empty(), "The way to every place is drawn, from the visitor to that place %s" % [wrong])
	await _open()
	suite._assert(drawing.route.is_empty() and not chart._way.visible, "With no guiding there is no line")
	chart.close_map()


func _check_orbit_and_night() -> void:
	await main.camera_rig.enter_orbit(true)
	state.set_night(true, false)
	await _press(KEY_M)
	suite._assert(chart.visible and drawing.here_at.distance_to(main.player.global_position) < 0.5, "From orbit at night, the chart still shows where the visitor stands")
	drawing.choose("bridge")
	await _press(KEY_ENTER)
	await suite._until(func() -> bool: return state.current_zone_id == "bridge" and not main.interior_manager.is_transferring)
	suite._assert(state.current_zone_id == "bridge" and main.camera_rig.get_mode_name() == "first_person", "Travelling from orbit lands on foot")
	state.set_night(false, false)
	await main.interior_manager.travel_to_location(LOCATION, false, true)


## Every word of every step, at every size: whole, on the paper, clear of the others and readable.
func _check_layout() -> void:
	var wrong := []
	var faint := []
	var guide: Guide = main.hud.guide
	for shape: Vector2i in SHAPES:
		suite.root.size = shape
		for size: float in SCALES:
			state.set_setting("text_scale", size, false)
			guide.to_story("second_class_library_sunday")
			await _open()
			await _wait(0.4)
			for loc: Dictionary in [{}] + db.get_all_locations():
				var steps: Array = [ChartSheet.Step.WAY]
				if not loc.is_empty():
					drawing.choose(loc["id"])
					steps = [ChartSheet.Step.PLACE, ChartSheet.Step.WAYS]
					if not db.get_facts_by_zone(loc["id"]).is_empty():
						steps.append(ChartSheet.Step.STORIES)
					if loc["id"] == LOCATION:
						steps.append(ChartSheet.Step.WALKS)
				for step: int in steps:
					if sheet.step != step:
						sheet.show_step(step)
					for i in 3:
						await suite.process_frame
					_check_words("%s, step %d, %s at %s" % [loc.get("id", "the way"), step, size, shape], wrong, faint)
			chart.close_map()
			guide.stop()
	suite._assert(wrong.is_empty(), "Nothing is cut off or overlaps, at %d sizes of text in %d windows (%d) %s" % [SCALES.size(), SHAPES.size(), wrong.size(), wrong.slice(0, 8)])
	suite._assert(faint.is_empty(), "Every word has a contrast of 4.5 or more %s" % [faint.slice(0, 8)])
	state.set_setting("text_scale", 1.0, false)
	suite.root.size = SHAPES[0]


func _check_words(where: String, wrong: Array, faint: Array) -> void:
	var paper: Rect2 = chart._page._sheet.get_global_rect().grow(-(KitPage.SHEET_SHADOW + 34.0))
	var scroll: ScrollContainer = sheet._scroll
	var all := []
	for node: Node in chart._page.find_children("*", "", true, false):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		var words := ""
		if control is Label or control is Button:
			words = control.text
		elif control is KitKey:
			words = "key"
		if words == "":
			continue
		var rect := control.get_global_rect()
		var cut := false
		if control is Label:
			cut = control.get_line_count() > control.get_visible_line_count() or control.size.x + 0.5 < control.get_minimum_size().x
			for word: String in words.split(" "):
				cut = cut or KitType.width(control.style, word) > control.size.x + 1.0
		if control is KitItem and control.note != "":
			cut = KitType.width(KitType.ITEM, words) + control.note_width() + 24.0 > control.size.x
		if scroll.is_ancestor_of(control):
			# Text longer than the sheet can be scrolled to, by key as well.
			rect = rect.intersection(scroll.get_global_rect())
			if not rect.has_area():
				continue
		all.append([words, rect, cut])
		if not control is KitAction:
			var tint: Color = control.get_theme_color("font_color") if not control is KitKey else Kit.color(control, "text")
			var ground: Color = chart._page.hardest_ground(Rect2())
			if Kit.contrast(ground.blend(tint), ground) < 4.5:
				faint.append("%s: %s" % [words, where])
	if scroll.size.y < 120.0 and sheet._body.size.y > scroll.size.y + 1.0:
		wrong.append("little room for the text: " + where)
	var shift := drawing.global_position
	for zone: String in drawing._label_rects:
		all.append([ChartDrawing.name_of(zone), Rect2(shift + drawing._label_rects[zone].position, drawing._label_rects[zone].size), false])
	for line: Array in drawing.title_lines():
		all.append([line[0], Rect2(shift + line[2].position, line[2].size), false])
	for i in all.size():
		if not paper.encloses(all[i][1]) or all[i][2]:
			wrong.append("cut: %s: %s %s" % [all[i][0], all[i][1], where])
		for j in i:
			if (all[i][1] as Rect2).grow(-2.0).intersects(all[j][1]):
				wrong.append("%s over %s: %s" % [all[i][0], all[j][0], where])
	for role in ["text", "brass"]:
		for ground: Color in [ChartDrawing.PAPER, ChartDrawing.HULL if role == "text" else ChartDrawing.PAPER]:
			if Kit.contrast(Kit.ON_PAPER[role], ground) < 4.5:
				faint.append("%s on the drawing" % role)
	if Kit.contrast(ChartDrawing.CARMINE, ChartDrawing.PAPER) < 4.5:
		faint.append("the visitor's red")


func _check_reduced_motion() -> void:
	state.set_setting("reduced_motion", true, false)
	await _open()
	await _press(KEY_E)
	var there := not drawing.is_moving() and drawing._close > 1.5
	await _press(KEY_LEFT)
	suite._assert(there and not drawing.is_moving(), "Reduced motion: the chart changes at once and nothing travels")
	chart.close_map()
	state.set_setting("reduced_motion", false, false)
	await _open()
	await _press(KEY_E)
	suite._assert(drawing.is_moving(), "Otherwise it eases")
	chart.close_map()


func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


func _wait(seconds: float) -> void:
	await suite.create_timer(seconds).timeout


func _press(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	await suite.process_frame
	await suite.process_frame


func _hold(code: Key, seconds: float) -> void:
	_key(code, true)
	await _wait(seconds)
	_key(code, false)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _mouse(at: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = at
	event.global_position = at
	suite.root.push_input(event, true)


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	main = main_
	state = tool.root.get_node("GameState")
	chart = main.deck_map
	var guide: Guide = main.hud.guide
	state.discovered_facts.assign(["welin_davits_lifeboats"])
	main.player.set_look_angles(deg_to_rad(-35.0), 0.0)
	main._open_map_panel()
	chart._drawing.grab_focus()
	await _shot(tool, "1_whole_" + time)
	if time == "day":
		for place: String in ["boiler_room", "grand_staircase", "third_class"]:
			chart._drawing.choose(place)
			chart._drawing.go_near(place, 4.6 if place != "third_class" else 3.0)
			await _shot(tool, "2_%s_%s" % [place, time])
		chart._sheet._go_to(ChartSheet.Step.WAYS)
		await _shot(tool, "3_ways_" + time)
		chart._drawing.choose("boat_deck")
		chart._drawing.show_whole()
		chart._sheet._go_to(ChartSheet.Step.STORIES)
		await _shot(tool, "3_stories_" + time)
		chart.step_back()
		chart._sheet._go_to(ChartSheet.Step.WALKS)
		await _shot(tool, "4_walks_" + time)
		chart.close_map()
		guide.to_story("second_class_library_sunday")
		main._open_map_panel()
		await _shot(tool, "5_guiding_" + time)
		chart.close_map()
		guide.stop()
		var window: Vector2i = tool.root.size
		state.set_setting("text_scale", 1.3, false)
		for shape: Array in [["1280", Vector2i(1280, 720)], ["2560", Vector2i(2560, 1440)]]:
			tool.root.size = shape[1]
			await tool._settle(6)
			main._open_map_panel()
			chart._drawing.choose("second_class")
			await _shot(tool, "6_%s_%s" % [shape[0], time])
			if shape[0] == "2560":
				# At its own size, to judge how sharp the lines are.
				await _full(tool, "7_full_whole")
				chart._drawing.choose("marconi_room")
				chart._drawing.go_near("marconi_room", ChartDrawing.CLOSEST)
				await _full(tool, "7_full_near")
			state.set_setting("text_scale", 1.0, false)
			chart.close_map()
		tool.root.size = window
	chart.close_map()
	state.discovered_facts.clear()


func _full(tool: SceneTree, name: String) -> void:
	await tool._settle(60)
	await RenderingServer.frame_post_draw
	tool.root.get_texture().get_image().save_jpg(tool.out.path_join("chart_%s.jpg" % name), 0.92)


func _shot(tool: SceneTree, name: String) -> void:
	await tool._settle(60)
	await tool._capture("m4_chart_" + name)
