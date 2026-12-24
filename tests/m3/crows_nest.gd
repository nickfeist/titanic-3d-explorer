extends RefCounted

## Checks and review cameras for the "crows_nest" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const Bell := preload("res://scripts/interactions/mini_interactions/lookout_bell.gd")
const LOCATION := "crows_nest"
const LOOKOUTS := "crows_nest_lookouts"
const THREE_BELLS := "crows_nest_three_bells"
const STAND := Vector3(0, 28.47, -90.4)
## Where the bell hung while it was still part of ship_detail.glb.
const OLD_BELL := Vector2(-0.48, -90.70)
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", STAND, 0, -4],
	["bell", Vector3(0.15, 28.47, -90.4), 62, -18],
	["telephone", Vector3(-0.2, 28.47, -90.42), -104, -36],
	["glasses_box", Vector3(-0.45, 28.47, -90.2), 170, -38],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["way down, to starboard of the mast", [STAND, Vector3(0.5, 28.47, -90.4), Vector3(0.5, 28.47, -89.42), Vector3(0, 28.47, -89.42)]],
]
const CALL := [["Bridge", "What do you see?"], ["Lookout", "Iceberg right ahead."], ["Bridge", "Thank you."]]

var suite: SceneTree
var main: Node
var state: Node
var bell: MiniInteraction
var captions: Array[String] = []


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	for id: String in [LOOKOUTS, THREE_BELLS]:
		await Story.check_story(suite, main, id)
		await Story.check_marker(suite, main, null, id + "_marker", LOCATION, STAND, ROUTES, id)
	bell = main._find_interaction("lookout_bell")
	suite._assert(bell != null, "The lookout bell is in the Crow's Nest")
	_check_words()
	_check_place()

	var quiet: bool = state.is_reduced_motion()
	state.set_setting("reduced_motion", false, false)
	var listen := func(text: String, _seconds: float) -> void: captions.append(text)
	state.caption_posted.connect(listen)
	await _check_ringing()
	await _check_call()
	await _check_by_mouse()
	await _check_demo()
	await _check_panel()
	await _close_at_every_stage()
	state.set_setting("reduced_motion", true, false)
	await _open()
	bell.ring()
	bell.use_telephone()
	suite._assert(is_zero_approx(bell.swing) and is_equal_approx(bell.lift, 1.0), "Lookout bell: with reduced motion the bell keeps still and the telephone is lifted at once")
	await _tap(KEY_ESCAPE)
	await _check_closed("with reduced motion")
	state.caption_posted.disconnect(listen)
	state.set_setting("reduced_motion", quiet, false)
	await _check_way_down()


## Quotations must stay as the transcripts have them, and the differences must be told.
func _check_words() -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	var story: Dictionary = db.get_fact(THREE_BELLS)
	var ok := true
	for words: String in ["\"to tell them what it was\"", "\"It indicates anything right ahead; any object,\"", "\"What do you see?\"", "\"Iceberg right ahead.\"", "\"Thank you.\"", "Moody", "put the telephone first"]:
		ok = ok and story["body"].contains(words)
	suite._assert(ok and story["interaction_id"] == "lookout_bell", "The three bells story quotes the call and says where witnesses differ")
	suite._assert(db.get_fact(LOOKOUTS)["evidence"] == "disputed", "Whether binoculars would have helped is marked as disputed")


# --- Where things are ---

func _check_place() -> void:
	var body := bell.find_child("LookoutBell", true, false) as MeshInstance3D
	var at := Vector2(body.global_position.x, body.global_position.z)
	suite._assert(at.distance_to(OLD_BELL) < 0.15, "The bell hangs where the old one did, within %.2f m" % at.distance_to(OLD_BELL))

	# From the arrival point nothing new comes within 40 degrees of dead ahead.
	var eye := STAND + Vector3.UP * 1.6
	var narrowest := INF
	var most := 0.0
	for part: MeshInstance3D in bell.find_children("*", "MeshInstance3D", true, false):
		for v in part.mesh.get_faces():
			var p := part.global_transform * v
			most = maxf(most, Vector2(p.x, p.z + 89.9).length() if p.y < 29.5 and part.name != &"BellBracket" else 0.0)
			if p.z < eye.z:
				narrowest = minf(narrowest, rad_to_deg(atan2(absf(p.x), eye.z - p.z)))
	suite._assert(narrowest > 40.0, "The view ahead is clear: the nearest part is %.0f degrees to the side" % narrowest)
	suite._assert(most < 0.985, "The telephone and glasses box stay inside the parapet (%.3f m)" % most)
	suite._assert(bell.get_parent().find_children("*", "CollisionObject3D", true, false).is_empty(), "Nothing new in the nest can block the way")

	# The old bell and telephone are gone from the ship's trim.
	var left := 0
	for part: MeshInstance3D in main.ship_root.find_children("DeckhouseJoinery_*", "MeshInstance3D", true, false):
		for v in part.mesh.get_faces():
			var p := part.global_transform * v
			if p.y > 29.0 and p.y < 30.2 and absf(p.x) < 0.8 and p.z > -91.0 and p.z < -88.8:
				left += 1
	suite._assert(left == 0, "The old bell and telephone are gone from ship_detail")


