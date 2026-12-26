extends RefCounted

## Checks and review cameras for the "boiler_room" content set: the watertight door and its
## story. Positions are metres from this space's own origin.

const Story := preload("res://tests/m2c/story_markers.gd")
const Door := preload("res://scripts/interactions/mini_interactions/watertight_door.gd")
const LOCATION := "boiler_room"
const SPACE := "Boiler Room 6"
const ID := "boiler_room_watertight_doors"
const DIAGRAM := "res://assets/media/blueprints/watertight_bulkheads.svg"
const AT_DOOR := Vector3(2.7, 0.05, 5.7)
const BEYOND := Vector3(2.7, 0.05, 8.9)
const AT_EXIT := Vector3(0, 0.05, -6.6)
## The leaf's faces, from the model.
const LEAF_FRONT := 8.1
const VISITOR_RADIUS := 0.34
const VISITOR_HEIGHT := 1.72
## The table "Watertight compartments" in the British inquiry's report: the deck whose under
## side each bulkhead reached, and how many of the doors closed from the bridge it had.
const INQUIRY := {
	"A": ["C", 0], "B": ["D", 0], "C": ["E", 0], "D": ["E", 2], "E": ["E", 1], "F": ["E", 1], "G": ["E", 1], "H": ["E", 1],
	"J": ["E", 1], "K": ["D", 1], "L": ["D", 1], "M": ["D", 1], "N": ["D", 1], "O": ["D", 1], "P": ["D", 0],
}
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(0, 0.05, -6.6), 180, -4],
	["door_marker", Vector3(2.7, 0.05, 4.6), 180, -4],
	["door_marker_close", Vector3(2.5, 0.05, 6.1), 215, -6],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["through the watertight door", [Vector3(0, 0.05, 4.5), Vector3(2.7, 0.05, 4.5), BEYOND]],
]

var suite: SceneTree
var main: Node
var space: Node3D
var player: CharacterBody3D
var door: MiniInteraction
var leaf: Node3D
var state: Node


func check(tests: SceneTree, main_scene: Node, room: Node3D) -> void:
	_set_up(tests, main_scene, room)
	await Story.check_story(suite, main, ID)
	await Story.check_marker(suite, main, space, ID + "_marker", LOCATION, AT_DOOR, ROUTES, ID)
	_check_diagram()
	_check_parts()
	_check_fall_curve()
	var was: bool = state.get_setting("reduced_motion", false)
	state.set_setting("reduced_motion", false, false)
	await _check_lever_in_real_time()
	await _check_bridge()
	await _check_demo()
	await _check_by_mouse()
	await _check_visitor_in_the_way()
	await _check_walking_at_every_height()
	await _close_at_every_stage()
	await _check_leaving()
	await _check_text_sizes()
	state.set_setting("reduced_motion", true, false)
	await _open()
	await _tap(KEY_L)
	await _seconds(3.0)
	suite._assert(door.state == Door.State.FALLING and door.lowered > 0.05 and door.lowered < 0.3, "Door: with reduced motion it still comes down slowly (%.2f m after 3 seconds)" % door.lowered)
	door._fall_time = Door.FALL_SECONDS - 0.1
	await suite._until(func() -> bool: return door.state == Door.State.SHUT)
	suite._assert(is_equal_approx(door.lowered, Door.DROP) and door._shaken == null, "Door: with reduced motion the view does not shake")
	await _tap(KEY_ESCAPE)
	await _check_closed("with reduced motion")
	state.set_setting("reduced_motion", was, false)


func _set_up(tests: SceneTree, main_scene: Node, room: Node3D) -> void:
	suite = tests
	main = main_scene
	space = room
	player = main.player
	state = suite.root.get_node("GameState")
	door = main._find_interaction("watertight_door")
	leaf = space.find_child("WatertightDoorLeaf", true, false)


# --- Story, model and movement ---

