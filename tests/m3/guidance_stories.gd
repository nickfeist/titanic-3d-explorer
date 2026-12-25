extends "res://tests/fixtures/f16_follower.gd"

## The way to every story and place, following the pointer alone. Stories come from the
## data, so new ones are walked to without a change here.


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	_set_up(tests, main_scene)
	await _check_every_story()
	await _check_every_place()
	await _check_odd_corners()


# --- Following the pointer ---

func _check_every_story() -> void:
	await rooms.travel_to_location("boat_deck", false, true)
	state.clear_route()
	var lost: Array[String] = []
	var ids: Array = db.facts_order.duplicate()
	for id: String in ids:
		state.discovered_facts.erase(id)
		var from: String = state.current_zone_id
		guide.to_story(id)
		var problem := await _follow(id)
		if problem != "":
			lost.append("%s from %s: %s" % [id, from, problem])
			await rooms.travel_to_location(db.get_fact(id)["zone"], false, true)
		elif guide.chosen_kind != "":
			lost.append("%s: still guiding" % id)
	suite._assert(ids.size() >= 20 and lost.is_empty(), "The pointer leads on foot to all %d stories, one after another %s" % [ids.size(), lost])
	# The marker is also found from outside its room, where only the data can say where it is.
	var astray: Array[String] = []
	for id: String in guide._story_nodes:
		if not db.has_fact(id):
			astray.append(id + " is unknown")
			continue
		await rooms.travel_to_location(db.get_fact(id)["zone"], false, true)
		guide.to_story(id)
		var ends := guide._goal_ends(guide.goal())
		if not is_instance_valid(guide._marker) or ends["at"].distance_to(guide._nodes[guide._story_nodes[id]]["at"]) > 1.5:
			astray.append("%s is at %s" % [id, ends["at"]])
	suite._assert(astray.is_empty(), "Stories with their own node are beside it %s" % [astray])
	guide.stop()
	state.discovered_facts.clear()


func _check_every_place() -> void:
	await rooms.travel_to_location("stern", false, true)
	var lost: Array[String] = []
	for id: String in ["crows_nest", "third_class", "bow", "cafe_parisien", "boiler_room", "swimming_bath", "bridge", "second_class", "promenade", "grand_staircase", "stern", "marconi_room", "boat_deck"]:
		guide.to_place(id)
		var problem := await _follow("")
		if problem != "" or state.current_zone_id != id or guide.chosen_kind != "":
			lost.append("%s: %s, in %s" % [id, problem, state.current_zone_id])
			await rooms.travel_to_location(id, false, true)
	suite._assert(lost.is_empty(), "The pointer leads on foot to all %d places %s" % [db.get_all_locations().size(), lost])


## From places off the usual ways, and from the lowest rooms, back to the Bridge.
func _check_odd_corners() -> void:
	var lost: Array[String] = []
	for spec: Array in [["second_class/Stateroom", Vector3(3.3, 0.1, -1.1)], ["third_class/Cabin", Vector3(1.0, 0.1, 0.0)], ["grand_staircase", Vector3(-1.2, 0.1, 6.2)],
			["boiler_room/Boiler Room 6", Vector3(-9.6, 0.1, 4.5)], ["swimming_bath/Swimming Bath", Vector3(3.5, 0.1, -6.3)], [Guide.SHIP, Vector3(12.9, 17.8, -39.0)], [Guide.SHIP, Vector3(-12.9, 17.8, 20.0)], [Guide.SHIP, Vector3(-6.5, 16.6, 123.9)],
			[Guide.SHIP, Vector3(-1.0, 15.7, -128.0)], [Guide.SHIP, Vector3(-6.8, 16.6, 78.0)], [Guide.SHIP, Vector3(-9.0, 13.5, 89.2)], [Guide.SHIP, Vector3(0.0, 10.0, 101.6)], [Guide.SHIP, Vector3(-11.0, 14.9, -52.0)]]:
		await _go_to_space(spec[0])
		player.global_position = _world(spec[1])
		player.velocity = Vector3.ZERO
		await suite._physics(20)
		guide.to_place("bridge")
		var problem := await _follow("")
		if problem != "" or state.current_zone_id != "bridge":
			lost.append("%s: %s" % [spec, problem])
			guide.stop()
	suite._assert(lost.is_empty(), "The pointer leads back from odd corners of the ship %s" % [lost])
