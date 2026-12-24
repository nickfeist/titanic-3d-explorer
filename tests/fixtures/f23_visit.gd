extends "res://tests/fixtures/f16_follower.gd"

## Shared by the whole-game checks of Milestone 3 (part F23a).

var captions: Array[String] = []


func _set_up(tests: SceneTree, main_scene: Node) -> void:
	super(tests, main_scene)
	if not state.caption_posted.is_connected(_hear):
		state.caption_posted.connect(_hear)
	state.set_setting("reduced_motion", false, false)


func _hear(text: String, _seconds: float) -> void:
	if text != "":
		captions.append(text)


## A new game that reads the save file, as after quitting. The caller must use `main` from here on.
func _reopen() -> void:
	main.queue_free()
	await suite._physics(4)
	state.discovered_facts.clear()
	state.completed_interactions.clear()
	state.active_route_id = ""
	state.active_route_stop = 0
	suite._assert(state.load_state(), "The save can be read")
	var again: Node = load("res://scenes/main.tscn").instantiate()
	again.set_meta("reopened", true)
	suite.root.add_child(again)
	await suite._physics(8)
	_set_up(suite, again)


## Ends the last reopened game.
func _finish() -> void:
	if main.has_meta("reopened"):
		main.queue_free()
		await suite._physics(4)


## Travels to the story's place, walks to its marker and presses E. Leaves it open.
func _open_story(id: String) -> String:
	var zone: String = db.get_fact(id)["zone"]
	if state.current_zone_id != zone or rooms.is_indoors != (db.get_location(zone)["zone_type"] == "interior"):
		await rooms.travel_to_location(zone, false, true)
	guide.to_story(id)
	return await _follow(id)


## What is wrong with the visitor's freedom, or "".
func _not_free() -> String:
	var wrong := []
	if main._active_interaction != null or main.input_router.has_active_interaction():
		wrong.append("an activity is open")
	if main.input_router.has_open_panel():
		wrong.append("a panel is open")
	if player.controls_locked:
		wrong.append("controls are locked")
	if main.camera_rig.get_mode_name() != "first_person" or main.camera_rig.get_active_camera_count() != 1 or not player.camera.current:
		wrong.append("%d cameras in %s" % [main.camera_rig.get_active_camera_count(), main.camera_rig.get_mode_name()])
	return ", ".join(wrong)


## The people of the place the visitor is in, who belong to this time of day.
func _people() -> Array:
	return suite.get_nodes_in_group(&"person").filter(func(p: Person) -> bool:
		return p.is_visible_in_tree() and p.here and p.render_layer == (2 if rooms.is_indoors else 1))
