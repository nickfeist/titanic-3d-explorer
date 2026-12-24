extends RefCounted

## Checks and review cameras for the "third_class" content set: the piano, and the story of
## the gates. Positions are metres from this space's own origin.
## It counts the notes that are sounding, so it runs in real time.

const Story := preload("res://tests/m2c/story_markers.gd")
const Piano := preload("res://scripts/interactions/mini_interactions/piano.gd")
const REAL_TIME := true
const LOCATION := "third_class"
const SPACE := "General Room"
const GATES := "third_class_gates"
const AT_PIANO := Vector3(0.3, 0.05, -3.6)
const AT_DOOR := Vector3(-4.6, 0.05, -3.4)
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(-4.3, 0.05, -4.3), 180, -4],
	["gates_marker", Vector3(-4.6, 0.05, -2.6), 8, -4],
	["piano", Vector3(0.3, 0.05, -3.2), -6, -14],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to piano", [Vector3(-4.3, 0.05, -4.3), Vector3(-0.6, 0.05, -4.05), AT_PIANO]],
]

var suite: SceneTree
var main: Node
var piano: MiniInteraction
var lid: Node3D


func check(tests: SceneTree, main_scene: Node, space: Node3D) -> void:
	suite = tests
	main = main_scene
	await Story.check_story(suite, main, GATES)
	# Visitors arrive in front of the door, in the way of the story's camera.
	main.player.global_position = space.to_global(AT_DOOR)
	await suite._physics(4)
	await Story.check_marker(suite, main, space, GATES + "_marker", LOCATION, AT_DOOR, ROUTES, GATES)
	_check_gates_text()

	piano = main._find_interaction("piano")
	lid = space.find_child("PianoLid", true, false)
	suite._assert(piano != null and lid != null and piano._lid == lid, "The piano is here and holds its lid")
	_check_tune()
	_check_keyboard_fits(space)
	suite.root.get_node("GameState").set_setting("reduced_motion", false, false)
	await _check_by_keyboard()
	await _check_by_mouse()
	await _check_lid()
	await _check_tune_and_demo()
	await _check_text_sizes()
	await _close_at_every_stage()
	suite.root.get_node("GameState").set_setting("reduced_motion", true, false)
	await _open()
	piano.toggle_lid()
	suite._assert(is_equal_approx(lid.rotation.x, Piano.LID_SHUT), "Piano: with reduced motion the lid shuts at once")
	await _tap(KEY_ESCAPE)
	await _check_closed("with the lid shut")


## The three things the brief asks this story to give.
func _check_gates_text() -> void:
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact(GATES)
	suite._assert(fact["evidence"] == "disputed" and fact["body"].contains("\"There appears to have been no truth in these suggestions.\"")
		and fact["body"].contains("Buckley") and fact["body"].contains("Abelseth") and fact["body"].contains("does not show which gates were shut"),
		"The gates story gives the finding, the other testimony and what is not known")


# --- The tune and the model ---

func _check_tune() -> void:
	var beats := 0.0
	var fits := true
	for step: Array in Piano.TUNE:
		beats += step[2]
		fits = fits and step[0] < Piano.SOUNDS.size() and step[1] < step[0] or step[0] == -1
	suite._assert(fits and is_equal_approx(beats, 32.0), "The tune is eight full bars inside the octave")