## The published drawing must show the inquiry's table, and the story must agree with it.
func _check_diagram() -> void:
	var drawing := FileAccess.get_file_as_string(DIAGRAM)
	var shown := {}
	for m in RegEx.create_from_string("id=\"bulkhead_(\\w)_(\\w)\" d=\"M([\\d.]+)").search_all(drawing):
		shown[m.get_string(1)] = [m.get_string(2), 0, float(m.get_string(3))]
	var doors := RegEx.create_from_string("class=\"door\" x=\"([\\d.]+)\"").search_all(drawing)
	for m in doors:
		var at := float(m.get_string(1)) + 3.5
		var nearest := ""
		for letter: String in shown:
			if shown[letter][2] <= at + 0.2 and (nearest == "" or shown[letter][2] > shown[nearest][2]):
				nearest = letter
		shown[nearest][1] += 1
	var wrong := INQUIRY.keys().filter(func(l: String) -> bool: return not shown.has(l) or shown[l].slice(0, 2) != INQUIRY[l])
	suite._assert(shown.size() == 15 and doors.size() == 12 and wrong.is_empty(), "The diagram shows the inquiry's 15 bulkheads and 12 doors %s" % [wrong])
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact(ID)
	suite._assert(fact["blueprint_alt"].contains("C to J") and fact["blueprint_alt"].contains("Bulkhead E") and fact["body"].contains("reached E-Deck, not D-Deck")
		and fact["evidence_note"].contains("reconstruction") and fact["evidence_note"].contains("watertight only to D-Deck"), "The story agrees with the table and says what is reconstructed")


func _check_parts() -> void:
	suite._assert(door != null and door._leaf == leaf and door.lowered == 0.0 and leaf.material_overlay == null, "Door: it is here, raised, with its own baked light")
	# The lever swings and the clutch slides without passing through anything else.
	var still := PackedVector3Array()
	var zone := AABB(Vector3(3.1, 1.2, 7.3), Vector3(0.31, 1.3, 0.7))
	for mi: MeshInstance3D in space.find_children("*", "MeshInstance3D", true, false):
		if mi in [door._lever, door._link, door._clutch] or door.is_ancestor_of(mi):
			continue
		var at := space.global_transform.affine_inverse() * mi.global_transform
		var faces := mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			if AABB(at * faces[i], Vector3.ZERO).expand(at * faces[i + 1]).expand(at * faces[i + 2]).intersects(zone):
				for j in 3:
					still.append(at * faces[i + j])
	var solid := TriangleMesh.new()
	solid.create_from_faces(still)
	var hits := {}
	for part: MeshInstance3D in [door._lever, door._clutch]:
		var faces := part.mesh.get_faces()
		var rest := part.transform
		for step in [0.0, 0.5, 1.0]:
			var pose := rest
			if part == door._lever:
				pose.basis = Basis(Vector3.RIGHT, Door.LEVER_PULLED * step)
			else:
				pose.origin += Door.CLUTCH_FREE * step
			var count := 0
			for i in range(0, faces.size(), 3):
				for j in 3:
					if not solid.intersect_segment(pose * faces[i + j], pose * faces[i + (j + 1) % 3]).is_empty():
						count += 1
			hits["%s %.1f" % [part.name, step]] = count
	# At rest the parts touch their own boss, shaft and rod. Moving must add nothing.
	suite._assert(still.size() > 1000 and range(1, 3).all(func(i: int) -> bool:
		return hits["WatertightDoorLever %.1f" % (i * 0.5)] <= hits["WatertightDoorLever 0.0"] and hits["WatertightDoorClutch %.1f" % (i * 0.5)] <= hits["WatertightDoorClutch 0.0"]),
		"Door: lever and clutch move clear of the pipes and cylinders %s" % [hits])


func _check_fall_curve() -> void:
	var before := -1.0
	var falls := true
	for i in 281:
		var now: float = Door.lowered_after(i * 0.1)
		falls = falls and now > before or i == 0
		before = now
	var slow: float = Door.FALL_SECONDS - Door.free_fall_seconds()
	var last: float = Door.DROP - Door.lowered_after(slow)
	suite._assert(Door.FALL_SECONDS >= 25.0 and Door.FALL_SECONDS <= 30.0 and falls and is_equal_approx(before, Door.DROP), "Door: falls %.2f m in %.0f seconds" % [before, Door.FALL_SECONDS])
	suite._assert(last > 0.45 and last < 0.62 and Door.free_fall_seconds() < 0.5, "Door: slow until the last %.2f m, then free" % last)


# --- Closing it ---

