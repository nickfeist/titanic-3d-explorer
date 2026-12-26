extends RefCounted

## The menu kit, proved on the Settings page.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_ui_kit

const LOCATION := "boat_deck"
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
]
const ROUTES := []

var suite: SceneTree
var main: Node
var state: Node
var menu: Control


const SCALES := [0.9, 1.0, 1.3]
const SHAPES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(1280, 800), Vector2i(1440, 1080), Vector2i(3440, 1440)]


func check(suite_: SceneTree, main_: Node, _space: Node3D) -> void:
	suite = suite_
	main = main_
	menu = main.pause_menu
	state = suite.root.get_node("GameState")
	var kept: Dictionary = state.settings.duplicate()
	var found: Array = state.discovered_facts.duplicate()
	var window: Vector2i = suite.root.size
	state.set_setting("reduced_motion", false, false)
	state.set_setting("text_scale", 1.0, false)
	await _check_keys_and_focus()
	await _check_settings_save()
	await _check_one_step_back()
	await _check_devices()
	await _check_layout()
	await _check_reduced_motion()
	_check_paper()
	suite.root.size = window
	state.settings = kept
	state.settings_changed.emit()
	state.discovered_facts.assign(found)
	state.save_state()


func _check_keys_and_focus() -> void:
	await _press(KEY_ESCAPE)
	suite._assert(main.ship_menu.visible and _focus().text == "Resume" and main.hud.modulate.a < 1.0, "Esc opens the ship's menu on Resume, and the walking display leaves")
	main.ship_menu._items["settings"].grab_focus()
	await _press(KEY_ENTER)
	suite._assert(menu.visible and not main.ship_menu.visible and _focus() == menu._tabs, "Settings opens in its place, on the tabs")
	await _wait(0.4)
	suite._assert(is_zero_approx(main.hud.modulate.a), "Nothing of the walking display shows behind the page")
	var lost := []
	for tab in 4:
		if tab > 0:
			await _press(KEY_E)
		var wanted: Array = PanelFocus.controls_in(menu)
		var seen := {}
		for i in wanted.size():
			if _focus() == null or not menu.is_ancestor_of(_focus()):
				lost.append("Tab, %d" % tab)
				break
			seen[_focus()] = true
			await _press(KEY_TAB)
		if seen.size() != wanted.size():
			lost.append("Tab reached %d of %d on %s" % [seen.size(), wanted.size(), menu.TABS[tab]])
	suite._assert(menu._tabs.current == 3 and lost.is_empty(), "E turns the tabs, and Tab visits everything on each %s" % [lost])

	# Arrow keys alone: from Resume to the tabs, down every row and back up.
	while menu._tabs.current > 0:
		await _press(KEY_Q)
	menu._back.grab_focus()
	await _press(KEY_RIGHT)
	var problems := []
	for tab in 4:
		if _focus() != menu._tabs or menu._tabs.current != tab:
			problems.append("not on tab %d" % tab)
		var rows: Array = menu._groups[tab].get_children().map(func(r: Node) -> Control: return r.control)
		for row: Control in rows:
			await _press(KEY_DOWN)
			if _focus() != row:
				problems.append("down to %s" % row.get_parent().hint)
		await _press(KEY_DOWN)
		if _focus() != rows[-1]:
			problems.append("fell off the end of tab %d" % tab)
		for i in rows.size():
			await _press(KEY_UP)
		await _press(KEY_RIGHT)
	for i in 4:
		await _press(KEY_LEFT)
	suite._assert(problems.is_empty() and _focus() == menu._back, "The arrow keys alone reach every setting and come back to the menu %s" % [problems])

	# Turning the tab from inside a row takes the keyboard along, and every item explains itself.
	menu._invert_cb.grab_focus()
	await _press(KEY_E)
	suite._assert(_focus() == menu._master_slider, "Turning the tab from a setting goes to the first one on the next")
	var silent := []
	for control: Control in PanelFocus.controls_in(menu):
		control.grab_focus()
		await suite.process_frame
		await suite.process_frame
		var hint: String = KitFocusRule.holder(control).get("hint")
		if hint == "" or menu._explained.text != hint:
			silent.append(control)
	suite._assert(silent.is_empty(), "Whatever has the focus is explained in one line %s" % [silent])
	await _press(KEY_ESCAPE)
	suite._assert(not menu.visible and main.ship_menu.visible, "Esc in Settings goes back to the ship's menu")
	await _press(KEY_ESCAPE)
	await _wait(0.4)
	suite._assert(not menu.visible and main.hud.modulate.a == 1.0 and not main.input_router.has_open_panel(), "Esc closes the page and the display returns")