## The hatch can be chosen from anywhere a visitor can stand, then used.
func _check_way_down() -> void:
	var hatch: Node3D = main.ship_root.find_child("CrowsNestDescentPortal", true, false)
	var missed := []
	for at: Vector3 in [STAND, Vector3(-0.5, 28.47, -90.4), Vector3(0.5, 28.47, -90.4), Vector3(-0.5, 28.47, -89.9), Vector3(0.5, 28.47, -89.9), Vector3(-0.5, 28.47, -89.45), Vector3(0.5, 28.47, -89.45)]:
		await _look_at(hatch, at)
		if main.player.get_selected_target() != hatch:
			missed.append(at)
	suite._assert(missed.is_empty(), "The way down can be chosen from every side of the nest %s" % [missed])
	main._on_interact_requested()
	await suite._until(func() -> bool: return not main.interior_manager.is_transferring and main.player.global_position.y < 20.0)
	suite._assert(main.player.global_position.y < 12.0, "The way down leads to the Forward Well Deck")
	await main.interior_manager.travel_to_location(LOCATION, false, true)


# --- The activity ---

func _check_ringing() -> void:
	await _open()
	suite._assert(bell.is_active and _focus().text == "Ring the bell [B]" and bell.status.contains("Three strokes meant something right ahead"), "Lookout bell: E starts it and says what three strokes mean")
	captions.clear()
	await _tap(KEY_B)
	suite._assert(bell.strokes == 1 and captions == ["[Bell] One stroke."] and bell.status.contains("Three strokes meant") and _sounding("lookout_bell") == 1, "Lookout bell: one stroke is accepted and captioned")
	await _tap(KEY_ENTER)
	suite._assert(bell.strokes == 2 and captions[-1] == "[Bell] Two strokes.", "Lookout bell: its button gives the second stroke")
	await _tap(KEY_B)
	suite._assert(bell.strokes == 3 and captions[-1] == "[Bell] Three strokes: something right ahead." and _sounding("lookout_bell") == 3, "Lookout bell: three strokes ring together, and the caption explains them")
	for i in 9:
		await _tap(KEY_B)
	suite._assert(bell.strokes == 12 and captions[-1] == "[Bell] 12 strokes." and bell.status.contains("Three strokes meant"), "Lookout bell: many strokes are accepted")
	await suite.create_timer(0.8).timeout
	suite._assert(is_zero_approx(bell.swing), "Lookout bell: the clapper comes to rest")
	var reached := []
	for i in 7:
		reached.append(_focus().text)
		await _tap(KEY_TAB)
	suite._assert(reached == ["Ring the bell [B]", "Lift the telephone [T]", "Report: \"Iceberg right ahead\" [R]", "Replay", "Watch demonstration", "Read more", "Step back [Esc]"], "Lookout bell: Tab reaches every button %s" % [reached])
	bell.replay()
	suite._assert(bell.strokes == 0 and bell.is_active and _sounding("lookout_bell") == 0, "Lookout bell: Replay starts again, in silence")
	await _tap(KEY_ESCAPE)
	await _check_closed("after ringing")