func _check_lever_in_real_time() -> void:
	await _open()
	var overlay: Control = main._overlays[door]
	suite._assert(door.is_active and overlay.visible and _focus() != null and _focus().text.begins_with("Pull the lever") and main.get_viewport().get_camera_3d() == main.camera_rig._inspect_cam,
		"Door: E starts it, with the keyboard on the lever and a view of the door")
	await _tap(KEY_L)
	await _seconds(1.0)
	suite._assert(is_equal_approx(door._lever.rotation.x, Door.LEVER_PULLED) and door._clutch.position.is_equal_approx(door._clutch_at + Door.CLUTCH_FREE), "Door: the lever comes over and the clutch slides free")
	var frames := [60 - int(Door.LEVER_SECONDS * 60)]
	var steps := [0.0]
	var last: float = door.lowered
	while door.state == Door.State.FALLING and frames[0] < 2400:
		if frames[0] == 600:
			suite._assert(_sounding("door_rumble") == 1 and door.status.contains("real time") and door.status.contains(" of about 28 seconds"), "Door: it rumbles, and says it is in real time (%s)" % door.status)
		await suite.physics_frame
		frames[0] += 1
		steps[0] = maxf(steps[0], door.lowered - last)
		last = door.lowered
	var took: float = frames[0] / 60.0
	suite._assert(took >= 25.0 and took <= 30.0 and door.lowered == Door.DROP and door.state == Door.State.SHUT, "Door: in real time it took %.1f seconds" % took)
	suite._assert(_sounding("door_rumble") == 0 and _foot() < 0.01 and _foot() > 0.0, "Door: shut on the plates, and the rumble stops")
	suite._assert(leaf.material_overlay != null and is_equal_approx(door._shade.get_shader_parameter("drop"), Door.DROP), "Door: its light follows it down")
	await _tap(KEY_ESCAPE)
	await _check_closed("when shut")


func _check_bridge() -> void:
	await _open()
	await _tap(KEY_B)
	await _seconds(Door.BELL_SECONDS - 0.3)
	suite._assert(door.state == Door.State.WARNING and door.lowered == 0.0 and door.status.contains("bell"), "Door: the bridge rings for ten seconds before anything moves")
	await _seconds(1.2)
	suite._assert(door.state == Door.State.FALLING and door.lowered > 0.0 and door._lever.rotation.x == 0.0 and door._clutch.position != door._clutch_at,
		"Door: then the magnet frees the clutch, and the lever stays still")
	# Speed may change while it falls.
	await _tap(KEY_F)
	suite._assert(door.faster and door.status.contains("5 times faster") and _button("Speed").text.contains("5 times faster"), "Door: the faster replay says so")
	var frames := 0
	while door.state == Door.State.FALLING and frames < 1200:
		await suite.physics_frame
		frames += 1
	suite._assert(frames > 270 and frames < 370, "Door: five times faster, the rest takes %.1f seconds" % (frames / 60.0))
	# Replay raises it, and keeps the chosen speed.
	var camera := main.get_viewport().get_camera_3d() as Camera3D
	await _seconds(0.1)
	var shook: bool = absf(camera.v_offset) + absf(camera.h_offset) > 0.0 and door._dust.visible
	door.replay()
	await _seconds(Door.RAISE_SECONDS * 0.5)
	var half: float = door.lowered
	suite._assert(door.state == Door.State.RAISING and half > 0.6 and half < 1.4 and is_equal_approx(door._shaft.rotation.x, half / Door.PINION_RADIUS), "Door: Replay winds it up, and its pinions turn with the racks (%.2f m)" % half)
	await suite._until(func() -> bool: return door.state != Door.State.RAISING)
	suite._assert(door.lowered == 0.0 and door.state == Door.State.RAISED and door.faster and door.is_active, "Door: Replay raises it again")
	suite._assert(shook and camera.v_offset == 0.0 and camera.h_offset == 0.0 and not door._dust.visible, "Door: it lands with a jolt and dust, and both are gone")
	await _tap(KEY_F)
	await _tap(KEY_ESCAPE)
	await _check_closed("after the bridge closed it")