## Each setting is changed with the keyboard, then read back from the file.
func _check_settings_save() -> void:
	var fields := {
		"mouse_sensitivity": [0, menu._sens_slider], "keyboard_look_speed": [0, menu._key_look_slider], "invert_y": [0, menu._invert_cb],
		"master_volume": [1, menu._master_slider], "ambient_volume": [1, menu._ambient_slider], "sfx_volume": [1, menu._sfx_slider], "ui_volume": [1, menu._ui_slider],
		"text_scale": [2, menu._text_opt], "captions": [2, menu._captions_cb], "marker_mode": [2, menu._marker_opt],
		"graphics_quality": [3, menu._quality_opt], "output_height": [3, menu._output_opt], "resolution": [3, menu._res_slider],
		"head_bob": [0, menu._bob_cb], "reduced_motion": [0, menu._reduced_cb],
	}
	suite.root.size = SHAPES[0]  # Large enough to offer lower resolutions.
	_open()
	var wrong := []
	for key: String in fields:
		menu._tabs.select(fields[key][0], true)
		var field: Control = fields[key][1]
		field.grab_focus()
		var was: Variant = state.get_setting(key)
		for press: Key in [KEY_RIGHT, KEY_LEFT]:
			await _press(press)
			if state.get_setting(key) != was:
				break
		var now: Variant = state.get_setting(key)
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(state.save_path))["settings"]
		var same: bool = is_equal_approx(saved[key], now) if now is float or now is int else saved[key] == now
		if now == was or not same:
			wrong.append("%s: %s, then %s, saved %s" % [key, was, now, saved[key]])
		state.set_setting(key, was)
	suite._assert(wrong.is_empty(), "All %d settings change by key and are saved %s" % [fields.size(), wrong])
	state.set_setting("head_bob", true)
	state.set_setting("reduced_motion", true)
	suite._assert(menu._reduced_cb.button_pressed and not menu._bob_cb.button_pressed, "Reduced motion switches the walking motion off on the page too")
	state.set_setting("reduced_motion", false)

	# By mouse: point at a row, click along it.
	menu._tabs.select(0, true)
	await suite.process_frame
	await suite.process_frame
	var row: Control = menu._bob_cb.get_parent()
	var at: Vector2 = row.get_global_rect().position + Vector2(60, 40)
	var before: bool = state.get_setting("head_bob")
	await _point(at)
	suite._assert(_focus() == menu._bob_cb, "Pointing at a setting chooses it")
	await _click(at)
	suite._assert(state.get_setting("head_bob") != before, "A click anywhere on its line works a switch")
	menu._tabs.select(3, true)
	await suite.process_frame
	await suite.process_frame
	var level: int = state.get_setting("graphics_quality")
	await _click(menu._quality_opt.get_global_rect().position + Vector2(14, 30))
	suite._assert(state.get_setting("graphics_quality") == level - 1, "A click on the left arrow steps a choice back")
	state.set_setting("graphics_quality", level)
	await _click(menu._tabs.global_position + menu._tabs.tab_rect(1).get_center())
	suite._assert(menu._tabs.current == 1, "A click opens a tab")
	_close()


func _check_one_step_back() -> void:
	state.discovered_facts.assign(["bridge_engine_telegraphs"])
	_open()
	menu._reset_btn.grab_focus()
	await _press(KEY_ENTER)
	suite._assert(menu._page.is_asking() and _focus() is KitItem and _focus().text == "Keep my Log", "Reset asks first, and starts on the safe answer")
	await _press(KEY_TAB)
	await _press(KEY_TAB)
	suite._assert(menu.is_ancestor_of(_focus()) and _focus().text == "Keep my Log", "Tab stays inside the question")
	await _press(KEY_ESCAPE)
	suite._assert(menu.visible and not menu._page.is_asking() and _focus() == menu._reset_btn and state.discovered_facts.size() == 1, "Esc leaves the question only, and nothing is lost")
	await _press(KEY_ENTER)
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	suite._assert(state.discovered_facts.is_empty() and menu.visible and _focus() == menu._reset_btn, "The second answer empties the Log and returns to the page")
	await _press(KEY_ESCAPE)
	suite._assert(not menu.visible and main.ship_menu.visible, "The next Esc goes back to the ship's menu")
	_open()
	menu._on_reset_pressed()
	main._close_all_panels()
	_open()
	suite._assert(not menu._page.is_asking() and menu._page.content.visible, "A page closed during the question opens afresh")
	_close()


