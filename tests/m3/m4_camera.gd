extends "res://tests/fixtures/f16_follower.gd"

## The visitor's own movement, the ship view, the changes between cameras and the ship's motion,
## measured frame by frame.
## Run alone:  godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_camera

const LOCATION := "boat_deck"
const VIEWS := [["arrival", Vector3(8.1, 18.08, -62.5), 18, -4]]
const OPEN_DECK := Vector3(7.8, 17.92, -51.8)
## Every outside stair on the starboard side: x, then z and floor height at the foot and the head.
const STAIRS := {
	"forecastle": [7.40, -90.9, 10.55, -97.4, 13.64], "forward well, lower": [9.42, -82.0, 10.20, -85.2, 12.25],
	"boat deck aft": [6.80, 81.2, 15.04, 74.9, 17.86], "aft well, upper": [9.00, 91.2, 11.70, 86.0, 15.15],
	"poop": [9.60, 97.0, 9.85, 103.4, 12.81], "docking bridge": [5.20, 118.0, 13.34, 123.6, 16.5],
}

var rig: Node
var orbit: Node3D
var cam: Camera3D
var _cameras_wrong := 0
var _frames_watched := 0


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	rig = main.camera_rig
	orbit = main.orbit_rig
	cam = player.camera
	var kept: Dictionary = state.settings.duplicate(true)
	_motion(true, false)
	suite.process_frame.connect(_watch_cameras)
	await _stand(OPEN_DECK, 0.0)
	await _check_mouse()
	await _check_speed()
	await _check_steps()
	await _check_stairs()
	await _check_ship()
	await _check_orbit()
	await _check_transfers()
	suite.process_frame.disconnect(_watch_cameras)
	suite._assert(_cameras_wrong == 0, "One camera was active in each of %d frames" % _frames_watched)
	await _check_cost()
	state.settings = kept
	state.settings_changed.emit()
	await rooms.travel_to_location("boat_deck", false, true)


func _motion(walking: bool, reduced: bool) -> void:
	state.settings["reduced_motion"] = reduced
	state.settings["head_bob"] = walking


func _watch_cameras() -> void:
	_frames_watched += 1
	var active := main.find_children("*", "Camera3D", true, false).filter(func(c: Camera3D) -> bool: return c.current and c.get_viewport() == main.get_viewport())
	if active.size() != 1:
		_cameras_wrong += 1


func _stand(at: Vector3, yaw: float) -> void:
	await rooms.travel_to_exterior_point("boat_deck", at, yaw, false, true)
	await suite._physics(20)


