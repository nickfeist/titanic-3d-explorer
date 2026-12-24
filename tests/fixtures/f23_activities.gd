extends "res://tests/fixtures/f23_visit.gd"

## All seven activities where they stand, among the people of the place. Each is tried by key,
## left part way through its demonstration, replayed, and interrupted by everything that can.

## Activity -> a key that does something with a sound or a new state.
const KEYS := {
	"engine_telegraph": KEY_DOWN, "lookout_bell": KEY_B, "morse_key": KEY_D, "dummy_funnel_cutaway": KEY_O,
	"watertight_door": KEY_L, "period_menu": KEY_RIGHT, "piano": KEY_A,
}
## Its cut-away is lit for one time of day, so it closes by itself when that changes.
const ENDS_WITH_LIGHT := "dummy_funnel_cutaway"
const Milestone := preload("res://tests/m3/milestone.gd")

var _activity: MiniInteraction
var _marker: Node
var _loops_before := 0


func _run(tests: SceneTree, main_scene: Node, night: bool) -> void:
	_set_up(tests, main_scene)
	state.reset_progress()
	state.set_night(night, false)
	await suite.create_timer(2.0).timeout
	suite._assert(KEYS.size() == 7 and KEYS.keys().all(func(id: String) -> bool: return Milestone.ACTIVITIES.has(id)), "All seven activities are tried")
	for id: String in KEYS:
		await _check_activity(id, "%s by %s" % [id, "night" if night else "day"], night)
	await rooms.travel_to_location("boat_deck", false, true)
	state.set_night(false, false)
	state.reset_progress()


## _follow() ends by closing the story, so this presses the last key again.
func _reach(id: String) -> String:
	state.discovered_facts.erase(Milestone.ACTIVITIES[id])
	var problem := await _open_story(Milestone.ACTIVITIES[id])
	_activity = main._find_interaction(id)
	_marker = main._find_hotspot_by_fact(Milestone.ACTIVITIES[id])
	await suite.create_timer(1.0).timeout
	return problem


func _start() -> void:
	main._start_interaction_by_id(_activity.interaction_id, _marker)
	await suite.process_frame