## Part 14 gives the controller its A and B. Until then this test lends them to the actions.
func _check_devices() -> void:
	var lent := {&"ui_accept": JOY_BUTTON_A, &"ui_cancel": JOY_BUTTON_B}
	for action: StringName in lent:
		var button := InputEventJoypadButton.new()
		button.button_index = lent[action]
		button.device = -1
		lent[action] = null if InputMap.action_has_event(action, button) else button
		if lent[action] != null:
			InputMap.action_add_event(action, button)
	_open()
	await suite.process_frame
	await suite.process_frame
	menu._page.footer.show_hints([[["pause_cancel"], "Back"], [["toggle_map"], "Map"]])
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await suite.process_frame
	suite._assert(menu._page.footer.get_children().any(func(p: Node) -> bool: return p.visible) and menu._page.footer.get_children().all(func(p: Node) -> bool: return not p.visible or p.get_child(0).visible), "Controller: a hint with no button for it is left out")
	await _press(KEY_DOWN)
	var keys: Array = _keys_in(menu)
	suite._assert(keys.filter(func(k: KitKey) -> bool: return k.visible).size() >= 5, "Keyboard: the footer and the tabs show keys")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	keys = _keys_in(menu)
	var wrong := keys.filter(func(k: KitKey) -> bool: return k.visible and not k._event is InputEventJoypadButton)
	suite._assert(wrong.is_empty() and keys.any(func(k: KitKey) -> bool: return k.visible and k._words() == "B"), "Controller: the pictures change to its buttons, with B to go back")
	var at := _focus()
	await _pad(JOY_BUTTON_DPAD_UP)
	suite._assert(_focus() != at and menu.is_ancestor_of(_focus()), "Controller: the direction buttons move the focus")
	menu._on_reset_pressed()
	await _pad(JOY_BUTTON_B)
	suite._assert(menu.visible and not menu._page.is_asking(), "Controller: B leaves the question")
	await _pad(JOY_BUTTON_B)
	suite._assert(not menu.visible and main.ship_menu.visible, "Controller: B goes back to the ship's menu")
	for action: StringName in lent:
		if lent[action] != null:
			InputMap.action_erase_event(action, lent[action])
	await _press(KEY_SHIFT)


## Every word on every tab, and in the question: whole, on the screen, clear of the others, and
## at 4.5 to 1 or better against a white sky behind the page.
func _check_layout() -> void:
	var wrong := []
	var faint := []
	var least := 99.0
	_open()
	for shape: Vector2i in SHAPES:
		suite.root.size = shape
		for size: float in SCALES:
			state.set_setting("text_scale", size, false)
			for tab in 5:
				if tab < 4:
					menu._tabs.select(tab, true)
					_longest_hint(tab)
				else:
					menu._on_reset_pressed()
				for i in 4:
					await suite.process_frame
				var screen: Rect2 = menu.get_viewport_rect()
				var words := _words_in(menu._page)
				for i in words.size():
					var rect: Rect2 = words[i][1]
					var name: String = "%s at %s, %s, tab %d" % [words[i][0], size, shape, tab]
					if not screen.grow(-24.0).encloses(rect) or words[i][3]:
						wrong.append("cut: " + name)
					for j in i:
						if rect.grow(-2.0).intersects(words[j][1]):
							wrong.append("%s over %s" % [name, words[j][0]])
					if words[i][2] != null:
						var share := Rect2(rect.position / screen.size, rect.size / screen.size)
						var ground: Color = menu._page.hardest_ground(share)
						var ratio := Kit.contrast(ground.blend(words[i][2]), ground)
						least = minf(least, ratio)
						if ratio < 4.5:
							faint.append("%s %.2f" % [name, ratio])
				if tab == 4:
					menu._page.step_back()
	suite._assert(wrong.is_empty(), "Nothing is cut off or overlaps, at %d sizes of text in %d windows %s" % [SCALES.size(), SHAPES.size(), wrong.slice(0, 8)])
	suite._assert(faint.is_empty(), "Every word has a contrast of 4.5 or more against a white sky (least %.2f) %s" % [least, faint.slice(0, 8)])
	state.set_setting("text_scale", 1.0, false)
	suite.root.size = SHAPES[0]
	_close()


func _longest_hint(tab: int) -> void:
	var hints: Array = menu._groups[tab].get_children().map(func(r: Node) -> String: return r.hint)
	hints.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	menu._explained.text = hints[0]


