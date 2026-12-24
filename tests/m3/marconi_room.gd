extends RefCounted

## Checks and review cameras for the "marconi_room" content set: the Morse key, and the
## stories of the distress calls and the ice messages. Positions are metres from this space's
## own origin. What is heard is checked in marconi_room_sound.gd.

const Story := preload("res://tests/m2c/story_markers.gd")
const Morse := preload("res://scripts/interactions/mini_interactions/morse_key.gd")
const LOCATION := "marconi_room"
const CALLS := "marconi_distress_calls"
const ICE := "marconi_ice_warnings"
const AT_DESK := Vector3(0.1, 0.05, -0.35)
## Written out again here, so that a slip in the activity's own table is found.
const LETTERS := "A.- B-... C-.-. D-.. E. F..-. G--. H.... I.. J.--- K-.- L.-.. M-- N-. O--- P.--. Q--.- R.-. S... T- U..- V...- W.-- X-..- Y-.-- Z--.. 1.---- 2..--- 3...-- 4....- 5..... 6-.... 7--... 8---.. 9----. 0-----"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(0, 0.05, 1.55), 0, -4],
	["desk", Vector3(0.1, 0.05, -0.2), -14, -26],
	["key", Vector3(-0.04, 0.05, -0.78), -46, -44],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["door to desk", [Vector3(0, 0.05, 1.55), AT_DESK]],
]

var suite: SceneTree
var main: Node
var state: Node
var room: Node3D
var key: MiniInteraction
var overlay: Control
var rest: Array = []
var captions: Array[String] = []


func check(tests: SceneTree, main_scene: Node, space: Node3D) -> void:
	suite = tests
	main = main_scene
	room = space
	state = suite.root.get_node("GameState")
	for id: String in [CALLS, ICE]:
		await Story.check_story(suite, main, id)
	await Story.check_marker(suite, main, space, CALLS + "_marker", LOCATION, AT_DESK, ROUTES, CALLS)
	await Story.check_marker(suite, main, space, "MarconiIceHotspot", LOCATION, Vector3(0.9, 0.05, -0.35), ROUTES, ICE)
	_check_words()

	key = main._find_interaction("morse_key")
	suite._assert(key != null and key._rest.size() == 3, "The Morse key is here and holds its three moving parts")
	overlay = main._overlays[key]
	rest = _parts()
	var quiet: bool = state.is_reduced_motion()
	state.set_setting("reduced_motion", false, false)
	var listen := func(line: String, _seconds: float) -> void: captions.append(line)
	state.caption_posted.connect(listen)
	await _check_every_letter()
	await _check_tapping()
	await _check_slow_tapping()
	await _check_untimed()
	await _check_by_mouse_alone()
	await _check_by_keyboard_alone()
	await _check_key_moves()
	await _check_examples()
	await _check_panel()
	await _close_at_every_stage()
	state.set_setting("reduced_motion", true, false)
	await _open()
	key.key_down("test")
	suite._assert(is_equal_approx(key.press, 1.0), "Morse: with reduced motion the key goes down at once")
	key.key_up("test")
	suite._assert(key.marks == "." and is_zero_approx(key.press), "Morse: and comes up at once")
	await _tap(KEY_ESCAPE)
	await _check_closed("with reduced motion")
	state.caption_posted.disconnect(listen)
	state.set_setting("reduced_motion", quiet, false)
	await _check_travel()


func _check_words() -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	var calls: Dictionary = db.get_fact(CALLS)
	suite._assert(calls["evidence"] == "disputed" and calls["interaction_id"] == "morse_key" and calls["body"].contains("not the first to send SOS")
		and calls["body"].contains("did not tell that story at either inquiry") and calls["body"].contains("12.11"), "The distress story corrects the first-SOS claim and gives the accounts that differ")
	var ice: Dictionary = db.get_fact(ICE)
	suite._assert(not JSON.stringify(ice).contains("Noordam") and db.get_sources_for_fact(ICE)[0]["url"].ends_with("botRepMessages.php"), "The ice story uses the working page and only the messages it lists")


# --- Decoding ---

