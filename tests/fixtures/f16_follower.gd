extends RefCounted

## Shared by the guidance checks: a visitor who goes only where the pointer says.

const FAST := 7.4

var suite: SceneTree
var main: Node
var state: Node
var db: Node
var player: CharacterBody3D
var guide: Guide
var rooms: Node


func _set_up(tests: SceneTree, main_scene: Node) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	db = suite.root.get_node("FactDatabase")
	player = main.player
	rooms = main.interior_manager
	guide = main.hud.guide


## Goes only where the pointer says, and presses E when it says so. Returns what went wrong.
## Ends when the story is open, or when there is nothing left to point at.
func _follow(story: String, keys := false) -> String:
	var before := Vector3.INF
	var still := 0
	var speed := 0
	for i in 40000:
		if story != "" and state.is_fact_discovered(story):
			await _close_story(keys)
			return ""
		var to: Dictionary = guide.pointer()
		if to.is_empty() or guide.goal().is_empty():
			_forward(false, keys)
			return "" if story == "" else "nothing to point at"
		if guide.current_step() == "":
			return "no directions"
		if to["aim"]:
			_forward(false, keys)
			if keys:
				await _turn_by_key(to["at"], true)
			else:
				await _look(to["at"])
			var target: Node = player.get_selected_target()
			if target == null or target.get_approach_position().distance_to(to["at"]) > 0.05:
				return "cannot aim at %s from %s" % [to["at"], player.global_position]
			if keys:
				await _tap(KEY_E)
				await suite._until(func() -> bool: return not rooms.is_transferring)
				await suite._physics(12)
			else:
				await _use()
			before = Vector3.INF
			still = 0
			continue
		if keys:
			await _turn_by_key(to["at"], false)
			_forward(true, keys)
			await suite._physics(10)
			_forward(false, keys)
			await suite.process_frame
		else:
			var way: Vector3 = to["at"] - player.global_position
			player.set_look_angles(atan2(-way.x, -way.z), 0.0)
			_forward(true, keys)
			await suite.physics_frame
		still = still + 1 if player.global_position.distance_to(before) < 0.01 else 0
		before = player.global_position
		if still > 90:
			_forward(false, keys)
			return "stuck at %s, on the way to %s: %s" % [player.global_position, to["at"], guide.steps()]
	_forward(false, keys)
	return "lost at %s: %s" % [player.global_position, guide.steps()]


func _forward(down: bool, keys: bool) -> void:
	if keys:
		_key(KEY_W, down)
		return
	for action: String in ["move_forward", "sprint"]:
		if down:
			Input.action_press(action)
		else:
			Input.action_release(action)


func _close_story(keys: bool) -> void:
	await suite.process_frame
	if keys:
		await _tap(KEY_ESCAPE)
	else:
		if main._active_interaction != null:
			main._active_interaction.end_interaction(false)
		if main.dossier_panel.visible:
			main.dossier_panel.close_dossier()
	await suite.process_frame


func _walk_straight(to: Vector3) -> bool:
	var frames := int(_flat(to) / FAST * 90.0) + 30
	while _flat(to) > 0.25 and frames > 0:
		var way := to - player.global_position
		player.set_look_angles(atan2(-way.x, -way.z), 0.0)
		_forward(true, false)
		await suite.physics_frame
		frames -= 1
	_forward(false, false)
	player.velocity = Vector3.ZERO
	var near := _flat(to) <= 0.25
	await suite._physics(18) # Coming off a stair can take a moment to land.
	return near and player.is_on_floor()


func _flat(to: Vector3) -> float:
	return Vector2(to.x - player.global_position.x, to.z - player.global_position.z).length()


func _look(at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	await suite._physics(4)
	var way: Vector3 = at - player.head.global_position
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)


## E, through the same signal as the key.
func _use() -> void:
	main.input_router.interact_requested.emit()
	await suite.process_frame
	await suite._until(func() -> bool: return not rooms.is_transferring)
	await suite._physics(12)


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


# --- Events ---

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


## Turns with the arrow keys until the point is in the middle of the view.
func _turn_by_key(point: Vector3, pitch: bool) -> void:
	var held := 0
	for i in 900:
		var way: Vector3 = point - player.head.global_position
		var yaw := rad_to_deg(angle_difference(player.rotation.y, atan2(-way.x, -way.z)))
		var tilt := rad_to_deg(atan2(way.y, Vector2(way.x, way.z).length()) - player.head.rotation.x) if pitch else 0.0
		var want := 0
		if absf(yaw) > 2.0:
			want = KEY_LEFT if yaw > 0.0 else KEY_RIGHT
		elif absf(tilt) > 2.0:
			want = KEY_UP if tilt > 0.0 else KEY_DOWN
		if want != held:
			if held != 0:
				_key(held, false)
			if want != 0:
				_key(want, true)
			held = want
		if want == 0:
			break
		await suite.process_frame
	if held != 0:
		_key(held, false)
	if pitch:
		await suite._physics(8)
