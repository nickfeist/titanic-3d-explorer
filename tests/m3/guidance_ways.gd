extends "res://tests/fixtures/f16_follower.gd"

## Every walk and door in data/walkways.json, tried on foot.


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	Engine.time_scale = 6.0 # Six steps of physics for each frame, to save time.
	await _check_ways()
	Engine.time_scale = 1.0


# --- The ways themselves ---

## Walks each way in both directions, and checks each door against the real one.
func _check_ways() -> void:
	var by_place := {}
	for walk: Dictionary in guide._walks:
		by_place.get_or_add(guide._nodes[walk["a"]]["place"], []).append(walk)
	var stuck: Array[String] = []
	var walked := 0
	for place: String in by_place:
		await _go_to_space(place)
		for walk: Dictionary in by_place[place]:
			for ends: Array in [[walk["a"], walk["b"]], [walk["b"], walk["a"]]]:
				player.global_position = _world(guide._nodes[ends[0]]["at"]) + Vector3.UP * 0.05
				player.velocity = Vector3.ZERO
				await suite._physics(3)
				var to := _world(guide._nodes[ends[1]]["at"])
				if not await _walk_straight(to) or absf(player.global_position.y - to.y) > 0.35:
					stuck.append("%s to %s: stopped at %s" % [ends[0], ends[1], player.global_position])
				walked += 1
	suite._assert(walked > 250 and stuck.is_empty(), "All %d ways can be walked %s" % [walked, stuck])

	# Doors: the plate says what the directions say, and the door is in reach of its node.
	var wrong: Array[String] = []
	for door: Dictionary in guide._doors:
		await _go_to_space(guide._nodes[door["from"]]["place"])
		var portal := guide._portal(door["portal"])
		if portal == null:
			wrong.append("%s is missing" % door["portal"])
			continue
		var plate: String = portal.plaque_text.replace(" ", "")
		if not str(door["say"]).replace(" ", "").contains(plate):
			wrong.append("%s says %s" % [door["portal"], portal.plaque_text])
		player.global_position = _world(guide._nodes[door["from"]]["at"]) + Vector3.UP * 0.05
		await suite._physics(4)
		await _look(portal.get_approach_position())
		if player.get_selected_target() != portal:
			wrong.append("%s is out of reach of %s" % [door["portal"], door["from"]])
			continue
		await _use()
		var here: Vector3 = guide._position()
		if guide._here() != guide._nodes[door["to"]]["place"] or here.distance_to(guide._nodes[door["to"]]["at"]) > 1.2:
			wrong.append("%s leads to %s, %s" % [door["portal"], guide._here(), here])
	suite._assert(wrong.is_empty(), "All %d doors are where the directions say, and marked as they say %s" % [guide._doors.size(), wrong])


func _go_to_space(place: String) -> void:
	if place == Guide.SHIP:
		if rooms.is_indoors:
			await rooms.exit_current_interior(false, true)
		return
	if guide._here() == place:
		return
	var zone := place.get_slice("/", 0)
	if rooms.active_interior_id != zone:
		await rooms.travel_to_location(zone, false, true)
	if guide._here() != place:
		for door: Dictionary in guide._doors:
			if guide._nodes[door["to"]]["place"] == place and guide._nodes[door["from"]]["place"] == guide._here():
				await rooms.travel_within_interior(guide._portal(door["portal"]).target_marker, "", "", true)
	suite._assert(guide._here() == place, "%s can be reached" % place)


func _world(at: Vector3) -> Vector3:
	return guide._space().to_global(at) if rooms.is_indoors else at