func _check_every_letter() -> void:
	var wrong_buttons := []
	var wrong_taps := []
	var signs := LETTERS.split(" ")
	await _open()
	for entry in signs:
		var letter := entry.left(1)
		key.replay()
		for mark in entry.substr(1).split(""):
			await _click(_button("Dot" if mark == "." else "Dash"))
		await _click(_button("Next letter"))
		if key.text != letter or key.marks != "":
			wrong_buttons.append([letter, key.text])
	suite._assert(signs.size() == 36 and wrong_buttons.is_empty(), "Morse: all 36 letters and numbers decode from the Dot, Dash and Next letter buttons %s" % [wrong_buttons])
	for entry in signs:
		var letter := entry.left(1)
		key.replay()
		for mark in entry.substr(1).split(""):
			await _tap_key(0.1 if mark == "." else 0.45)
			await _wait(0.12)
		await _wait(Morse.LETTER_AFTER + 0.1)
		if key.text != letter or key.marks != "":
			wrong_taps.append([letter, key.text])
	suite._assert(wrong_taps.is_empty(), "Morse: all 36 decode from tapping Space, each ended by a pause %s" % [wrong_taps])
	suite._assert(Morse.CODE.size() == 37 and Morse.CODE.values().all(func(c: String) -> bool: return Morse.CODE.values().count(c) == 1), "Morse: every sign is different")
	await _tap(KEY_ESCAPE)
	await _check_closed("after every letter")


func _check_tapping() -> void:
	await _open()
	suite._assert(overlay.visible and _focus() == overlay._tap_button and key.marks == "" and key.text == "", "Morse: E starts it, with the keyboard on the key")
	captions.clear()
	_key(KEY_SPACE, true)
	await _wait(0.1)
	suite._assert(key.is_down() and key.marks == "" and overlay._marks.text == "Key down", "Morse: Space holds the key down")
	_key(KEY_SPACE, false)
	await _frames(2)
	suite._assert(key.marks == "." and "[Morse key] dot" in captions and overlay._marks.text == "•   =  E", "Morse: a short tap is a dot, with a caption")
	_key(KEY_SPACE, true)
	await _wait(Morse.DASH_AFTER + 0.1)
	suite._assert(key.marks == ".-" and key.is_down() and "[Morse key] dot dash" in captions, "Morse: the dash is shown while the key is still down")
	await _wait(5.0)
	suite._assert(key.marks == ".-", "Morse: holding for five seconds is still one dash")
	_key(KEY_SPACE, false)
	await _frames(2)
	suite._assert(key.marks == ".-" and not key.is_down(), "Morse: letting go late adds nothing")
	await _wait(Morse.LETTER_AFTER + 0.1)
	suite._assert(key.text == "A" and "[Morse key] A" in captions, "Morse: a pause ends the letter")

	_key(KEY_SPACE, true)
	await _wait(0.1)
	main.input_router._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _wait(1.0)
	suite._assert(not key.is_down() and key.marks == "", "Morse: losing the window lets go of the key and adds no mark")
	_key(KEY_SPACE, false)
	await _frames(2)
	suite._assert(key.marks == "", "Morse: nor does letting go afterwards")
	key.key_down("one")
	key.key_down("two")
	key.key_up("two")
	suite._assert(key.is_down(), "Morse: only what holds the key can let it go")
	key.key_up("one")
	await _tap(KEY_ESCAPE)
	await _check_closed("after tapping")


## A visitor who taps slowly loses nothing.
func _check_slow_tapping() -> void:
	await _open()
	await _click(overlay._pace_button)
	suite._assert(key.slow and overlay._pace_button.text.contains("slow"), "Morse: a button chooses slow tapping")
	for hold: float in [0.45, 0.9, 0.45]:
		await _tap_key(hold)
		await _wait(4.0)
	suite._assert(key.marks == ".-." and key.text == "", "Morse: slow taps of 0.45 s are dots, and pauses of 4 s end nothing")
	await _tap(KEY_N)
	suite._assert(key.text == "R", "Morse: Next letter ends the slow letter")
	await _click(overlay._pace_button)
	suite._assert(not key.slow, "Morse: and normal tapping comes back")
	await _tap(KEY_ESCAPE)


