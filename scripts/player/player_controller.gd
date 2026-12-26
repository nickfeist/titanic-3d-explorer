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
## The stick turns gently near its middle and keeps its full speed at the rim.
const STICK_CURVE := 1.8
## Seconds from standing to full speed, and from full speed to standing.
const GAIN_SPEED := 0.085
const LOSE_SPEED := 0.10
## Metres the eye dips at each footfall and sways from foot to foot, walking and brisk.
const DIP := Vector2(0.020, 0.030)
const SWAY := Vector2(0.008, 0.012)
## How far into a step a standing visitor is: the first footfall comes soon after setting off.
const STANDING := 0.76
## The eye follows the feet up and down through a soft spring, never further behind than this.
const SETTLE_RATE := 14.0
const SETTLE_MOST := 0.18
const BRISK_FOV := 3.5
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
## The speed asked for, eased. Walls stop the body, not this.
var _pace := Vector3.ZERO
var _left_velocity := Vector3.ZERO
## Counts footfalls. Each whole number is one, with its sound and the lowest point of the dip.
var _stride := STANDING
var _bob_share := 0.0
var _brisk_share := 0.0
## From the head to the eye: dip, sway and settling, in the world's axes.
var _eye_offset := Vector3.ZERO
var _eye_y := 0.0
var _eye_speed := 0.0
var _feet_y := 0.0
var _feet_speed := 0.0
var _fov_extra := 0.0
## Where the view glides home from after a story, and how far it has come.
var _glide_from := Transform3D.IDENTITY
var _glide_fov := 0.0
var _glide := 1.0
var _glide_time := 0.42
var _glide_held := false
var ship_motion := ShipMotion.new()
## Falling this fast, a visitor has dropped over 5 m, which no deck or stair allows.
const LOST_SPEED := 14.0
## Where they stood a moment ago, or INF. A fall ends there and not in the sea.
var _footing := Vector3.INF
var _footing_age := 0.0
## Within 2.5 degrees of the middle of the view.
const LOOKING_STRAIGHT_AT := 0.99905

var _selected_target: Node = null
var _target_scan_accum: float = 0.0


func _ready() -> void:
	add_to_group("player")
	# Only the game itself has a plain SceneTree. Tests, captures and benchmarks bring their own.
	ship_motion.enabled = get_tree().get_script() == null
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.28
	set_physics_layer_mode(false)
	set_active_render_layer(1)


func set_physics_layer_mode(indoor: bool) -> void:
	_footing = Vector3.INF
	# Door transfers and fast travel start a new stretch of movement.
	_rest_eye()
	_pace = Vector3.ZERO
	_glide = 1.0
	_glide_held = false
	camera.transform = Transform3D.IDENTITY
	_widen(0.0)
	is_interior_mode = indoor
	collision_layer = 2 if indoor else 1
	collision_mask = 2 if indoor else 1


## The eye is straight above the feet, at rest.
func _rest_eye() -> void:
	_eye_step = Vector3.ZERO
	_eye_offset = Vector3.ZERO
	_bob_share = 0.0
	_brisk_share = 0.0
	_stride = STANDING
	_eye_y = head.global_position.y
	_feet_y = _eye_y
	_eye_speed = 0.0
	_feet_speed = 0.0


## The visitor's own camera takes over from another one at `from`, and glides home. It is
## theirs at once: they can walk and look on the way. `held` waits there for glide_home().
func glide_from(from: Transform3D, fov: float, held := false) -> void:
	_glide_from = from
	_glide_fov = fov - (camera.fov - _fov_extra)
	_glide = 0.0
	_glide_time = glide_time(from.origin.distance_to(head.global_position))
	_glide_held = held
	_place_camera(0.0)


## Seconds for a camera to go this far, so that a longer way is not a rush.
static func glide_time(metres: float) -> float:
	return clampf(0.34 + metres * 0.11, 0.42, 0.9)


func glide_home() -> void:
	if _glide_held:
		_glide_held = false
		_glide = 1.0
		_place_camera(0.0)


func set_active_render_layer(layer_mask: int) -> void:
	if camera != null:
		camera.cull_mask = layer_mask


func set_controls_locked(locked: bool) -> void:
	controls_locked = locked
	if locked:
		velocity = Vector3.ZERO
		_pace = Vector3.ZERO
		cancel_held_inputs()
		# Let go now: a transfer without a fade frees the old room before the next scan,
		# and its prompt would stay on screen.
		_set_selected_target(null)


func cancel_held_inputs() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_pace = Vector3.ZERO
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
	way *= pow(way.length(), STICK_CURVE - 1.0)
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
	_place_camera(delta)