## Each lit slip must lie on its own key of the model, above it and inside the keyboard.
func _check_keyboard_fits(space: Node3D) -> void:
	var keys := space.find_child("PianoKeys", true, false) as MeshInstance3D
	var faces := keys.mesh.get_faces()
	var wrong := []
	for note in Piano.SOUNDS.size():
		var slip: MeshInstance3D = piano._markers[note]
		var at := keys.to_local(slip.global_position)
		var top := -INF
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(at + Vector3.UP * 0.1, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
			if hit != null:
				top = maxf(top, hit.y)
		if absf(at.y - top) > 0.002:
			wrong.append([note, at.y - top])
	suite._assert(wrong.is_empty() and piano.global_position.distance_to(keys.global_position) < 0.002, "Every lit slip lies on a key of the model %s" % [wrong])


# --- Playing ---

func _check_by_keyboard() -> void:
	await _open()
	var overlay: Control = main._overlays[piano]
	suite._assert(piano.is_active and overlay.visible and _focus() == overlay._keys[0] and _sounding().is_empty(), "Piano: E starts it, silent, with the keyboard on middle C")
	for code: int in Piano.KEYS:
		_key(code, true)
		await suite.process_frame
	var notes := _sounding()
	suite._assert(notes.size() == 13 and range(13).all(func(n: int) -> bool: return piano.is_held(n) and piano._markers[n].visible), "Piano: 13 letters play 13 notes, all ringing together (%d)" % notes.size())
	for code: int in Piano.KEYS:
		_key(code, false)
	await suite.process_frame
	suite._assert(piano._held.is_empty() and _sounding().size() == 13 and not piano._markers.any(func(m: Node3D) -> bool: return m.visible), "Piano: the keys rise and the notes ring on")
	await _tap(KEY_ESCAPE)
	await _check_closed("with 13 notes ringing")

	await _open()
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	_key(KEY_ENTER, true)
	await suite.process_frame
	suite._assert(piano.is_held(2) and overlay._keys[2].text.begins_with("● D") and piano.status == "Playing: D", "Piano: arrows and Enter play D, named in words")
	_key(KEY_ENTER, false)
	await suite.process_frame
	suite._assert(not piano.is_held(2), "Piano: letting go of Enter raises the key")
	var reached := []
	for i in 7:
		reached.append(_focus().text.get_slice("\n", 0))
		await _tap(KEY_TAB)
	suite._assert(reached == ["D", "Hear a tune [P]", "Shut the lid [L]", "Replay", "Watch demonstration", "Read more", "Step back [Esc]"], "Piano: Tab leaves the octave and reaches every button %s" % [reached])
	_key(KEY_A, true)
	_key(KEY_D, true)
	await suite.process_frame
	suite._assert(piano.status == "Playing: C E", "Piano: a chord is named in words")
	main.input_router._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	suite._assert(piano._held.is_empty(), "Piano: losing the window lets go of the keys")
	_key(KEY_A, false)
	_key(KEY_D, false)
	await _tap(KEY_ESCAPE)
	await _check_closed("after a chord")


func _check_by_mouse() -> void:
	await _open()
	# The camera takes a moment to reach the keys.
	await suite.create_timer(0.6).timeout
	var overlay: Control = main._overlays[piano]
	var camera := main.get_viewport().get_camera_3d() as Camera3D
	var missed := []
	for note in Piano.SOUNDS.size():
		var at: Vector2 = camera.unproject_position(piano._markers[note].global_position)
		_mouse(at, true)
		await suite.process_frame
		if not piano.is_held(note) or piano._held.size() != 1 or overlay.get_global_rect().has_point(at):
			missed.append(note)
		_mouse(at, false)
		await suite.process_frame
	suite._assert(missed.is_empty() and piano._held.is_empty(), "Piano: a click on each key of the model plays it %s" % [missed])
	missed.clear()
	for note in Piano.SOUNDS.size():
		var button: Button = overlay._keys[note]
		var low := 0.5 if note in Piano.BLACK else 0.85
		var at := button.get_global_rect().position + button.size * Vector2(0.5, low)
		_mouse(at, true)
		await suite.process_frame
		if not piano.is_held(note) or piano._held.size() != 1:
			missed.append(note)
		_mouse(at, false)
		await suite.process_frame
	suite._assert(missed.is_empty() and piano._held.is_empty(), "Piano: a click on each screen key plays it %s" % [missed])
	await _click(overlay._lid_button)
	suite._assert(not piano.lid_open, "Piano: a click shuts the lid")
	await _click(overlay._lid_button)
	await _click(overlay._tune_button)
	suite._assert(piano.lid_open and piano.tune_playing, "Piano: clicks open the lid and start the tune")
	await _click(PanelFocus.buttons_named(overlay, "Step back [Esc]")[0])
	await _check_closed("by a click during the tune")


func _check_lid() -> void:
	await _open()
	var overlay: Control = main._overlays[piano]
	await _tap(KEY_L)
	await suite.create_timer(0.7).timeout
	suite._assert(is_equal_approx(lid.rotation.x, Piano.LID_SHUT) and overlay._keys.all(func(k: Button) -> bool: return k.disabled) and piano.status == "The lid is shut", "Piano: L shuts the lid over the keys")
	await _tap(KEY_G)
	suite._assert(piano._held.is_empty() and _sounding().is_empty(), "Piano: nothing plays under the lid")
	await _tap(KEY_L)
	await _tap(KEY_L)
	piano.toggle_tune()
	await suite.create_timer(0.9).timeout
	suite._assert(piano.lid_open and is_zero_approx(lid.rotation.x) and piano.tune_playing and not _sounding().is_empty(), "Piano: asking for the tune opens the lid first")
	await _tap(KEY_P)
	suite._assert(not piano.tune_playing and _sounding().is_empty() and piano._held.is_empty(), "Piano: P stops the tune")
	await _tap(KEY_L)
	piano.replay()
	suite._assert(piano.lid_open and is_zero_approx(lid.rotation.x), "Piano: Replay opens the lid again")
	await _tap(KEY_ESCAPE)
	await _check_closed("after the lid")


func _check_tune_and_demo() -> void:
	await _open()
	var struck := []
	var listen := func() -> void:
		var top: int = piano._held.get("tune 0", -1)
		if top >= 0 and (struck.is_empty() or struck[-1] != top):
			struck.append(top)
	piano.piano_changed.connect(listen)
	piano.play_captioned_demo()
	await suite.create_timer(1.0).timeout
	suite._assert(is_equal_approx(lid.rotation.x, Piano.LID_SHUT), "Piano: the demonstration shuts the lid")
	await suite.create_timer(3.4).timeout
	suite._assert(piano.lid_open and piano.status == "Playing: C E G", "Piano: then opens it and plays a chord")
	await suite._until(func() -> bool: return not piano.demo_running)
	var tune := []
	for step: Array in Piano.TUNE:
		if step[0] >= 0 and (tune.is_empty() or tune[-1] != step[0]):
			tune.append(step[0])
	suite._assert(struck == [0] + tune.slice(1) or struck == [0] + tune, "Piano: then plays the whole tune %s" % [struck])
	suite._assert(piano.is_active and not piano.tune_playing and piano._held.is_empty(), "Piano: the demonstration ends by itself")
	piano.piano_changed.disconnect(listen)
	await _tap(KEY_ESCAPE)
	await _check_closed("after the demonstration")


## At every text size the panel stays on screen and clear of the keys on the model.
func _check_text_sizes() -> void:
	var state: Node = suite.root.get_node("GameState")
	var was: float = state.get_setting("text_scale", 1.0)
	# Without a display the window has another shape, so give it the shape of a real one.
	var window: Vector2i = suite.root.size
	suite.root.size = Vector2i(1920, 1080)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		await _open()
		await suite.create_timer(0.6).timeout
		var overlay: Control = main._overlays[piano]
		var camera := main.get_viewport().get_camera_3d() as Camera3D
		var keys: Vector2 = camera.unproject_position(piano._range_mark.global_position)
		var box := overlay.get_global_rect()
		suite._assert(box.position.y > keys.y and overlay.get_viewport_rect().encloses(box), "Piano: at %d%% text the panel is clear of the keys (%.0f, %.0f)" % [size * 100, box.position.y, keys.y])
		for note in Piano.SOUNDS.size():
			piano.press(note, "test %d" % note)
		await suite.process_frame
		var tight: Array = overlay._keys.filter(func(k: Button) -> bool:
			var font := k.get_theme_font("font")
			var style := k.get_theme_stylebox("normal")
			var need := font.get_multiline_string_size(k.text, HORIZONTAL_ALIGNMENT_CENTER, -1, k.get_theme_font_size("font_size"))
			return need.x + style.get_minimum_size().x > k.size.x or need.y + style.get_minimum_size().y > k.size.y)
		suite._assert(tight.is_empty(), "Piano: at %d%% text every note name fits its key %s" % [size * 100, tight.map(func(k: Button) -> String: return k.text)])
		await _tap(KEY_ESCAPE)
	suite.root.size = window
	state.set_setting("text_scale", was, false)


func _close_at_every_stage() -> void:
	var stages := {
		"in the same frame": func() -> void: pass,
		"with a key held": func() -> void: _key(KEY_A, true),
		"as the lid shuts": func() -> void:
			piano.toggle_lid()
			await suite.create_timer(0.2).timeout,
		"as the tune begins": func() -> void: piano.toggle_tune(),
		"during the tune": func() -> void:
			piano.toggle_tune()
			await suite.create_timer(1.5).timeout,
		"early in the demonstration": func() -> void:
			piano.play_captioned_demo()
			await suite.create_timer(0.2).timeout,
		"late in the demonstration": func() -> void:
			piano.play_captioned_demo()
			await suite.create_timer(3.8).timeout,
	}
	for stage: String in stages:
		main._start_interaction_by_id("piano", main._find_hotspot_by_fact("third_class_piano"))
		await stages[stage].call()
		main._on_exit_interaction()
		_key(KEY_A, false)
		await _check_closed(stage)
	await suite.create_timer(1.6).timeout
	await _check_closed("and waiting")


func _check_closed(how: String) -> void:
	await suite.process_frame
	suite._assert(not piano.is_active and _sounding().is_empty() and piano._held.is_empty() and piano.lid_open and is_zero_approx(lid.rotation.x)
		and not piano._range_mark.visible and not piano._markers.any(func(m: Node3D) -> bool: return m.visible)
		and main._active_interaction == null and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1
		and not main.player.controls_locked, "Piano: closing %s leaves silence, the lid open and one camera" % how)


# --- Tools ---

## Walks up, looks at the marker and presses E.
func _open() -> void:
	var marker: Node3D = main._find_hotspot_by_fact("third_class_piano")
	main.player.global_position = marker.get_parent().to_global(AT_PIANO)
	await suite._physics(4)
	var way: Vector3 = marker.get_approach_position() - main.player.head.global_position
	main.player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)
	await _tap(KEY_E)