func _check_untimed() -> void:
	await _open()
	key.add_dash()
	await _wait(8.0)
	key.add_dot()
	suite._assert(key.marks == "-." and key.text == "", "Morse: the buttons wait as long as the visitor likes")
	await _tap(KEY_BACKSPACE)
	suite._assert(key.marks == "-", "Morse: Erase takes back one mark")
	key.next_letter()
	key.next_letter()
	key.next_letter()
	suite._assert(key.text == "T ", "Morse: Next letter again leaves one space")
	for mark in "..--":
		key.add_dot() if mark == "." else key.add_dash()
	key.next_letter()
	suite._assert(key.text == "T " and key.marks == "" and key.status.contains("Nothing is lost"), "Morse: marks that are no letter leave the message as it was")
	for i in 12:
		key.add_dot()
	suite._assert(key.marks.length() == Morse.MOST_MARKS and key.status.contains("nine"), "Morse: a tenth mark is refused in words")
	key.replay()
	for word: String in ["CQD", "MGY"]:
		for letter in word:
			_build(letter)
		suite._assert(key.text.ends_with(word) and key.status.begins_with(word), "Morse: %s is explained when it is sent" % word)
		key.next_letter()
	suite._assert(key.text == "CQD MGY ", "Morse: a message of two words can be built")
	key.replay()
	_build("SOS")
	suite._assert(key.text == "SOS" and key.status.begins_with("SOS") and not key.status.contains("rule"), "Morse: nine marks without a gap are SOS")
	key.replay()
	for letter in "SOS":
		_build(letter)
	suite._assert(key.text == "SOS" and key.status.contains("one sign"), "Morse: S, O and S apart are accepted, and the rule is explained")
	for i in 40:
		_build("E")
	suite._assert(key.text.length() == Morse.MOST_TEXT, "Morse: a long message keeps its last %d letters" % Morse.MOST_TEXT)
	await _tap(KEY_ESCAPE)
	await _check_closed("after the buttons")


func _build(sign_name: String) -> void:
	for mark in (Morse.CODE[sign_name] as String).split(""):
		if mark == ".":
			key.add_dot()
		else:
			key.add_dash()
	key.next_letter()


# --- One device at a time ---

func _check_by_mouse_alone() -> void:
	await _open()
	await _wait(0.7)
	var camera := main.get_viewport().get_camera_3d() as Camera3D
	var knob: Vector2 = camera.unproject_position(room.to_global(Morse.KNOB))
	suite._assert(not overlay.get_global_rect().has_point(knob), "Morse: the knob is clear of the panel")
	_mouse(knob, true)
	await _wait(0.1)
	var down: bool = key.is_down()
	_mouse(knob, false)
	await _frames(2)
	suite._assert(down and key.marks == ".", "Morse: a click on the model's knob is a dot")
	var tap: Vector2 = overlay._tap_button.get_global_rect().get_center()
	_mouse(tap, true)
	await _wait(0.5)
	_mouse(tap, false)
	await _frames(2)
	suite._assert(key.marks == ".-", "Morse: holding the panel's Key button is a dash")
	_mouse(knob, true)
	await _wait(0.1)
	_mouse(Vector2(20, 20), false)
	await _frames(2)
	suite._assert(not key.is_down(), "Morse: letting go away from the key still lets it up")
	await _click(_button("Erase"))
	await _click(_button("Next letter"))
	suite._assert(key.text == "A", "Morse: the mouse alone can erase a mark and end a letter")
	await _click(overlay._table_button)
	suite._assert(overlay._table.visible, "Morse: a click shows the code")
	await _click(overlay._table_button)
	await _click(_button("Step back"))
	await _check_closed("by a click")


func _check_by_keyboard_alone() -> void:
	await _open()
	var reached := []
	for i in 13:
		reached.append(_focus().text.get_slice(" [", 0))
		await _tap(KEY_TAB)
	suite._assert(reached == ["Key", "Dot", "Dash", "Next letter", "Erase", "Hear CQD", "Hear SOS", "Tapping: normal", "Show code", "Replay", "Watch demonstration", "Read more", "Step back"],
		"Morse: Tab reaches every button %s" % [reached])
	_button("Dash").grab_focus()
	await _tap(KEY_ENTER)
	_button("Dot").grab_focus()
	await _tap(KEY_ENTER)
	_button("Next letter").grab_focus()
	await _tap(KEY_ENTER)
	suite._assert(key.text == "N", "Morse: Enter works the untimed buttons")
	overlay._tap_button.grab_focus()
	_key(KEY_ENTER, true)
	await _wait(0.5)
	_key(KEY_ENTER, false)
	await _wait(0.1)
	suite._assert(key.marks == "-", "Morse: Enter held on the Key button is a dash")
	await _tap(KEY_D)
	await _tap(KEY_F)
	await _tap(KEY_N)
	suite._assert(key.text == "NK", "Morse: D, F and N are dot, dash and next letter")
	var with_cmd := InputEventKey.new()
	with_cmd.physical_keycode = KEY_D
	with_cmd.meta_pressed = true
	with_cmd.pressed = true
	suite._assert(not key.handle_interaction_input(with_cmd) and key.marks == "", "Morse: shortcuts with a modifier are left alone")
	await _tap(KEY_ESCAPE)
	await _check_closed("by Escape")