## The telephone works without the bell too, by keyboard alone.
func _check_call() -> void:
	await _open()
	captions.clear()
	await _tap(KEY_R)
	suite._assert(bell.spoken.is_empty() and bell.status == "Lift the telephone first.", "Lookout telephone: a report needs the telephone")
	await _tap(KEY_T)
	await _tap(KEY_R)
	suite._assert(bell.spoken.is_empty() and bell.call_state == Bell.Call.RINGING and bell.status == "Wait for the bridge to answer.", "Lookout telephone: and an answer")
	await suite._until(func() -> bool: return bell.call_state == Bell.Call.ASKED)
	suite._assert(is_equal_approx(bell.lift, 1.0) and bell.spoken == [CALL[0]] and captions.has("[Telephone] Ringing the bridge."), "Lookout telephone: the bridge answers")
	var camera := main.get_viewport().get_camera_3d() as Camera3D
	suite._assert(camera.global_position.distance_to(bell.get_node("TelephonePose").global_position) < 0.05, "Lookout telephone: the camera has turned to it")
	await _tap(KEY_R)
	await _tap(KEY_R)
	await suite._until(func() -> bool: return bell.call_state == Bell.Call.THANKED)
	suite._assert(bell.spoken == CALL and CALL.all(func(line: Array) -> bool: return captions.count("[%s] \"%s\"" % line) == 1), "Lookout telephone: the call has Fleet's words, each captioned once")
	var overlay: Control = main._overlays[bell]
	suite._assert(overlay._words.text.contains("Bridge: \"What do you see?\"") and overlay._words.text.contains("Bridge: \"Thank you.\"") and overlay._note.text.contains("Others recalled"), "Lookout telephone: the panel writes out the call and its source")
	await suite._until(func() -> bool: return bell.call_state == Bell.Call.HUNG_UP)
	await suite.create_timer(0.6).timeout
	suite._assert(is_zero_approx(bell.lift) and bell.is_active, "Lookout telephone: it goes back on its hook")
	await _tap(KEY_T)
	await _tap(KEY_T)
	await suite.create_timer(3.0).timeout
	suite._assert(bell.call_state == Bell.Call.HUNG_UP and bell.spoken.is_empty(), "Lookout telephone: hanging up ends the call before it is answered")
	await _tap(KEY_ESCAPE)
	await _check_closed("after the call")


func _check_by_mouse() -> void:
	await _open()
	await suite.create_timer(0.6).timeout
	var overlay: Control = main._overlays[bell]
	var body := bell.find_child("LookoutBell", true, false) as Node3D
	await _click_at(_on_screen(body.to_global(Vector3(0, 0.13, 0))))
	suite._assert(bell.strokes == 1, "Lookout bell: a click on the bell rings it")
	await _click_at(overlay._status_label.get_global_rect().get_center())
	suite._assert(bell.strokes == 1 and bell.call_state == Bell.Call.HUNG_UP, "Lookout bell: a click on the panel does nothing behind it")
	await _click_at(overlay._bell_button.get_global_rect().get_center())
	await _click_at(overlay._telephone_button.get_global_rect().get_center())
	suite._assert(bell.strokes == 2 and bell.call_state == Bell.Call.RINGING, "Lookout bell: clicks on its buttons ring and lift")
	await suite.create_timer(0.7).timeout
	await _click_at(_on_screen(bell._handset.global_position))
	suite._assert(bell.call_state == Bell.Call.HUNG_UP, "Lookout telephone: a click on the telephone hangs it up")
	await _click_at(PanelFocus.buttons_named(overlay, "Step back [Esc]")[0].get_global_rect().get_center())
	await _check_closed("by a click")


func _check_demo() -> void:
	await _open()
	captions.clear()
	bell.play_captioned_demo()
	await suite._until(func() -> bool: return not bell.demo_running)
	suite._assert(bell.strokes == 3 and bell.spoken == CALL and bell.call_state == Bell.Call.HUNG_UP and bell.is_active, "Lookout bell: the demonstration rings three times, then makes the call")
	bell.play_captioned_demo()
	await suite.create_timer(1.2).timeout
	await _tap(KEY_B)
	await suite.create_timer(4.0).timeout
	suite._assert(not bell.demo_running and bell.strokes == 1 and bell.call_state == Bell.Call.HUNG_UP, "Lookout bell: a visitor's own stroke takes over from the demonstration")
	await _tap(KEY_ESCAPE)
	await _check_closed("after the demonstration")


## At every text size the panel is on screen, and clear of the bell and of the telephone.
func _check_panel() -> void:
	var was: float = state.get_setting("text_scale", 1.0)
	var window: Vector2i = suite.root.size
	suite.root.size = Vector2i(1920, 1080)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		await _open()
		await suite.create_timer(0.6).timeout
		var overlay: Control = main._overlays[bell]
		var lip: Vector2 = _on_screen(bell.find_child("LookoutBell", true, false).global_position)
		var bell_clear := overlay.get_global_rect().position.y - lip.y
		bell.use_telephone()
		await suite._until(func() -> bool: return bell.call_state == Bell.Call.ASKED)
		bell.report()
		await suite._until(func() -> bool: return bell.call_state == Bell.Call.THANKED)
		await suite.process_frame
		var box := overlay.get_global_rect()
		var phone_clear := box.position.y - _on_screen(bell._handset.global_position).y
		suite._assert(bell_clear > 20.0 and phone_clear > 60.0 and overlay.get_viewport_rect().encloses(box), "Lookout bell: at %d%% text the panel clears the bell by %.0f and the handset by %.0f" % [size * 100, bell_clear, phone_clear])
		await _tap(KEY_ESCAPE)
	suite.root.size = window
	state.set_setting("text_scale", was, false)


