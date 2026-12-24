extends CharacterBody3D

## First-person explorer controller with surface-aware footsteps, head-bob (respecting
## Reduced Motion), physics/render layer switching, and single-target Notice selection.

signal target_changed(target: Node)

const WALK_SPEED := 4.4
const BRISK_SPEED := 7.4
const GRAVITY := 18.0
const EYE_HEIGHT := 1.60
## Arrow keys turn slowly at first, for aiming, and reach full speed after this long.
const LOOK_RAMP := 0.35
const LOOK_START := 0.3
const FOOTSTEP_INTERVAL_WALK := 0.50
const FOOTSTEP_INTERVAL_BRISK := 0.34

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/PlayerCamera

var controls_locked: bool = false
var is_interior_mode: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _look_held := 0.0
var _eye_step := Vector3.ZERO
var _bob_time: float = 0.0
var _bob_amplitude := 0.0
var _step_timer: float = 0.0
## Within 2.5 degrees of the middle of the view.
const LOOKING_STRAIGHT_AT := 0.99905

var _selected_target: Node = null
var _target_scan_accum: float = 0.0


func _ready() -> void:
	add_to_group("player")
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.28
	set_physics_layer_mode(false)
	set_active_render_layer(1)


func set_physics_layer_mode(indoor: bool) -> void:
	# Door transfers and fast travel start a new stretch of movement.
	_eye_step = Vector3.ZERO
	_bob_amplitude = 0.0
	head.position.y = EYE_HEIGHT
	camera.position = Vector3.ZERO
	is_interior_mode = indoor
	collision_layer = 2 if indoor else 1
	collision_mask = 2 if indoor else 1


func set_active_render_layer(layer_mask: int) -> void:
	if camera != null:
		camera.cull_mask = layer_mask


func set_controls_locked(locked: bool) -> void:
	controls_locked = locked
	if locked:
		velocity = Vector3.ZERO
		cancel_held_inputs()
		# Let go now: a transfer without a fade frees the old room before the next scan,
		# and its prompt would stay on screen.
		_set_selected_target(null)


func cancel_held_inputs() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	for act in ["move_forward", "move_back", "move_left", "move_right", "sprint", "look_left", "look_right", "look_up", "look_down"]:
		if InputMap.has_action(act):
			Input.action_release(act)


func set_look_angles(yaw_rad: float, pitch_rad: float) -> void:
	_yaw = yaw_rad
	_pitch = clampf(pitch_rad, deg_to_rad(-78.0), deg_to_rad(78.0))
	rotation.y = _yaw
	if head != null:
		head.rotation.x = _pitch


func apply_mouse_look(relative: Vector2) -> void:
	if controls_locked:
		return
	var sens := float(GameState.get_setting("mouse_sensitivity", 0.0024))
	_turn(relative * sens)


func _turn(by: Vector2) -> void:
	var invert := -1.0 if bool(GameState.get_setting("invert_y", false)) else 1.0
	set_look_angles(_yaw - by.x, _pitch - by.y * invert)


func _look_with_keys(delta: float) -> void:
	var way := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if controls_locked or way == Vector2.ZERO:
		_look_held = 0.0
		return
	_look_held = minf(_look_held + delta, LOOK_RAMP)
	var speed := deg_to_rad(float(GameState.get_setting("keyboard_look_speed", 90.0)))
	_turn(way * Vector2(1.0, 0.65) * speed * delta * lerpf(LOOK_START, 1.0, _look_held / LOOK_RAMP))


func get_selected_target() -> Node:
	# The target may have been in a room that has since been unloaded.
	return _selected_target if is_instance_valid(_selected_target) else null


func get_heading_degrees() -> float:
	return fposmod(-rad_to_deg(_yaw), 360.0)


func _process(delta: float) -> void:
	_look_with_keys(delta)
	# Interpolate only translation, including head bob. Mouse look stays immediate.
	if _eye_step == Vector3.ZERO and camera.position == Vector3.ZERO:
		return
	var fraction := Engine.get_physics_interpolation_fraction()
	var offset := _eye_step * (fraction - 1.0)
	camera.position = head.global_basis.inverse() * offset