func _sounding() -> Array:
	return suite.root.get_node("AudioManager").find_children("*", "AudioStreamPlayer", true, false).filter(
		func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream.resource_path.contains("piano_"))


func _focus() -> Control:
	return main.get_viewport().gui_get_focus_owner()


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


## `at` is in the interface's own units, which the window may scale.
func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = suite.root.get_final_transform() * at
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	Input.parse_input_event(event)


func _click(button: Control) -> void:
	var at := button.get_global_rect().get_center()
	_mouse(at, true)
	await suite.process_frame
	_mouse(at, false)
	await suite.process_frame
	await suite.process_frame


## Photographs the piano in use and the gates story. Called by tests/capture_m3.gd.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	main = main_scene
	suite = tool
	var state: Node = tool.root.get_node("GameState")
	piano = main._find_interaction("piano")
	# The activity's own camera is used only without reduced motion.
	state.set_setting("reduced_motion", false, false)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		main._start_interaction_by_id("piano", main._find_hotspot_by_fact("third_class_piano"))
		await tool.create_timer(0.7).timeout
		for note: int in [0, 4, 7, 10]:
			piano.press(note, "shot %d" % note)
		await tool._settle(24)
		await tool._capture("piano_chord_%d_%s" % [size * 100, time])
		if size == 1.0:
			piano.toggle_lid()
			await tool.create_timer(0.7).timeout
			await tool._capture("piano_lid_shut_%s" % time)
		main._on_exit_interaction()
		main._open_dossier_for_fact(GATES, main._find_hotspot_by_fact(GATES))
		await tool.create_timer(0.7).timeout
		await tool._capture("gates_story_%d_%s" % [size * 100, time])
		main.dossier_panel.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	state.set_setting("reduced_motion", true, false)