func _close_at_every_stage() -> void:
	var wait := func(seconds: float) -> void: await suite.create_timer(seconds).timeout
	var stages := {
		"in the same frame": func() -> void: pass,
		"as the clapper swings": func() -> void:
			bell.ring()
			await wait.call(0.05),
		"as the clapper returns": func() -> void:
			bell.ring()
			await wait.call(0.2),
		"as the telephone is lifted": func() -> void:
			bell.use_telephone()
			await wait.call(0.2),
		"as the bridge is rung": func() -> void:
			bell.use_telephone()
			await wait.call(1.1),
		"when the bridge has answered": func() -> void:
			bell.use_telephone()
			await wait.call(2.8),
		"after the report": func() -> void:
			bell.use_telephone()
			await wait.call(2.8)
			bell.report()
			await wait.call(0.3),
		"during the demonstration": func() -> void:
			bell.play_captioned_demo()
			await wait.call(4.6),
	}
	for stage: String in stages:
		main._start_interaction_by_id("lookout_bell", main._find_hotspot_by_fact(THREE_BELLS))
		await stages[stage].call()
		main._on_exit_interaction()
		await _check_closed(stage)
	captions.clear()
	await suite.create_timer(4.0).timeout
	suite._assert(captions.is_empty(), "Lookout bell: nothing more happens after closing %s" % [captions])


func _check_closed(how: String) -> void:
	await suite.process_frame
	suite._assert(not bell.is_active and bell.strokes == 0 and bell.call_state == Bell.Call.HUNG_UP and bell.spoken.is_empty()
		and is_zero_approx(bell.swing) and is_zero_approx(bell.lift) and _sounding("lookout_bell") + _sounding("telephone_") == 0
		and main._active_interaction == null and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1
		and not main.player.controls_locked, "Lookout bell: closing %s leaves it silent and at rest" % how)


# --- Tools ---

func _look_at(target: Node3D, from: Vector3) -> void:
	main.player.global_position = from
	await suite._physics(4)
	var way: Vector3 = target.get_approach_position() - main.player.head.global_position
	main.player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)


## Walks up, looks at the marker and presses E.
func _open() -> void:
	await _look_at(main._find_hotspot_by_fact(THREE_BELLS), STAND)
	await _tap(KEY_E)


func _sounding(key: String) -> int:
	return suite.root.get_node("AudioManager").find_children("*", "AudioStreamPlayer", true, false).filter(
		func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream.resource_path.get_file().begins_with(key)).size()


func _focus() -> Control:
	return main.get_viewport().gui_get_focus_owner()


func _on_screen(point: Vector3) -> Vector2:
	return main.get_viewport().get_camera_3d().unproject_position(point)


func _tap(code: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


## `at` is in the interface's own units, which the window may scale.
func _click_at(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = suite.root.get_final_transform() * at
		event.global_position = event.position
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


## Photographs the bell and telephone in use, and both stories. Called by tests/capture_m3.gd.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	main = main_scene
	suite = tool
	state = tool.root.get_node("GameState")
	bell = main._find_interaction("lookout_bell")
	state.set_setting("reduced_motion", false, false)
	for size: float in [1.0, 1.3]:
		var tag := "%d_%s" % [size * 100, time]
		state.set_setting("text_scale", size, false)
		main._start_interaction_by_id("lookout_bell", main._find_hotspot_by_fact(THREE_BELLS))
		await tool.create_timer(0.7).timeout
		for i in 3:
			bell.ring()
		await tool.create_timer(0.09).timeout
		await tool._capture("bell_rung_" + tag)
		bell.use_telephone()
		await tool.create_timer(3.0).timeout
		bell.report()
		await tool.create_timer(1.9).timeout
		await tool._capture("telephone_call_" + tag)
		main._on_exit_interaction()
		for id: String in [THREE_BELLS, LOOKOUTS]:
			main._open_dossier_for_fact(id, main._find_hotspot_by_fact(id))
			await tool.create_timer(0.7).timeout
			await tool._capture("%s_%s" % [id, tag])
			if size == 1.0 and time == "day":
				main.dossier_panel.hide()
				await tool._settle(4)
				await tool._capture("%s_pose_%s" % [id, tag])
				main.dossier_panel.show()
			main.dossier_panel.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	state.set_setting("reduced_motion", true, false)