# --- The model, the examples and the panel ---

func _check_key_moves() -> void:
	await _open()
	key.key_down("test")
	await _wait(0.2)
	var now := _parts()
	var knob: Vector3 = now[2].origin - rest[2].origin
	suite._assert(knob.y < -0.004 and knob.y > -0.009, "Morse: the knob goes down %.1f mm" % (-knob.y * 1000.0))
	var together := true
	for i in 3:
		var a: Transform3D = rest[0].affine_inverse() * rest[i]
		var b: Transform3D = now[0].affine_inverse() * now[i]
		together = together and a.is_equal_approx(b)
	suite._assert(together, "Morse: arm, stem and cap move as one piece")
	var base := room.find_child("Morse_Plinth", true, false) as MeshInstance3D
	var arm := room.find_child("Morse_Arm", true, false) as MeshInstance3D
	suite._assert((arm.global_transform * arm.get_aabb()).position.y > (base.global_transform * base.get_aabb()).end.y, "Morse: the arm does not touch the base")
	key.key_up("test")
	await _wait(0.2)
	suite._assert(_at_rest(), "Morse: the key comes back up")
	key.add_dot()
	await _wait(0.06)
	suite._assert(key.press > 0.9, "Morse: the Dot button moves the key too")
	await _wait(0.3)
	suite._assert(_at_rest(), "Morse: and it comes up by itself")
	await _tap(KEY_ESCAPE)


func _check_examples() -> void:
	await _open()
	for call_sign: String in ["CQD", "SOS"]:
		await _click(_button("Hear " + call_sign))
		var most := ""
		var guard := 0
		while key.example_playing and guard < 2000:
			most = key.marks if key.marks.length() > most.length() else most
			guard += 1
			await suite.process_frame
		suite._assert(key.text == call_sign and key.marks == "" and most.length() == (9 if call_sign == "SOS" else 4), "Morse: the example sends %s, %s" % [call_sign, "as one sign" if call_sign == "SOS" else "letter by letter"])
	await _tap(KEY_D)
	suite._assert(key.text == "" and key.marks == ".", "Morse: the visitor's own mark clears the example")
	await _tap(KEY_2)
	await _wait(1.0)
	await _tap(KEY_F)
	await _wait(4.0)
	suite._assert(not key.example_playing and key.marks == "-" and key.text == "", "Morse: a visitor can take over in the middle of an example")
	captions.clear()
	key.play_captioned_demo()
	await suite._until(func() -> bool: return not key.demo_running)
	suite._assert(key.is_active and key.text == "CQD MGY SOS" and key.marks == "" and "[Morse key] CQD MGY SOS" in captions, "Morse: the demonstration sends CQD, MGY and SOS, then ends (%s)" % key.text)
	await _tap(KEY_ESCAPE)
	await _check_closed("after the demonstration")


func _check_panel() -> void:
	var was: float = state.get_setting("text_scale", 1.0)
	var window: Vector2i = suite.root.size
	suite.root.size = Vector2i(1920, 1080)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		await _open()
		await _wait(0.7)
		var camera := main.get_viewport().get_camera_3d() as Camera3D
		var knob: Vector2 = camera.unproject_position(room.to_global(Morse.KNOB))
		key.toggle_table()
		for i in 9:
			key.add_dash()
		await _frames(4)
		var box := overlay.get_global_rect()
		suite._assert(overlay.get_viewport_rect().encloses(box) and box.position.y > knob.y + 20.0,
			"Morse: at %d%% text, with the code shown, the panel fits and is clear of the knob (%.0f, %.0f, %.0f wide)" % [size * 100, box.position.y, knob.y, box.size.x])
		key.toggle_table()
		await _tap(KEY_ESCAPE)
	suite.root.size = window
	state.set_setting("text_scale", was, false)


# --- Closing ---