func _check_demo() -> void:
	await _open()
	door.play_captioned_demo()
	var ways := []
	var seen := func(_text: String) -> void:
		if door.state == Door.State.SHUT and door.from_bridge not in ways:
			ways.append(door.from_bridge)
	door.status_changed.connect(seen)
	suite._assert(door.speed_name() == "5 times faster", "Door: the demonstration is the faster replay, and says so")
	await suite._until(func() -> bool: return not door.demo_running)
	door.status_changed.disconnect(seen)
	suite._assert(ways == [false, true] and door.is_active and door.state == Door.State.SHUT and door.rate() == 1.0, "Door: the demonstration shuts it by lever, then from the bridge, and ends")
	await _tap(KEY_ESCAPE)
	await _check_closed("after the demonstration")


func _check_by_mouse() -> void:
	await _open()
	await _click(_button("Speed"))
	await _click(_button("Close from the bridge"))
	suite._assert(door.faster and door.state == Door.State.WARNING, "Door: the mouse works its buttons")
	await _click(_button("Pull the lever"))
	suite._assert(door.state == Door.State.FALLING and not door.from_bridge, "Door: a new way of closing starts from the top")
	await _click(_button("Speed"))
	await _click(_button("Step back"))
	await _check_closed("with the mouse")


# --- The visitor ---

func _check_visitor_in_the_way() -> void:
	# Starting from the doorway or beyond it moves the visitor back into the room.
	for start: Vector3 in [BEYOND, Vector3(2.7, 0.05, 8.2), Vector3(2.45, 0.05, 7.7)]:
		player.global_position = space.to_global(start)
		await suite._physics(4)
		main._start_interaction_by_id("watertight_door", main._find_hotspot_by_fact(ID))
		await suite._physics(4)
		var now := space.to_local(player.global_position)
		suite._assert(door.is_active and not door.is_way_blocked() and now.z < LEAF_FRONT - VISITOR_RADIUS and _is_free(), "Door: a visitor at %s is moved clear, to %s" % [start, now])
		main._on_exit_interaction()
		await suite._physics(4)
		suite._assert(await suite._walk_to(player, space.to_global(Vector3(2.7, 0.05, 4.5))), "Door: and walks away")

	# If anyone still gets there, the door waits.
	await _open()
	door.faster = true
	door.pull_lever()
	await _seconds(2.5)
	player.global_position = space.to_global(Vector3(2.7, 0.05, 8.2))
	await suite._physics(3)
	var held: float = door.lowered
	await _seconds(2.0)
	suite._assert(held > 0.2 and held < 1.5 and door.lowered == held and door.waiting and door.status.contains("waits") and _sounding("door_rumble") == 0, "Door: it waits at %.2f m while someone is in the doorway" % held)
	player.global_position = space.to_global(AT_DOOR)
	await suite._physics(20)
	suite._assert(door.lowered > held and not door.waiting, "Door: it goes on once the doorway is clear")
	door.faster = false
	await _tap(KEY_ESCAPE)
	await _check_closed("after waiting")


## Walks into the leaf at each height, and then out of the room's own door.
func _check_walking_at_every_height() -> void:
	for metres: float in [0.0, 0.2, 0.45, 1.0, 1.7, Door.DROP]:
		door.set_lowered(metres)
		player.global_position = space.to_global(Vector3(2.7, 0.05, 4.5))
		await suite._physics(4)
		var passes: bool = Door.DROP - metres > VISITOR_HEIGHT + 0.05
		# The top of the visitor's capsule is round, so it reaches a little under a high edge.
		var above := maxf(Door.DROP + 0.004 - metres - (VISITOR_HEIGHT - VISITOR_RADIUS), 0.0)
		var reach := sqrt(maxf(VISITOR_RADIUS * VISITOR_RADIUS - above * above, 0.0))
		var arrived: bool = await suite._walk_to(player, space.to_global(BEYOND))
		var deepest := space.to_local(player.global_position)
		var back: bool = await suite._walk_to(player, space.to_global(AT_DOOR))
		back = back and await suite._walk_to(player, space.to_global(Vector3(2.7, 0.05, 4.5)))
		suite._assert(arrived == passes and back and (passes or deepest.z <= LEAF_FRONT - reach + 0.03) and absf(deepest.y) < 0.1,
			"Door: lowered %.2f m it %s a visitor, who walks back (z %.2f)" % [metres, "lets through" if passes else "stops", deepest.z])
	# The way out never depends on this door.
	door.set_lowered(Door.DROP)
	var out: bool = await suite._walk_to(player, space.to_global(Vector3(0, 0.05, 4.5)))
	out = out and await suite._walk_to(player, space.to_global(AT_EXIT))
	await suite._physics(8)
	player.set_look_angles(0.0, 0.0)
	await suite._physics(8)
	var target: Node = player.get_selected_target()
	suite._assert(out and target != null and target.is_in_group("door_portal") and target.is_exit_door, "Door: the room's exit is reached with the watertight door shut")
	door.set_lowered(0.0)


