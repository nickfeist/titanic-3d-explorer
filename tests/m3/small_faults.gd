extends "res://tests/fixtures/f23_visit.gd"

## Faults found by the whole-game checks, so that they do not come back.


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	await _check_late_highlight()
	await _check_reflections()
	await _check_neighbours()
	await _check_solid()
	await _check_wheelhouse()
	_check_arrow()
	state.reset_progress()


## A route's stop is marked in a room that loads after the route starts.
func _check_late_highlight() -> void:
	state.reset_progress()
	state.start_route("three_classes")
	await rooms.travel_to_location("grand_staircase", false, true)
	var on := []
	for marker: Node in suite.get_nodes_in_group("fact_hotspot"):
		if marker._is_route_target:
			on.append(marker.fact_id)
	suite._assert(on == ["staircase_first_class_access"], "The route's first stop is marked in a room loaded later %s" % [on])
	state.clear_route()
	suite._assert(not main._find_hotspot_by_fact("staircase_first_class_access")._is_route_target, "It is unmarked when the route ends")


## A room without daylight mirrored the blue sky until its probes were ready.
func _check_reflections() -> void:
	var atmosphere: Node = main.get_node("AtmosphereController")
	var env: Environment = atmosphere._env
	await rooms.travel_to_location("second_class", false, true)
	var probes: Array = atmosphere._probes.duplicate()
	var previous: Node3D = rooms.active_interior_instance
	db.locations_by_id["f23_blocked"] = db.get_location("second_class").duplicate(true)
	db.locations_by_id["f23_blocked"].merge({"id": "f23_blocked", "scene_path": "res://tests/fixtures/f01_blocked_room.tscn"}, true)
	var went: bool = await rooms.travel_to_location("f23_blocked", false, true)
	db.locations_by_id.erase("f23_blocked")
	suite._assert(not went and rooms.active_interior_instance == previous and atmosphere._probes == probes
		and probes.all(func(p: ReflectionProbe) -> bool: return p.is_inside_tree()), "A room keeps its %d reflections after a failed journey" % probes.size())
	var sky := {"second_class": env.reflected_light_source}
	await rooms.travel_to_location("boiler_room", false, true)
	sky["boiler_room"] = env.reflected_light_source
	await main.camera_rig.enter_orbit(true)
	sky["ship view"] = env.reflected_light_source
	await main.camera_rig.exit_orbit(true)
	sky["back"] = env.reflected_light_source
	await rooms.exit_current_interior(false, true)
	sky["deck"] = env.reflected_light_source
	var none := Environment.REFLECTION_SOURCE_DISABLED
	var bg := Environment.REFLECTION_SOURCE_BG
	suite._assert(sky == {"second_class": bg, "boiler_room": none, "ship view": bg, "back": none, "deck": bg}, "Only the Boiler Room never mirrors the sky %s" % [sky])


## The marker in the middle of the view is chosen, whichever was chosen before.
func _check_neighbours() -> void:
	await rooms.travel_to_location("marconi_room", false, true)
	var key: Node = main._find_hotspot_by_fact("marconi_distress_calls")
	var ice: Node = main._find_hotspot_by_fact("marconi_ice_warnings")
	player.global_position = _world(Vector3(0.0, 0.0, 0.193))
	var wrong := []
	for pair: Array in [[key, ice], [ice, key]]:
		player._set_selected_target(pair[1])
		await _look(pair[0].get_approach_position())
		if player.get_selected_target() != pair[0]:
			wrong.append(pair[0].fact_id)
	suite._assert(wrong.is_empty(), "Side by side, the marker looked at is the one chosen %s" % [wrong])
	await rooms.travel_to_location("boat_deck", false, true)


## The anchor's head stops a visitor, its chain does not, and nobody's eye enters the mast.
func _check_solid() -> void:
	await rooms.travel_to_location("bow", false, true)
	await _put(Vector3(0.0, 15.75, -128.4))
	await _push(Vector3(0.0, 0, -134.0), 60)
	suite._assert(player.is_on_floor() and player.global_position.z > -129.8, "The anchor's head is solid: stopped at %s" % player.global_position)
	await _put(Vector3(2.0, 15.7, -126.0))
	suite._assert(await _walk_straight(Vector3(-2.0, 15.5, -126.0)), "The chain on the open deck can be crossed: at %s" % player.global_position)
	await rooms.travel_to_location("crows_nest", false, true)
	var nearest := INF
	for from: Vector3 in [Vector3(0, 28.47, -90.4), Vector3(0, 28.47, -89.3), Vector3(0.52, 28.47, -89.9), Vector3(-0.52, 28.47, -89.9)]:
		await _put(from)
		for i in 60:
			await _push(Vector3(0, 0, -89.89) * 2.0 - Vector3(from.x, 0, from.z), 1)
			var eye: Vector3 = player.head.global_position
			nearest = minf(nearest, Vector2(eye.x, eye.z + 89.88).length())
	suite._assert(nearest > 0.38, "The eye stays outside the mast, which is 0.37 m from its middle: %.2f m" % nearest)
	# Round it, and back.
	var round_ok := true
	await _put(Vector3(0, 28.47, -90.4))
	for side: float in [0.52, -0.52]:
		for at: Vector3 in [Vector3(side, 0, -90.4), Vector3(side, 0, -89.3), Vector3(0, 0, -89.3), Vector3(side, 0, -89.3), Vector3(side, 0, -90.4), Vector3(0, 0, -90.4)]:
			round_ok = await _walk_straight(at) and round_ok
	suite._assert(round_ok, "A visitor can walk round the mast on both sides: at %s" % player.global_position)


func _put(at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	await suite._physics(20)


func _push(to: Vector3, frames: int) -> void:
	var way := to - player.global_position
	player.set_look_angles(atan2(-way.x, -way.z), 0.0)
	_forward(true, false)
	await suite._physics(frames)
	_forward(false, false)


## From where the map lands on the Bridge, the way to the port side goes round the wheelhouse.
func _check_wheelhouse() -> void:
	await rooms.travel_to_location("bridge", false, true)
	guide.to_story("bridge_steering_gear")
	await suite._physics(20)
	var first: Dictionary = guide.pointer()
	suite._assert(guide._is_clear(guide._position(), first["at"]), "The first way from the Bridge is open: to %s" % first["at"])
	guide.stop()


## Both parts of the pointer's arrow can be filled at every angle, so it never vanishes.
func _check_arrow() -> void:
	var shape: Array[Vector2] = GuidePointer.Arrow.SHAPE
	var failed := []
	for i in 3600:
		var points := PackedVector2Array()
		for p in shape:
			points.append(Vector2(22, 22) + p.rotated(i * TAU / 3600.0) * 22.0)
		for part: PackedVector2Array in GuidePointer.Arrow.FACES.map(func(face: Array) -> PackedVector2Array: return PackedVector2Array(face.map(func(at: int) -> Vector2: return points[at]))):
			if Geometry2D.triangulate_polygon(part).is_empty():
				failed.append(i)
	suite._assert(failed.is_empty(), "The pointer's arrow can be drawn at every angle %s" % [failed])