func _close_at_every_stage() -> void:
	var stages := {
		"in the same frame": func() -> void: pass,
		"with Space held": func() -> void: _key(KEY_SPACE, true),
		"during a dash": func() -> void:
			_key(KEY_SPACE, true)
			await _wait(Morse.DASH_AFTER + 0.05),
		"halfway through a letter": func() -> void:
			key.add_dash()
			key.add_dot(),
		"during the pause after a tap": func() -> void:
			await _tap_key(0.1)
			await _wait(0.8),
		"during an example": func() -> void:
			key.play_example("SOS")
			await _wait(1.3),
		"during the demonstration": func() -> void:
			key.play_captioned_demo()
			await _wait(6.0),
	}
	for stage: String in stages:
		main._start_interaction_by_id("morse_key", main._find_hotspot_by_fact(CALLS))
		await stages[stage].call()
		main._on_exit_interaction()
		_key(KEY_SPACE, false)
		await _check_closed(stage)
	await _wait(3.0)
	await _check_closed("and waiting")


## Travelling away with the key held, and coming back.
func _check_travel() -> void:
	await _open()
	_key(KEY_SPACE, true)
	await _frames(2)
	await main.interior_manager.travel_to_location("bow", false, true)
	_key(KEY_SPACE, false)
	await _frames(2)
	suite._assert(not is_instance_valid(key) or not key.is_active and key.marks == "" and not key.is_down(), "Morse: travelling away with the key held ends the activity")
	await main.interior_manager.travel_to_location(LOCATION, false, true)
	room = main.interior_manager.active_space
	key = main._find_interaction("morse_key")
	overlay = main._overlays.get(key)
	suite._assert(key != null and not key.is_active and is_zero_approx(key.press), "Morse: the key is ready again after coming back")


func _check_closed(how: String) -> void:
	await suite.process_frame
	suite._assert(not key.is_active and not key.is_down() and key.marks == "" and key.text == "" and not key.example_playing and _at_rest()
		and main._active_interaction == null and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1
		and not main.player.controls_locked, "Morse: closing %s leaves the key up, no message and one camera" % how)


# --- Tools ---

## Walks up, looks at the marker and presses E.
func _open() -> void:
	var marker: Node3D = main._find_hotspot_by_fact(CALLS)
	main.player.global_position = room.to_global(AT_DESK)
	await suite._physics(4)
	var way: Vector3 = marker.get_approach_position() - main.player.head.global_position
	main.player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)
	await _tap(KEY_E)


func _parts() -> Array:
	return Morse.PARTS.map(func(part: String) -> Transform3D: return (room.find_child(part, true, false) as Node3D).global_transform)


func _at_rest() -> bool:
	var now := _parts()
	return range(3).all(func(i: int) -> bool: return now[i].is_equal_approx(rest[i]))


func _button(starts: String) -> Button:
	for button: Button in overlay.find_children("*", "Button", true, false):
		if button.text.begins_with(starts):
			return button
	return null


func _focus() -> Control:
	return main.get_viewport().gui_get_focus_owner()


## Game time, which runs faster than real time with a fixed step.
func _wait(seconds: float) -> void:
	await suite.create_timer(seconds).timeout


func _frames(count: int) -> void:
	for i in count:
		await suite.process_frame


func _tap_key(hold: float) -> void:
	_key(KEY_SPACE, true)
	await _wait(hold)
	_key(KEY_SPACE, false)
	await _frames(2)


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


## Photographs the key in use and both stories. Called by tests/capture_m3.gd.
func capture(tool: SceneTree, main_scene: Node, space: Node3D, time: String) -> void:
	suite = tool
	main = main_scene
	room = space
	state = tool.root.get_node("GameState")
	key = main._find_interaction("morse_key")
	# The activity's own camera is used only without reduced motion.
	state.set_setting("reduced_motion", false, false)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		main._start_interaction_by_id("morse_key", main._find_hotspot_by_fact(CALLS))
		await _wait(0.8)
		for letter in "CQD":
			_build(letter)
		key.next_letter()
		key.add_dash()
		key.key_down("shot")
		await _wait(0.4)
		await tool._settle(12)
		await tool._capture("morse_dash_%d_%s" % [size * 100, time])
		key.key_up("shot")
		key.toggle_table()
		await tool._settle(24)
		await tool._capture("morse_code_%d_%s" % [size * 100, time])
		key.toggle_table()
		main._on_exit_interaction()
		for id: String in [CALLS, ICE]:
			main._open_dossier_for_fact(id, main._find_hotspot_by_fact(id))
			await _wait(0.7)
			await tool._capture("%s_%d_%s" % [id, size * 100, time])
			main.dossier_panel._toggle_media_view()
			await tool._settle(4)
			await tool._capture("%s_diagram_%d_%s" % [id, size * 100, time])
			main.dossier_panel.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	state.set_setting("reduced_motion", true, false)