func _close_at_every_stage() -> void:
	var stages := {
		"in the same frame": func() -> void: pass,
		"as the lever moves": func() -> void:
			door.pull_lever()
			await _seconds(0.2),
		"during the slow fall": func() -> void:
			door.pull_lever()
			await _seconds(3.0),
		"during the bell": func() -> void:
			door.close_from_bridge()
			await _seconds(3.0),
		"as it is wound up": func() -> void:
			door.faster = true
			door.pull_lever()
			await _seconds(4.0)
			door.pull_lever()
			await _seconds(0.5)
			suite._assert(door.state == Door.State.RAISING, "Door: a second pull winds it up first")
			door.faster = false,
		"just after it lands": func() -> void:
			door.pull_lever()
			await _seconds(1.0)
			door._fall_time = Door.FALL_SECONDS - 0.02
			await suite._until(func() -> bool: return door.state == Door.State.SHUT)
			await suite._physics(4),
		"in the free fall": func() -> void:
			door.pull_lever()
			await _seconds(1.0)
			door._fall_time = Door.FALL_SECONDS - 0.15
			await suite._physics(2),
		"early in the demonstration": func() -> void:
			door.play_captioned_demo()
			await _seconds(2.0),
		"between the demonstration's halves": func() -> void:
			door.play_captioned_demo()
			await suite._until(func() -> bool: return door.state == Door.State.SHUT)
			await _seconds(2.7),
	}
	for stage: String in stages:
		await _open()
		await stages[stage].call()
		main._on_exit_interaction()
		await _check_closed(stage)
	await _seconds(11.0)
	await _check_closed("and waiting")


## The map ends the activity, and the door is open on the next visit.
func _check_leaving() -> void:
	await _open()
	await _tap(KEY_L)
	await _seconds(3.0)
	var there: bool = await main.interior_manager.travel_to_location("boat_deck", false, true)
	suite._assert(there and main._active_interaction == null and _sounding("door_") == 0 and main.camera_rig.get_mode_name() == "first_person", "Door: travelling away mid-fall ends it in silence")
	there = await main.interior_manager.travel_to_location(LOCATION, false, true)
	_set_up(suite, main, main.interior_manager.active_space)
	await _check_closed("by leaving the ship's boiler room")
	player.global_position = space.to_global(Vector3(2.7, 0.05, 4.5))
	await suite._physics(4)
	suite._assert(there and await suite._walk_to(player, space.to_global(BEYOND)), "Door: it is open again when the visitor returns")


func _check_text_sizes() -> void:
	var was: float = state.get_setting("text_scale", 1.0)
	# Without a display the window has another shape, so give it the shape of a real one.
	var window: Vector2i = suite.root.size
	suite.root.size = Vector2i(1920, 1080)
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		await _open()
		door.set_lowered(Door.DROP)
		await _seconds(0.6)
		var overlay: Control = main._overlays[door]
		var camera := main.get_viewport().get_camera_3d() as Camera3D
		var box := overlay.get_global_rect()
		var lever: Vector2 = camera.unproject_position(door._lever.global_position)
		var foot: Vector2 = camera.unproject_position(leaf.global_position)
		suite._assert(box.position.y > lever.y and box.position.y > foot.y and overlay.get_viewport_rect().encloses(box),
			"Door: at %d%% text the panel is on screen, below the lever and the falling door (%.0f, %.0f, %.0f)" % [size * 100, box.position.y, lever.y, foot.y])
		await _tap(KEY_ESCAPE)
	suite.root.size = window
	state.set_setting("text_scale", was, false)