func _check_activity(id: String, name: String, night: bool) -> void:
	var problem := await _reach(id)
	suite._assert(problem == "" and _activity != null, "%s: reached on foot %s" % [name, problem])
	if problem != "" or _activity == null:
		return
	_loops_before = _loops().size()
	var people := _people()
	print("  %s: %d people about" % [name, people.size()])
	var wrong: Array[String] = []

	# Try, by its own key. A neighbour's marker that was chosen before must give way.
	for other: Node in suite.get_nodes_in_group("fact_hotspot"):
		if other != _marker and other.is_visible_in_tree() and other.global_position.distance_to(_marker.global_position) < 3.0:
			player._set_selected_target(other)
	await _look(_marker.get_approach_position())
	var target: Node = player.get_selected_target()
	await _tap(KEY_E)
	if target != _marker or not _activity.is_active:
		wrong.append("E does not start it, but uses %s from %s" % [target, player.global_position])
		await _start()
	captions.clear()
	var before: String = _activity.status
	await _tap(KEYS[id])
	await suite.create_timer(0.5).timeout
	if captions.is_empty() and _activity.status == before:
		wrong.append("its key does nothing")
	if main.camera_rig.get_active_camera_count() != 1:
		wrong.append("%d cameras while open" % main.camera_rig.get_active_camera_count())
	await _tap(KEY_ESCAPE)
	await _check_left("tried", wrong)

	# Skip the demonstration, part way through and at once, then replay and try again.
	for wait: float in [0.0, 0.7, 2.6]:
		await _start()
		_activity.play_captioned_demo()
		if wait > 0.0:
			await suite.create_timer(wait).timeout
		await _tap(KEY_ESCAPE)
		await _check_left("skipped after %.1f s" % wait, wrong)
	await _start()
	_activity.replay() # The telegraph keeps its last order until then.
	var fresh: String = _activity.status
	await _tap(KEYS[id])
	await suite.create_timer(0.3).timeout
	_activity.replay()
	await suite.process_frame
	if not _activity.is_active or _activity.demo_running or _activity.status != fresh:
		wrong.append("Replay gives “%s”, not “%s”" % [_activity.status, fresh])
	await _tap(KEYS[id])
	await _tap(KEY_ESCAPE)
	await _check_left("replayed", wrong)

	# The time of day changes while it is open. It goes on, and so do the people.
	await _start()
	await _tap(KEYS[id])
	state.set_night(not night, false)
	await suite.create_timer(0.4).timeout
	if _activity.is_active == (id == ENDS_WITH_LIGHT) or main.camera_rig.get_active_camera_count() != 1:
		wrong.append("after a change of light it is %s" % ("open" if _activity.is_active else "closed"))
	await suite.create_timer(1.6).timeout
	if _activity.is_active:
		await _tap(KEY_ESCAPE)
	await _check_left("lighting changed", wrong)
	state.set_night(night, false)
	await suite.create_timer(2.0).timeout
	# Nobody comes back where the visitor stands: they wait until there is room.
	for person: Person in people:
		if not person.here and person._visitor_distance() >= Person.ROOM_TO_ARRIVE:
			wrong.append("%s does not come back" % person.name)

	# The menu, then the view of the ship.
	await _start()
	await _tap(KEYS[id])
	main._on_toggle_pause()
	await suite.process_frame
	if _activity.is_active or not main.pause_menu.visible:
		wrong.append("the menu does not end it")
	await _tap(KEY_ESCAPE)
	await _check_left("paused", wrong)
	await _start()
	await _tap(KEYS[id])
	await main.camera_rig.enter_orbit(true)
	await suite.process_frame
	if _activity.is_active or main.camera_rig.get_active_camera_count() != 1 or main.camera_rig.get_mode_name() != "orbit":
		wrong.append("the ship view does not end it")
	await main.camera_rig.exit_orbit(true)
	main.input_router.sync_controls()
	await _check_left("ship view", wrong)

	# Travel. The room and its people are new when the visitor comes back.
	await _start()
	_activity.play_captioned_demo()
	await suite.create_timer(0.7).timeout
	await main._on_map_travel_requested("stern")
	await suite.create_timer(1.0).timeout
	if _not_free() != "" or state.current_zone_id != "stern":
		wrong.append("travel: %s in %s" % [_not_free(), state.current_zone_id])
	if not _stuck().is_empty():
		wrong.append("travel: still sounding %s" % [_stuck()])
	await suite.process_frame
	problem = await _reach(id)
	if problem != "" or _people().size() != people.size():
		wrong.append("after travel: %s, %d people of %d" % [problem, _people().size(), people.size()])
	suite._assert(wrong.is_empty(), "%s: tried, skipped, replayed and interrupted, with the visitor free, one camera, no sound left and people carrying on %s" % [name, wrong])


func _check_left(how: String, wrong: Array[String]) -> void:
	await suite.process_frame
	if _activity.is_active or _not_free() != "":
		wrong.append("%s: %s" % [how, _not_free()])
	if not _stuck().is_empty():
		wrong.append("%s: still sounding %s" % [how, _stuck()])
	if _marker.suppressed:
		wrong.append("%s: its marker stays hidden" % how)
	var idle := await _idle_people()
	if not idle.is_empty():
		wrong.append("%s: people stand frozen %s" % [how, idle])


func _loops() -> Array:
	return suite.root.get_node("AudioManager")._playing_loops.keys()


## Sounds of the activity that still play. Doors, steps and the sea are not its own.
func _stuck() -> Array:
	var left := []
	for voice: AudioStreamPlayer in suite.root.get_node("AudioManager")._sfx_voices:
		if voice.playing and not voice.stream.resource_path.get_file().begins_with("door_wood"):
			left.append(voice.stream.resource_path.get_file())
	if _loops().size() > _loops_before:
		left.append("%d loops, not %d" % [_loops().size(), _loops_before])
	return left


## People who are shown and whose clip does not go on for half a second.
func _idle_people() -> Array:
	var at := {}
	for person: Person in _people():
		person._seen = true # Those out of view rest on purpose.
		at[person] = person.player.current_animation_position
	await suite.create_timer(0.5).timeout
	return at.keys().filter(func(p: Person) -> bool: return p.here and p._seen and is_equal_approx(p.player.current_animation_position, at[p])).map(func(p: Person) -> String: return str(p.get_path()).right(50))