## [words, rectangle on the screen, colour or null, cut off]
func _words_in(page: KitPage) -> Array:
	var all := []
	for node: Node in page.find_children("*", "", true, false):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		var rect := control.get_global_rect()
		if control is Label and control.text != "":
			var cut: bool = control.get_line_count() > control.get_visible_line_count() or control.size.x + 0.5 < control.get_minimum_size().x
			all.append([control.text, rect, control.get_theme_color("font_color"), cut])
		elif control is KitItem:
			all.append([control.text, rect, control.get_theme_color("font_color"), false])
		elif control is KitAction:
			all.append([control.text, rect, null, false])
		elif control is KitTabs:
			for i in control.names.size():
				var tab: Rect2 = control.tab_rect(i)
				tab.position += rect.position
				all.append([control.names[i], tab, Kit.color(control, "text" if i == control.current else "quiet") * Color(1, 1, 1, 1.0 if i == control.current else 0.86), tab.end.x > rect.end.x + 1.0])
		elif control is KitSwitch:
			var wide: float = KitSwitch.PICTURE.x + 30.0 + KitType.width(KitType.ITEM, "Off")
			all.append(["switch", Rect2(rect.position, Vector2(wide, rect.size.y)), Kit.color(control, "quiet"), wide > rect.size.x])
		elif control is KitChoice:
			var widest: float = control.options.map(func(o: Array) -> float: return KitType.width(KitType.ITEM, o[1])).max()
			all.append(["choice", rect, Kit.color(control, "quiet"), widest + 60.0 > rect.size.x])
		elif control is KitSlider:
			all.append(["slider", rect, null, false])
		elif control is KitKey:
			all.append(["key " + control._words(), rect, Kit.color(control, "text"), false])
	return all


func _check_reduced_motion() -> void:
	state.set_setting("reduced_motion", true, false)
	_open()
	var still := true
	for i in 12:
		await suite.process_frame
		still = still and menu._page.content.position == Vector2.ZERO
	menu._key_look_slider.grab_focus()
	await suite.process_frame
	await suite.process_frame
	var row: KitRow = menu._key_look_slider.get_parent()
	var there: Rect2 = menu._page.rule._now
	suite._assert(still and is_equal_approx(there.position.y, row.get_global_rect().position.y) and row._nudge.content_margin_left == 0.0, "Reduced motion: pages, the brass rule and the words fade where they stand")
	state.set_setting("reduced_motion", false, false)
	menu._sens_slider.grab_focus()
	await suite.process_frame
	await suite.process_frame
	var goal: float = menu._sens_slider.get_parent().get_global_rect().position.y
	var sliding: bool = menu._page.rule._now.position.y > goal + 1.0
	await _wait(0.4)
	suite._assert(sliding and is_equal_approx(menu._page.rule._now.position.y, goal), "Otherwise the rule slides, and arrives in under 0.4 seconds")
	_close()


func _check_paper() -> void:
	var page := KitPage.new(KitPage.Kind.PAPER)
	var ground := page.hardest_ground(Rect2())
	var least: float = ["text", "quiet", "brass"].map(func(role: String) -> float: return Kit.contrast(Kit.ON_PAPER[role], ground)).min()
	suite._assert(least >= 4.5, "Ink on the darkest stain of the paper has a contrast of 4.5 or more (%.2f)" % least)
	page.free()


## Settings, by way of the ship's menu as a visitor would.
func _open() -> void:
	if not main.ship_menu.visible:
		main._on_toggle_pause()
	main._open_settings()


func _close() -> void:
	main._close_all_panels()


func _keys_in(root: Node) -> Array:
	return root.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is KitKey and c.get_parent().is_visible_in_tree())


func _focus() -> Control:
	return suite.root.gui_get_focus_owner()


func _wait(seconds: float) -> void:
	await suite.create_timer(seconds).timeout


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		suite.root.push_input(event)
		await suite.process_frame


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		suite.root.push_input(event)
		await suite.process_frame


func _point(at: Vector2) -> void:
	for i in 2:
		var event := InputEventMouseMotion.new()
		event.position = at + Vector2(i, 0)
		event.global_position = event.position
		event.relative = Vector2(3, 0)
		suite.root.push_input(event, true)
		await suite.process_frame


