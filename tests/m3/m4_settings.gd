extends "res://tests/fixtures/f16_follower.gd"

## Settings, the Controls page, changed keys and the controller (synthetic events only).
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_settings

const LOCATION := "boat_deck"
const VIEWS := [["arrival", Vector3(8.1, 18.08, -62.5), 18, -4]]


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	var kept: Dictionary = state.settings.duplicate(true)
	await rooms.travel_to_location("boat_deck", false, true)
	_check_actions()
	_check_keys_saved()
	await _check_controls_page()
	await _check_captions()
	await _check_controller()
	await _check_picture()
	await _check_screen()
	state.settings = kept
	KeyBindings.apply()
	state.settings_changed.emit()
	state.save_state()


func _check_actions() -> void:
	var mine := KeyBindings.actions()
	var missing := InputMap.get_actions().filter(func(a: StringName) -> bool: return not a.begins_with("ui_") and not a.begins_with("spatial") and String(a) not in mine)
	suite._assert(missing.is_empty(), "The Controls page lists every action %s" % [missing])
	var bare := []
	for action: String in mine + ["ui_accept", "ui_cancel", "ui_page_up", "ui_page_down", "ui_up", "ui_down", "ui_left", "ui_right"]:
		var events := InputMap.action_get_events(action)
		if KeyBindings.keys_of(action).is_empty() or not events.any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion):
			bare.append(action)
	suite._assert(bare.is_empty(), "Every action has a key and a controller button or stick %s" % [bare])


func _check_keys_saved() -> void:
	var path := "user://m4_settings_test.json"
	KeyBindings.reset()
	KeyBindings.set_key("interact", KEY_F)
	state.save_state(path)
	KeyBindings.reset()
	state.load_state(path)
	KeyBindings.apply()
	suite._assert(KeyBindings.keys_of("interact") == [KEY_F], "A changed key is saved and loaded")
	suite._assert(InputMap.action_get_events("interact").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton), "And keeps its controller button")
	suite._assert(KeyBindings.holder("toggle_log", KEY_F) == "interact" and KeyBindings.holder("chart_up", KEY_W) == "" and KeyBindings.holder("chart_in", KEY_M) == "toggle_map",
		"A clash is between actions used at the same time")
	KeyBindings.set_key("interact", KEY_ESCAPE)
	KeyBindings.set_key("pause_cancel", KEY_P)
	state.settings["keys"]["pause_cancel"] = KEY_P
	state.settings["keys"]["toggle_map"] = KEY_ESCAPE
	KeyBindings.apply()
	suite._assert(KeyBindings.keys_of("pause_cancel") == [KEY_ESCAPE] and KeyBindings.keys_of("interact") == [KEY_F] and KeyBindings.keys_of("toggle_map") == [KEY_M], "Esc cannot be lost, or given away")
	KeyBindings.reset()
	suite._assert(KeyBindings.keys_of("interact") == [KEY_E] and KeyBindings.keys_of("toggle_orbit") == [KEY_V, KEY_TAB], "Reset brings back the usual keys")
	var old: Dictionary = state.to_save_dict()
	old["settings"] = {"text_scale": 1.15}
	state._apply_loaded_dict(old)
	KeyBindings.apply()
	suite._assert(state.get_setting("text_scale") == 1.15 and KeyBindings.changed().is_empty() and KeyBindings.keys_of("interact") == [KEY_E], "A save from before the Controls page loads")
	state.set_setting("text_scale", 1.0, false)
	for end: String in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + end))