func _check_closed(how: String) -> void:
	await suite.process_frame
	await suite.physics_frame
	suite._assert(not door.is_active and door.state == Door.State.RAISED and door.lowered == 0.0 and is_equal_approx(_foot(), 2.06) and leaf.material_overlay == null
		and door._lever.rotation.x == 0.0 and door._clutch.position == door._clutch_at and not door.is_physics_processing() and _sounding("door_") == 0
		and main._active_interaction == null and main.camera_rig.get_mode_name() == "first_person" and main.camera_rig.get_active_camera_count() == 1
		and not player.controls_locked, "Door: closing %s leaves it raised, silent, with one camera" % how)


# --- Tools ---

## Walks up, looks at the marker and presses E.
func _open() -> void:
	var marker: Node3D = main._find_hotspot_by_fact(ID)
	player.global_position = space.to_global(AT_DOOR)
	await suite._physics(4)
	var way: Vector3 = marker.get_approach_position() - player.head.global_position
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)
	await _tap(KEY_E)


## Height of the leaf's lower edge.
func _foot() -> float:
	return space.to_local(leaf.global_position).y


## The visitor's body touches nothing where it stands.
func _is_free() -> bool:
	return not player.test_move(player.global_transform.translated(Vector3.UP * 0.02), Vector3.ZERO)


func _seconds(count: float) -> void:
	await suite._physics(roundi(count * 60.0))


func _sounding(key: String) -> int:
	return suite.root.get_node("AudioManager").find_children("*", "AudioStreamPlayer", true, false).filter(func(p: AudioStreamPlayer) -> bool:
		return p.playing and p.stream != null and p.stream.resource_path.get_file().begins_with(key) and not p.stream.resource_path.contains("door_wood")).size()


func _button(text: String) -> Button:
	return main._overlays[door].find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text.begins_with(text))[0]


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


func _click(button: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = suite.root.get_final_transform() * button.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = down
		Input.parse_input_event(event)
		await suite.process_frame
	await suite.process_frame


## Photographs the door in use at several heights, and its story.
func capture(tool: SceneTree, main_scene: Node, room: Node3D, time: String) -> void:
	_set_up(tool, main_scene, room)
	await tool._settle(70) # By day the room reflects the sky for a moment after arrival.
	for size: float in [1.0, 1.3]:
		state.set_setting("text_scale", size, false)
		player.global_position = space.to_global(AT_DOOR)
		main._start_interaction_by_id("watertight_door", main._find_hotspot_by_fact(ID))
		await tool._settle(24)
		if size == 1.0:
			await tool._capture("door_open_%s" % time)
		for metres: float in [1.0, Door.DROP] if size == 1.0 else [1.5]:
			door.state = Door.State.FALLING
			door._lever.rotation.x = Door.LEVER_PULLED
			door.set_lowered(metres)
			door._show_state()
			await tool._settle(24)
			await tool._capture("door_%d_%d_%s" % [metres * 100, size * 100, time])
		main._on_exit_interaction()
		main._open_dossier_for_fact(ID, main._find_hotspot_by_fact(ID))
		var panel: Control = main.dossier_panel
		for item in panel._items.size():
			panel._toggle_media_view()
			await tool._settle(16)
			if size == 1.0 or item == 0:
				await tool._capture("door_story_%d_%d_%s" % [item, size * 100, time])
		panel.close_dossier()
	state.set_setting("text_scale", 1.0, false)
	# The shut door as a visitor would see it on foot, which the game itself never shows.
	main.get_node("UILayer").hide()
	player.set_physics_process(false)
	for metres: float in [1.0, Door.DROP]:
		door.set_lowered(metres)
		for view: Array in [["far", Vector3(2.7, 0.05, 5.4), 180, -10], ["near", Vector3(2.55, 0.05, 6.6), 180, -22]]:
			player.global_position = space.to_global(view[1])
			player.set_look_angles(deg_to_rad(view[2]), deg_to_rad(view[3]))
			await tool._settle(24)
			await tool._capture("door_%s_%d_%s" % [view[0], metres * 100, time])
	door.set_lowered(0.0)
	player.set_physics_process(true)