func _hold(action: String, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _pace() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


func _check_mouse() -> void:
	var yaw := cam.global_rotation.y
	player.apply_mouse_look(Vector2(100.0, 0.0))
	var turned := angle_difference(cam.global_rotation.y, yaw)
	suite._assert(is_equal_approx(turned, 100.0 * float(state.get_setting("mouse_sensitivity", 0.0024))), "The view turns with the mouse in the same instant, by %.3f" % turned)
	yaw = cam.global_rotation.y
	await suite._physics(10)
	suite._assert(is_equal_approx(cam.global_rotation.y, yaw), "And does not run on")
	var turns := []
	for strength: float in [0.5, 1.0]:
		yaw = player.rotation.y
		Input.action_press("look_left", strength)
		for i in 30:
			await suite.process_frame
		Input.action_release("look_left")
		turns.append(angle_difference(yaw, player.rotation.y))
	suite._assert(turns[0] > 0.0 and turns[0] < turns[1] * 0.35, "Half a push of the stick turns %.0f%% as fast as a whole one" % (100.0 * turns[0] / turns[1]))
	player.set_look_angles(0.0, 0.0)


func _check_speed() -> void:
	for speed: float in [player.WALK_SPEED, player.BRISK_SPEED]:
		await _stand(OPEN_DECK, 0.0)
		_hold("sprint", speed > 5.0)
		_hold("move_forward", true)
		var ticks := 0
		var first := 0.0
		while _pace() < speed - 0.01 and ticks < 60:
			await suite.physics_frame
			ticks += 1
			if first == 0.0:
				first = _pace()
		await suite._physics(20)
		var top := _pace()
		var from := player.global_position
		_hold("move_forward", false)
		_hold("sprint", false)
		await suite._physics(20)
		var slide := _flat_distance(from, player.global_position)
		suite._assert(ticks <= 10 and first < speed * 0.4 and is_equal_approx(top, speed), "%.1f m/s is reached in %d steps of 1/60 s, and is not exceeded" % [speed, ticks])
		suite._assert(_pace() == 0.0 and slide < 0.65, "And the visitor stops within %.2f m" % slide)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Returns [deepest dip, furthest sway, footfalls, greatest distance in ticks from a footfall to the lowest point, widest view].
func _walk_and_measure(brisk: bool) -> Array:
	var audio := suite.root.get_node("AudioManager")
	await _stand(OPEN_DECK, 0.0)
	_hold("sprint", brisk)
	_hold("move_forward", true)
	await suite._physics(32)
	var dips: Array[float] = []
	var falls: Array[int] = []
	var sway := 0.0
	var toggle: int = audio._last_step
	var fov := 0.0
	for i in 90:
		await suite.physics_frame
		dips.append(player._eye_offset.y)
		sway = maxf(sway, absf(player._eye_offset.x))
		fov = maxf(fov, cam.fov)
		if audio._last_step != toggle:
			toggle = audio._last_step
			falls.append(i)
	_hold("move_forward", false)
	_hold("sprint", false)
	var off := 0
	for at in falls:
		if at < 8 or at > 81:
			continue
		var low := at
		for j in range(at - 8, at + 9):
			if dips[j] < dips[low] - 0.00001:
				low = j
		off = maxi(off, absi(low - at))
	await suite._physics(24)
	return [-dips.min(), sway, falls.size(), off, fov]


func _check_steps() -> void:
	await suite._physics(40)
	var base := cam.fov
	for brisk: bool in [false, true]:
		var got := await _walk_and_measure(brisk)
		suite._assert(got[2] >= 3 and got[3] <= 1, "%d footfalls, each heard at the lowest point of the dip (at most %d tick away)" % [got[2], got[3]])
		suite._assert(got[0] > 0.01 and got[0] < 0.04 and got[1] > 0.004 and got[1] < 0.015, "The eye dips %.1f cm and sways %.1f cm" % [got[0] * 100.0, got[1] * 100.0])
		suite._assert(is_equal_approx(got[4], base + (player.BRISK_FOV if brisk else 0.0)), "The view is %.1f degrees wide" % got[4])
	suite._assert(player._eye_offset == Vector3.ZERO, "At rest the eye is back in its place %s" % player._eye_offset)
	_motion(false, false)
	var off := await _walk_and_measure(true)
	suite._assert(off[0] < 0.005 and off[1] == 0.0 and off[2] >= 3, "Walking motion off: no dip or sway, and footsteps are still heard")
	_motion(false, true)
	off = await _walk_and_measure(true)
	suite._assert(absf(off[0]) == 0.0 and off[1] == 0.0 and is_equal_approx(off[4], base), "Reduced motion: no dip, sway, settling or wider view")
	_motion(true, false)


func _check_stairs() -> void:
	for id: String in STAIRS:
		var s: Array = STAIRS[id]
		var worst := {}
		for soft: bool in [false, true]:
			_motion(false, not soft)
			for up: bool in [true, false]:
				var from := Vector3(s[0], s[2] if up else s[4], s[1] if up else s[3])
				var to := Vector3(s[0], s[4] if up else s[2], s[3] if up else s[1])
				await _stand(from + Vector3.UP * 0.05, 0.0 if to.z < from.z else 180.0)
				_hold("move_forward", true)
				var before: float = player.head.global_position.y + player._eye_offset.y
				var speed := 0.0
				for i in 170:
					await suite.physics_frame
					var y: float = player.head.global_position.y + player._eye_offset.y
					worst[[soft, "step"]] = maxf(worst.get([soft, "step"], 0.0), absf(y - before))
					if absf(y - before - speed) > worst.get([soft, "jolt"], 0.0):
						worst[[soft, "jolt"]] = absf(y - before - speed)
						worst["at"] = [up, i, player.global_position, player._eye_y - player._feet_y]
					speed = y - before
					before = y
					if absf(player.global_position.z - to.z) < 0.2:
						break
				_hold("move_forward", false)
				if absf(player.global_position.z - to.z) > 1.5 or absf(player.global_position.y - to.y) > 0.8:
					worst["missed"] = [up, player.global_position]
		suite._assert(not worst.has("missed") and worst[[true, "step"]] < 0.085 and worst[[true, "jolt"]] < worst[[false, "jolt"]] * 0.7,
			"%s: the eye rises at most %.1f cm a frame, and changes by %.1f cm instead of %.1f %s" % [id, worst[[true, "step"]] * 100.0, worst[[true, "jolt"]] * 100.0, worst[[false, "jolt"]] * 100.0, worst.get("missed", worst["at"])])
	_motion(true, false)


func _tilt() -> float:
	return rad_to_deg((player.head.global_basis.inverse() * cam.global_basis).get_rotation_quaternion().get_angle())


func _check_ship() -> void:
	await _stand(OPEN_DECK, 0.0)
	suite._assert(not player.ship_motion.enabled and _tilt() < 0.001, "The ship is still in tests, captures and benchmarks")
	player.ship_motion.enabled = true
	var most := 0.0
	var fastest := 0.0
	var before := cam.global_basis
	for i in 3600:
		await suite.process_frame
		var now := cam.global_basis
		most = maxf(most, _tilt())
		fastest = maxf(fastest, rad_to_deg(maxf(before.y.distance_to(now.y), before.z.distance_to(now.z))) * 60.0)
		before = now
	suite._assert(most > 0.1 and most < 0.35 and fastest < 0.15, "In a minute the view tilts at most %.2f degrees, at %.2f degrees a second" % [most, fastest])
	player.set_controls_locked(true)
	await suite.create_timer(1.7).timeout
	suite._assert(_tilt() < 0.001, "It is still while a page or an activity is open")
	player.set_controls_locked(false)
	_motion(false, false)
	await suite.create_timer(1.7).timeout
	suite._assert(_tilt() < 0.001, "Walking motion off: the ship is still")
	_motion(true, false)
	player.ship_motion.enabled = false
	await suite.create_timer(1.7).timeout


func _check_orbit() -> void:
	await rig.enter_orbit(true)
	var kept := [orbit.yaw_deg, orbit.pitch_deg, orbit.distance]
	# Turning by key: starts gently, runs out gently.
	var yaw: float = orbit.yaw_deg
	Input.action_press("look_left")
	await suite.process_frame
	await suite.process_frame
	var first := absf(angle_difference(deg_to_rad(yaw), deg_to_rad(orbit.yaw_deg)))
	for i in 40:
		await suite.process_frame
	yaw = orbit.yaw_deg
	await suite.process_frame
	var full := absf(angle_difference(deg_to_rad(yaw), deg_to_rad(orbit.yaw_deg)))
	Input.action_release("look_left")
	yaw = orbit.yaw_deg
	for i in 90:
		await suite.process_frame
	var run_on := rad_to_deg(absf(angle_difference(deg_to_rad(yaw), deg_to_rad(orbit.yaw_deg))))
	suite._assert(first < full * 0.5 and run_on > 2.0 and run_on < 15.0 and orbit._spin == Vector2.ZERO, "The ship view gathers speed, and runs on %.1f degrees" % run_on)
	# In the hand.
	_button(true)
	yaw = orbit.yaw_deg
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(40.0, 0.0)
	orbit.handle_input(move)
	suite._assert(is_equal_approx(angle_difference(deg_to_rad(orbit.yaw_deg), deg_to_rad(yaw)), deg_to_rad(10.0)), "A drag turns it at once")
	for i in 30:
		await suite.process_frame
	_button(false)
	yaw = orbit.yaw_deg
	for i in 10:
		await suite.process_frame
	suite._assert(absf(orbit.yaw_deg - yaw) < 0.1, "Let go at rest, it stays")
	# Everywhere, as near as it goes.
	orbit.distance = orbit.min_distance
	var lowest := INF
	var inside := 0
	var jump := 0.0
	var last := Vector3.INF
	var hull := _solid_boxes()
	var hits := {}
	for pitch in range(-4, 69, 4):
		for turn in 180:
			orbit.yaw_deg = turn * 2.0
			orbit.pitch_deg = pitch
			orbit._update_transform()
			var at: Vector3 = orbit.camera.global_position
			lowest = minf(lowest, at.y)
			inside += int(orbit.is_in_ship(at))
			for part: String in hull:
				if (hull[part] as AABB).grow(1.0).has_point(at):
					hits[part] = [turn * 2, pitch]
			if turn > 0:
				jump = maxf(jump, at.distance_to(last))
			last = at
	suite._assert(lowest > 3.9 and inside == 0 and hits.is_empty(), "Nearest, from every side: never below %.1f m, or in any of %d parts of the ship %s" % [lowest, hull.size(), hits])
	suite._assert(jump < 14.0, "And it slides round without a jump (at most %.1f m for 2 degrees)" % jump)
	# Zoom.
	orbit.distance = 202.0
	orbit._update_transform()
	orbit.zoom_by(-14.0)
	await suite.process_frame
	await suite.process_frame
	var part_way: float = orbit._shown_distance
	for i in 100:
		await suite.process_frame
	suite._assert(part_way > 189.0 and part_way < 202.0 and is_equal_approx(orbit._shown_distance, 188.0), "The zoom eases to its place")
	orbit.yaw_deg = kept[0]
	orbit.pitch_deg = kept[1]
	orbit.distance = kept[2]
	orbit._update_transform()
	await rig.exit_orbit(true)
	main.input_router.sync_controls()


func _button(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	orbit.handle_input(event)


## Boxes round the parts of the ship, but not round the sea of long thin things such as stays.
func _solid_boxes() -> Dictionary:
	var out := {}
	for mesh: MeshInstance3D in main.ship_root.get_node("ExteriorVisualSlot").find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		if box.size.x < 32.0 and box.size.y < 32.0:
			out[String(mesh.name)] = box
	return out


func _check_transfers() -> void:
	# To the ship view and back, on deck and from a room.
	for place: String in ["boat_deck", "marconi_room"]:
		await rooms.travel_to_location(place, false, true)
		var seen: Array[String] = [main.get_viewport().get_camera_3d().name]
		var in_light := []
		var watch := func() -> void:
			var active: String = main.get_viewport().get_camera_3d().name
			if active != seen.back() and rig._veil.color.a < 0.8:
				in_light.append(active)
			seen.append(active)
		suite.process_frame.connect(watch)
		main.input_router.set_process_input(true)
		rig.toggle_orbit()
		await suite._until(func() -> bool: return rig.get_mode_name() == "orbit" and rig._veil.color.a == 0.0)
		rig.toggle_orbit()
		await suite._until(func() -> bool: return rig.get_mode_name() == "first_person" and rig._veil.color.a == 0.0)
		suite.process_frame.disconnect(watch)
		suite._assert(in_light.is_empty() and "OrbitCamera" in seen and not player.controls_locked, "%s: the ship view comes and goes behind a dark moment, and the visitor is free after it" % place)
	# To every story and back.
	var flown := 0
	var covered := 0
	var wrong := []
	for place: String in ["bow", "bridge", "boat_deck", "promenade", "stern", "marconi_room", "grand_staircase", "cafe_parisien", "boiler_room", "swimming_bath", "second_class_library", "third_class_general_room"]:
		await rooms.travel_to_location(place, false, true)
		await suite._physics(40)
		for hotspot: Node in suite.get_nodes_in_group("fact_hotspot"):
			if not hotspot.is_visible_in_tree() or bool(hotspot.is_interior_target()) != rooms.is_indoors:
				continue
			var way: Vector3 = hotspot.get_approach_position() - player.head.global_position
			if way.length() > 9.0:
				continue
			var kind := await _visit(hotspot, wrong)
			flown += int(kind == "flown")
			covered += int(kind == "covered")
	suite._assert(flown > 0 and wrong.is_empty(), "%d stories are flown to and back with nothing in the way, and %d are reached behind a dark moment %s" % [flown, covered, wrong])
	# Reduced motion: a cut.
	_motion(false, true)
	rig.enter_inspect_focus(player.head.global_position + Vector3(0.0, 0.3, 0.0), player.head.global_position + Vector3(0.0, 0.3, -1.0), player.collision_mask)
	rig.exit_inspect_focus()
	await suite.process_frame
	suite._assert(cam.global_position.is_equal_approx(player.head.global_position) and rig._veil.color.a == 0.0, "Reduced motion: straight there and straight back")
	_motion(true, false)


func _visit(hotspot: Node, wrong: Array) -> String:
	var fov := cam.fov
	rig.enter_inspect_focus(hotspot.get_camera_pose_position(), hotspot.get_focus_target_position(), player.collision_mask)
	if not rig._inspect_cam.current:
		rig.exit_inspect_focus()
		return "own eyes"
	var dark: bool = rig._veil_goal > 0.0
	for back: bool in [false, true]:
		if back:
			rig.exit_inspect_focus()
			if not cam.current or player.controls_locked:
				wrong.append("%s: not free at once" % hotspot.name)
		var last: Vector3 = main.get_viewport().get_camera_3d().global_position
		for i in 60:
			await suite.process_frame
			var now: Vector3 = main.get_viewport().get_camera_3d().global_position
			if rig._veil.color.a < 0.8 and now.distance_to(last) > 0.02 and not rig.is_way_clear(last, now, player.collision_mask):
				wrong.append("%s: through something at %s" % [hotspot.name, now])
			if rig._veil.color.a < 0.8 and now.distance_to(last) > 0.6:
				wrong.append("%s: jumped %.1f m" % [hotspot.name, now.distance_to(last)])
			last = now
	if cam.global_position.distance_to(player.head.global_position + player._eye_offset) > 0.001 or not is_equal_approx(cam.fov, fov):
		wrong.append("%s: not home again" % hotspot.name)
	return "covered" if dark else "flown"


func _check_cost() -> void:
	player.ship_motion.enabled = true
	var began := Time.get_ticks_usec()
	for i in 2000:
		player._place_camera(0.0001)
		player._take_steps(0.0001, true, true)
		player._settle(0.0001)
	var walk := (Time.get_ticks_usec() - began) / 2000.0
	began = Time.get_ticks_usec()
	for i in 500:
		orbit._place()
	var ship := (Time.get_ticks_usec() - began) / 500.0
	player.ship_motion.enabled = false
	player.set_physics_layer_mode(player.is_interior_mode)
	suite._assert(walk < 100.0 and ship < 100.0, "The motion costs %.0f microseconds a frame, the ship view %.0f" % [walk, ship])