func _click(at: Vector2) -> void:
	await _point(at)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		suite.root.push_input(event, true)
		await suite.process_frame


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	main = main_
	menu = main.pause_menu
	state = tool.root.get_node("GameState")
	var kept: Dictionary = state.settings.duplicate()
	main.player.set_look_angles(deg_to_rad(18), deg_to_rad(-4))
	tool.root.size = Vector2i(1920, 1080)
	await tool._settle(10)
	menu.open_menu()
	await tool._settle(60)
	await _shoot(tool, "ui_open_" + time)
	menu._key_look_slider.grab_focus()
	await tool._settle(40)
	await _shoot(tool, "ui_slider_" + time)
	for using: int in [KitDevice.MOUSE, KitDevice.PAD, KitDevice.KEYS]:
		KitDevice.watch().using = using
		KitDevice.watch().changed.emit()
		if using != KitDevice.KEYS and time == "day":
			await tool._settle(10)
			await _shoot(tool, "ui_mouse" if using == KitDevice.MOUSE else "ui_controller")
	menu._tabs.select(0)
	menu._bob_cb.grab_focus()
	await tool._settle(40)
	await _shoot(tool, "ui_switch_" + time)
	menu._tabs.select(2)
	menu._marker_opt.grab_focus()
	await tool._settle(40)
	await _shoot(tool, "ui_choice_" + time)
	menu._reset_btn.grab_focus()
	menu._reset_btn.pressed.emit()
	await tool._settle(40)
	await _shoot(tool, "ui_confirm_" + time)
	menu._page.step_back()
	state.set_setting("text_scale", 1.3, false)
	menu._tabs.select(1)
	menu._master_slider.grab_focus()
	tool.root.size = Vector2i(1280, 720)
	await tool._settle(40)
	await _shoot(tool, "ui_720_large_" + time)
	state.set_setting("text_scale", 1.0, false)
	tool.root.size = Vector2i(2560, 1440)
	await tool._settle(40)
	await _shoot(tool, "ui_1440_" + time)
	_close()
	tool.root.size = Vector2i(1920, 1080)
	await _capture_paper(tool, time)
	state.settings = kept
	state.settings_changed.emit()


## A specimen of the paper page: every type style and control, for U2 to U5.
func _capture_paper(tool: SceneTree, time: String) -> void:
	var page := KitPage.new(KitPage.Kind.PAPER)
	main.get_node("UILayer").add_child(page)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 96)
	page.content.add_child(columns)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 20)
	left.add_child(KitText.new("Boat Deck", KitType.LABEL, "brass"))
	left.add_child(KitText.new("The new lifeboats", KitType.DISPLAY))
	left.add_child(KitText.new("The page of paper carries long reading: stories, sources and the Log. The words are set in Libre Caslon Text at twenty-three pixels, in lines of about sixty-six characters, with room between them.", KitType.READING))
	left.add_child(KitRule.new(true))
	left.add_child(KitText.new("A heading inside the page", KitType.HEADING))
	left.add_child(KitText.new("20 boats, 1178 places, 14 April 1912", KitType.NUMERAL, "quiet"))
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tabs := KitTabs.new(["Story", "Sources", "Pictures"])
	right.add_child(tabs)
	var slider := KitSlider.new(0, 1, 0.05, 0.5)
	slider.custom_minimum_size.x = 240
	slider.value = 0.6
	right.add_child(KitRow.new("A scale", "", slider, func(v: float) -> String: return "%d%%" % (v * 100)))
	var closed_switch := KitSwitch.new()
	closed_switch.button_pressed = true
	right.add_child(KitRow.new("A switch", "", closed_switch))
	right.add_child(KitRow.new("A choice", "", KitChoice.new([[0, "First"], [1, "Second"], [2, "Third"]])))
	var list := KitMenu.new()
	list.add("Read the next story", "", func() -> void: pass)
	list.add("Show it on the chart", "", func() -> void: pass)
	right.add_child(list)
	right.add_child(KitAction.new("Go there"))
	columns.add_child(right)
	page.footer.show_hints([[["ui_up", "ui_down"], "Choose"], [["ui_accept"], "Select"], [["pause_cancel"], "Back"]])
	page.open(list.get_child(0))
	await tool._settle(60)
	await _shoot(tool, "ui_paper_" + time)
	page.close()
	page.queue_free()
	await tool._settle(20)


## Saves the picture at its own size. The shared capture would shrink it to 1280 x 720.
func _shoot(tool: SceneTree, label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := tool.root.get_texture().get_image()
	if frame == null or frame.save_jpg(tool.out.path_join("m4_ui_kit_%s.jpg" % label), 0.93) != OK:
		tool.failed = true
		push_error("Unable to save " + label)