func _check_controls_page() -> void:
	var settings: PanelContainer = main.pause_menu
	var controls: ControlsPage = settings._controls
	main._open_settings()
	await suite._physics(20)
	settings.open_controls()
	await suite._physics(20)
	state.set_setting("text_scale", 1.3, false)
	await suite._physics(30)
	var foot := controls.page.footer.get_global_rect()
	var over := controls.page.content.find_children("*", "Button", true, false).filter(func(b: Control) -> bool: return b.get_global_rect().intersects(foot))
	suite._assert(over.is_empty(), "At the largest text nothing lies on the footer %s" % [over])
	state.set_setting("text_scale", 1.0, false)
	controls.rows["interact"].pressed.emit()
	await _tap(KEY_F)
	suite._assert(KeyBindings.keys_of("interact") == [KEY_F] and controls.listening == "", "The next key pressed is taken")
	controls.rows["interact"].pressed.emit()
	await _tap(KEY_ESCAPE)
	suite._assert(controls.visible and KeyBindings.keys_of("interact") == [KEY_F], "Esc leaves the key as it was, and stays on the page")
	controls.rows["interact"].pressed.emit()
	await _tap(KEY_M)
	suite._assert(controls.page.is_asking() and KeyBindings.keys_of("toggle_map") == [KEY_M], "A key in use brings a question")
	await _tap(KEY_ESCAPE)
	suite._assert(not controls.page.is_asking() and KeyBindings.keys_of("interact") == [KEY_F], "Which can be refused")
	suite._assert(KeyBindings.swap("interact", KEY_M) and KeyBindings.keys_of("interact") == [KEY_M] and KeyBindings.keys_of("toggle_map") == [KEY_F], "Or the two are swapped")
	KeyBindings.reset()
	await _tap(KEY_ESCAPE)
	await suite._physics(20)
	suite._assert(settings.visible and not controls.visible, "Esc goes from Controls back to Settings")
	await _tap(KEY_ESCAPE)
	await suite._physics(20)
	suite._assert(not settings.visible, "And then out")
	while main.input_router.has_open_panel():
		await _tap(KEY_ESCAPE)
		await suite._physics(10)