## Everything that moves the view without the visitor's hand is added here, on top of the head.
## The head itself turns the moment the mouse does.
func _place_camera(delta: float) -> void:
	var still := GameState.is_reduced_motion()
	var tilt := ship_motion.tilt(delta, GameState.is_head_bob_enabled() and not controls_locked, is_interior_mode)
	if still:
		tilt = Basis.IDENTITY
		_glide = 1.0
	# Only the place is interpolated between physics steps.
	var offset := _eye_offset + _eye_step * (Engine.get_physics_interpolation_fraction() - 1.0)
	if not _glide_held:
		_glide = minf(_glide + delta / _glide_time, 1.0)
	if _glide < 1.0:
		var home := Transform3D(tilt * head.global_basis, head.global_position + offset)
		var share := smoothstep(0.0, 1.0, _glide)
		camera.global_transform = _glide_from.interpolate_with(home, share)
		_widen(_glide_fov * (1.0 - share))
		return
	var turned := head.global_basis.inverse()
	var local := Transform3D(Basis.IDENTITY if tilt == Basis.IDENTITY else turned * tilt * head.global_basis, turned * offset)
	if camera.transform != local:
		camera.transform = local
	_widen(0.0 if still else BRISK_FOV * smoothstep(0.0, 1.0, _brisk_share))


func _widen(extra: float) -> void:
	if extra != _fov_extra:
		camera.fov += extra - _fov_extra
		_fov_extra = extra


func _physics_process(delta: float) -> void:
	var previous_eye := head.global_position + _eye_offset
	if not controls_locked:
		var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var move_dir := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
		var brisk := Input.is_action_pressed("sprint")
		var speed := BRISK_SPEED if brisk else WALK_SPEED

		if velocity != _left_velocity: # Stopped or pushed from outside.
			_pace = Vector3(velocity.x, 0.0, velocity.z)
		var moving := move_dir.length_squared() > 0.001
		_pace = _pace.move_toward(move_dir * speed, speed / (GAIN_SPEED if moving else LOSE_SPEED) * delta)
		velocity.x = _pace.x
		velocity.z = _pace.z

		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0

		move_and_slide()
		_keep_aboard(delta)
		_take_steps(delta, moving, brisk)
	else:
		velocity = Vector3.ZERO
		_take_steps(delta, false, false)

	_left_velocity = velocity
	_settle(delta)
	_eye_step = head.global_position + _eye_offset - previous_eye
	if _eye_step.length_squared() > 1.0: # Put somewhere else, not walked there.
		_rest_eye()
	_target_scan_accum += delta
	if _target_scan_accum >= 0.05:
		_target_scan_accum = 0.0
		_scan_interactables()


func _keep_aboard(delta: float) -> void:
	_footing_age += delta
	if is_on_floor():
		if _footing_age > 0.5 or _footing == Vector3.INF:
			_footing_age = 0.0
			_footing = global_position
	elif velocity.y < -LOST_SPEED and _footing != Vector3.INF:
		global_position = _footing
		velocity = Vector3.ZERO
		_pace = Vector3.ZERO


## Footfalls, their sounds, and the dip and sway that go with them.
func _take_steps(delta: float, moving: bool, brisk: bool) -> void:
	var walking := moving and is_on_floor()
	_brisk_share = move_toward(_brisk_share, 1.0 if walking and brisk else 0.0, delta / 0.45)
	if walking:
		var before := floorf(_stride)
		_stride += delta / (FOOTSTEP_INTERVAL_BRISK if brisk else FOOTSTEP_INTERVAL_WALK)
		if floorf(_stride) > before:
			AudioManager.play_footstep(_sample_floor_surface())
	elif _bob_share == 0.0:
		_stride = fmod(floorf(_stride), 2.0) + STANDING
	var bobbing := walking and GameState.is_head_bob_enabled()
	_bob_share = move_toward(_bob_share, 1.0 if bobbing else 0.0, delta / (0.4 if bobbing else 0.2))
	var share := smoothstep(0.0, 1.0, _bob_share)
	_eye_offset = head.global_basis.x * sin(_stride * PI) * lerpf(SWAY.x, SWAY.y, _brisk_share) * share
	_eye_offset.y = -cos(_stride * TAU) * lerpf(DIP.x, DIP.y, _brisk_share) * share


## The foot and the head of a stair turn the eye's path at once. The spring rounds them off,
## and does not trail behind on the slope between.
func _settle(delta: float) -> void:
	var y := head.global_position.y
	if GameState.is_reduced_motion() or absf(y - _feet_y) > 0.6:
		_eye_y = y
		_eye_speed = 0.0
		_feet_speed = 0.0
	else:
		_feet_speed = lerpf(_feet_speed, (y - _feet_y) / delta, 0.35)
		_eye_speed += (SETTLE_RATE * SETTLE_RATE * (y - _eye_y) + 2.0 * SETTLE_RATE * (_feet_speed - _eye_speed)) * delta
		_eye_y = clampf(_eye_y + _eye_speed * delta, y - SETTLE_MOST, y + SETTLE_MOST)
		if _pace == Vector3.ZERO: # Standing: no long tail.
			_eye_y = move_toward(_eye_y, y, 0.12 * delta)
		if absf(_eye_y - y) < 0.001 and absf(_eye_speed) < 0.04:
			_eye_y = y
			_eye_speed = 0.0
	_feet_y = y
	_eye_offset.y += _eye_y - y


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
	var cam_fwd := -head.global_basis.z.normalized()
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