func _physics_process(delta: float) -> void:
	var previous_eye := head.global_position
	if not controls_locked:
		var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var move_dir := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
		var brisk := Input.is_action_pressed("sprint")
		var speed := BRISK_SPEED if brisk else WALK_SPEED

		if move_dir.length_squared() > 0.001:
			velocity.x = move_dir.x * speed
			velocity.z = move_dir.z * speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, speed * delta * 10.0)
			velocity.z = move_toward(velocity.z, 0.0, speed * delta * 10.0)

		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0

		move_and_slide()
		_update_head_bob_and_footsteps(delta, move_dir.length() > 0.1, brisk)
	else:
		velocity = Vector3.ZERO

	_eye_step = head.global_position - previous_eye
	_target_scan_accum += delta
	if _target_scan_accum >= 0.05:
		_target_scan_accum = 0.0
		_scan_interactables()


func _update_head_bob_and_footsteps(delta: float, moving: bool, brisk: bool) -> void:
	var walking := moving and is_on_floor()
	var target_amplitude := 0.0
	if walking and GameState.is_head_bob_enabled():
		_bob_time += delta * (10.5 if brisk else 7.2)
		target_amplitude = 0.045 if brisk else 0.028
	# Ease into the stride instead of jumping to the previous bob height on restart.
	_bob_amplitude = move_toward(_bob_amplitude, target_amplitude, delta * 0.3)
	head.position.y = EYE_HEIGHT + sin(_bob_time) * _bob_amplitude

	if walking:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = FOOTSTEP_INTERVAL_BRISK if brisk else FOOTSTEP_INTERVAL_WALK
			AudioManager.play_footstep(_sample_floor_surface())
	else:
		_step_timer = minf(_step_timer, 0.12)


func _sample_floor_surface() -> String:
	var space := get_world_3d().direct_space_state
	if space == null:
		return "carpet" if is_interior_mode else "teak"
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, 0.35, 0.0),
		global_position + Vector3(0.0, -0.55, 0.0),
		collision_mask
	)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit.get("collider")
		if col is Node and (col as Node).has_meta("surface"):
			return str((col as Node).get_meta("surface"))
	return "carpet" if is_interior_mode else "teak"


func _scan_interactables() -> void:
	if controls_locked or camera == null:
		_set_selected_target(null)
		return

	# The rendered camera can still be between the last two physics poses.
	var cam_pos := head.global_position
	var cam_fwd := -camera.global_transform.basis.z.normalized()
	var best: Node = null
	var best_score := -1.0

	for node in get_tree().get_nodes_in_group("interactable"):
		if not (node is Node3D):
			continue
		var n3 := node as Node3D
		if not n3.is_visible_in_tree():
			continue
		if n3.has_method("is_interior_target") and bool(n3.is_interior_target()) != is_interior_mode:
			continue

		var aim_point: Vector3 = n3.get_approach_position() if n3.has_method("get_approach_position") else n3.global_position
		var max_dist: float = float(n3.get_interaction_radius()) if n3.has_method("get_interaction_radius") else 5.5
		var to_target := aim_point - cam_pos
		var dist := to_target.length()
		if dist > max_dist or dist < 0.05:
			continue

		var dir := to_target / dist
		var dot_val := cam_fwd.dot(dir)
		if dot_val < 0.55:
			continue

		# Occlusion check against walls/decks
		if not _has_line_of_sight(cam_pos, aim_point, n3):
			continue

		var score := dot_val * 2.0 - (dist / max_dist) * 0.65
		if node == _selected_target:
			score += 0.14 # Hysteresis to prevent flicker
		if dot_val > LOOKING_STRAIGHT_AT:
			score += 0.45 # Even if a neighbour with a longer reach was chosen before
		if score > best_score:
			best_score = score
			best = node

	_set_selected_target(best)


func _has_line_of_sight(from_pos: Vector3, to_pos: Vector3, target: Node) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos, collision_mask)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Object = hit.get("collider")
	if col is Node and (col == target or target.is_ancestor_of(col as Node)):
		return true
	var hit_dist := from_pos.distance_to(hit.get("position", to_pos))
	return hit_dist >= from_pos.distance_to(to_pos) - 0.35


func _set_selected_target(next_target: Node) -> void:
	if _selected_target == next_target:
		return
	if is_instance_valid(_selected_target) and _selected_target.has_method("set_highlighted"):
		_selected_target.set_highlighted(false)
	_selected_target = next_target
	if is_instance_valid(_selected_target) and _selected_target.has_method("set_highlighted"):
		_selected_target.set_highlighted(true)
	target_changed.emit(_selected_target)