func _button(index: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = index
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
		await suite.process_frame


func _stick(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	await suite.process_frame


func _check_captions() -> void:
	var cap := KitKey.for_action("interact")
	main.add_child(cap)
	await _tap(KEY_SHIFT)
	var keys := cap._words()
	await _button(JOY_BUTTON_RIGHT_STICK)
	var pad := cap._words()
	await _tap(KEY_SHIFT)
	KeyBindings.set_key("interact", KEY_F)
	suite._assert(keys == "E" and pad == "A" and cap._words() == "F", "Key caps follow the device and the changed key (%s, %s, %s)" % [keys, pad, cap._words()])
	KeyBindings.reset()
	cap.queue_free()


func _check_controller() -> void:
	await _stick(JOY_AXIS_LEFT_Y, -1.0)
	var walk := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	await _stick(JOY_AXIS_LEFT_Y, 0.0)
	await _stick(JOY_AXIS_RIGHT_X, 1.0)
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	await _stick(JOY_AXIS_RIGHT_X, 0.0)
	suite._assert(walk.y < -0.9 and look.x > 0.9, "The left stick walks and the right stick looks")
	var pointing := bool(state.get_setting("guide_path", true))
	guide.to_place("marconi_room")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var switched := bool(state.get_setting("guide_path", true)) != pointing
	await _button(JOY_BUTTON_DPAD_DOWN)
	suite._assert(switched and main.hud.is_recalling(), "The pad switches the path and asks where you are")
	await _button(JOY_BUTTON_DPAD_DOWN)
	state.set_setting("guide_path", pointing, false)
	guide.stop()
	await _button(JOY_BUTTON_START)
	await suite._physics(20)
	var opened: bool = main.input_router.has_open_panel()
	await _button(JOY_BUTTON_B)
	await suite._physics(30)
	suite._assert(opened and not main.input_router.has_open_panel(), "Menu opens the ship's menu and B closes it")
	await _button(JOY_BUTTON_BACK)
	await suite._physics(30)
	var chart: Control = main.input_router.get_top_panel()
	suite._assert(chart != null, "View opens the chart")
	if chart != null:
		var drawing: ChartDrawing = chart._drawing
		var before: float = drawing._to_close
		for i in 4:
			await _stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
			await _stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		await suite._physics(60)
		var nearer: bool = drawing._to_close > before
		var at: Vector2 = drawing._to_middle
		await _stick(JOY_AXIS_RIGHT_X, 1.0)
		await suite._physics(30)
		await _stick(JOY_AXIS_RIGHT_X, 0.0)
		suite._assert(nearer and drawing._to_middle != at, "A trigger brings the chart nearer and the right stick moves it")
		await _button(JOY_BUTTON_B)
		await suite._physics(30)
	await _tap(KEY_SHIFT)


func _check_picture() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var view: Viewport = suite.root
	var level: int = quality.level
	var settings: PanelContainer = main.pause_menu
	var wrong := []
	for wanted in 4:
		settings._on_quality(wanted)
		var now: Dictionary = quality.current()
		if quality.level != wanted or view.msaa_3d != now["msaa"] or not is_equal_approx(view.scaling_3d_scale, now["scale"]) or settings.QUALITY_SAYS[wanted] == "":
			wrong.append(wanted)
	suite._assert(wrong.is_empty(), "Each quality level applies at once %s" % [wrong])
	state.set_setting("resolution", 0.6, false)
	var drawn := view.scaling_3d_scale
	settings._on_quality(level)
	suite._assert(is_equal_approx(drawn, 0.6) and is_equal_approx(view.scaling_3d_scale, quality.current()["scale"]), "The drawing resolution applies, and a new quality sets it afresh")


## Resolution and shape, in a window as large as a 57-inch ultrawide screen.
func _check_screen() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var settings: PanelContainer = main.pause_menu
	var view: Window = suite.root
	var window := view.size
	settings._on_quality(quality.HIGH)
	state.set_setting("output_height", 0, false)
	state.set_setting("screen_shape", "", false)
	var default_upscale := Viewport.SCALING_3D_MODE_METALFX_SPATIAL if quality.has_metalfx() else Viewport.SCALING_3D_MODE_BILINEAR
	suite._assert(view.scaling_3d_scale == 1.0 and view.scaling_3d_mode == default_upscale and view.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND and view.content_scale_size == Vector2i(1920, 1080),
		"At 1080p the whole window is drawn in full with default upscaling")
	view.size = Vector2i(7680, 2160)
	await suite.process_frame
	suite._assert(quality.outputs() == [Vector2i(7680, 2160), Vector2i(6400, 1800), Vector2i(5120, 1440), Vector2i(3840, 1080)] and quality.shapes() == ["16:9", "21:9"],
		"An ultrawide screen offers its own sizes and the shapes that fit in it %s %s" % [quality.outputs(), quality.shapes()])
	suite._assert(is_equal_approx(view.scaling_3d_scale, 0.5) and quality.drawn_size() == Vector2i(3840, 1080),
		"Auto scales a very large screen down to its pixel budget")
	suite._assert(settings._output_opt.options.size() == 5 and settings._shape_opt.options.size() == 3, "The page follows the size of the window, with Auto first")
	settings._output_opt.go_to(1)
	suite._assert(is_equal_approx(view.scaling_3d_scale, 1.0) and quality.drawn_size() == Vector2i(7680, 2160), "Native full size can still be chosen by hand")
	settings._output_opt.go_to(4)
	suite._assert(is_equal_approx(view.scaling_3d_scale, 0.5) and quality.drawn_size() == Vector2i(3840, 1080), "A lower resolution draws fewer pixels")
	state.set_setting("resolution", 0.5, false)
	suite._assert(is_equal_approx(view.scaling_3d_scale, 0.25), "The drawing resolution is a share of it")
	settings._on_quality(quality.HIGH)
	suite._assert(is_equal_approx(view.scaling_3d_scale, 0.5), "A new quality keeps the resolution")
	settings._shape_opt.go_to(1)
	await suite.process_frame
	suite._assert(quality.picture_size() == Vector2i(3840, 2160) and view.get_visible_rect().size.is_equal_approx(Vector2(1920, 1080)) and settings._output_opt.options[4][1] == "1920 × 1080" and quality.drawn_size() == Vector2i(1920, 1080),
		"A 16:9 picture stands in the middle, and its sizes are its own %s" % [settings._output_opt.options])
	settings._shape_opt.go_to(2)
	suite._assert(quality.picture_size() == Vector2i(5120, 2160), "So does a 21:9 one")
	view.size = Vector2i(1920, 1080)
	await suite.process_frame
	suite._assert(is_equal_approx(view.scaling_3d_scale, 1.0) and quality.picture_size() == Vector2i(1920, 1080) and settings._output_opt.selected == 0 and settings._shape_opt.selected == 0,
		"A size and a shape that do not fit a smaller window are left out there")
	state.set_setting("output_height", "tall", false)
	state.set_setting("screen_shape", 7.0, false)
	state.set_setting("upscaling", null, false)
	suite._assert(view.scaling_3d_scale == 1.0 and view.scaling_3d_mode == default_upscale, "Spoilt values in a save do no harm")
	state.set_setting("output_height", 720, false)
	state.set_setting("upscaling", "plain", false)
	suite._assert(view.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR, "Plain upscaling disables MetalFX")
	state.set_setting("upscaling", "metalfx", false)
	suite._assert(view.scaling_3d_mode == default_upscale, "MetalFX is used only where the computer has it")
	view.size = window


func capture(tool: SceneTree, main_: Node, _space: Node3D, time: String) -> void:
	_set_up(tool, main_)
	var settings: PanelContainer = main.pause_menu
	var large := "--large" in OS.get_cmdline_user_args()
	if large:
		tool.root.size = Vector2i(1280, 720)
		state.set_setting("text_scale", 1.3, false)
	var tag := time + ("_130" if large else "_100")
	await rooms.travel_to_location("boat_deck", false, true)
	player.global_position = Vector3(6.0, 17.85, -52.0)
	player.set_look_angles(deg_to_rad(90.0), deg_to_rad(-4.0))
	main.passage.card.dismiss()
	state.settings["hints_seen"] = HintLine.HINTS.map(func(h: Array) -> String: return h[0])
	guide.to_place("marconi_room")
	main.hud._notice.forget()
	main.hud._on_discovery_added("welin_davits_lifeboats")
	await tool._settle(60)
	for i in 600:
		if main.hud._notice.modulate.a >= 1.0:
			break
		await tool.process_frame
	await tool._capture("settings_slip_" + tag)
	for mode: int in [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR2]:
		if time == "day" and not large:
			tool.root.scaling_3d_mode = mode
			tool.root.scaling_3d_scale = 0.6
			await tool._settle(60)
			await tool._capture("settings_scale_%d" % mode)
	tool.root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	tool.root.scaling_3d_scale = 1.0
	guide.stop()
	main.hud._notice.forget()
	main._open_settings()
	settings._tabs.select(3, true)
	await tool._settle(40)
	await tool._capture("settings_page_" + tag)
	settings.open_controls()
	await tool._settle(40)
	await tool._capture("settings_controls_" + tag)
	settings._controls.rows["interact"].grab_focus()
	settings._controls.listening = "interact"
	settings._controls.take(KEY_M)
	await tool._settle(30)
	await tool._capture("settings_clash_" + tag)
	settings._controls.page.step_back()
	var press := InputEventJoypadButton.new()
	press.button_index = JOY_BUTTON_RIGHT_STICK
	press.pressed = true
	Input.parse_input_event(press)
	await tool._settle(30)
	await tool._capture("settings_pad_" + tag)
	var typed := InputEventKey.new()
	typed.physical_keycode = KEY_SHIFT
	typed.pressed = true
	Input.parse_input_event(typed)
	settings.close_menu()
	main.input_router.clear_panels()
	state.set_setting("text_scale", 1.0, false)
