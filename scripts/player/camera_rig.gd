extends Node

## Manages camera ownership across FIRST_PERSON, ORBIT, and INSPECT_FOCUS modes.
## Guarantees strictly one active Camera3D at any time and cleanly restores prior views.

signal mode_changed(mode_name: String)

enum Mode { FIRST_PERSON, ORBIT, INSPECT_FOCUS }

@export var player_path: NodePath
@export var orbit_rig_path: NodePath
@export var interior_manager_path: NodePath

var current_mode: Mode = Mode.FIRST_PERSON
var _player: Node3D
var _player_cam: Camera3D
var _orbit_rig: Node3D
var _orbit_cam: Camera3D
var _inspect_cam: Camera3D
var _interior_manager: Node
var _is_switching: bool = false
var _inspect_tween: Tween


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node3D
	if _player != null:
		_player_cam = _player.find_child("PlayerCamera", true, false) as Camera3D
	_orbit_rig = get_node_or_null(orbit_rig_path) as Node3D
	if _orbit_rig != null:
		_orbit_cam = _orbit_rig.find_child("OrbitCamera", true, false) as Camera3D
	_interior_manager = get_node_or_null(interior_manager_path)

	_inspect_cam = Camera3D.new()
	_inspect_cam.name = "InspectCamera"
	_inspect_cam.far = 2400.0
	_inspect_cam.current = false
	add_child(_inspect_cam)

	_set_single_camera(_player_cam)


func get_mode_name() -> String:
	match current_mode:
		Mode.ORBIT:
			return "orbit"
		Mode.INSPECT_FOCUS:
			return "inspect"
		_:
			return "first_person"


func get_active_camera_count() -> int:
	var count := 0
	for c in [_player_cam, _orbit_cam, _inspect_cam]:
		if c != null and c.current:
			count += 1
	return count


func frame_welcome(panel: Control) -> void:
	# Reuse the inspection camera while the welcome panel owns input.
	_inspect_cam.cull_mask = 1
	_inspect_cam.fov = 42.0
	_inspect_cam.global_position = Vector3(-168, 46, -216)
	_inspect_cam.look_at(Vector3(0, 18, -34))
	_inspect_cam.rotate_object_local(Vector3.UP, deg_to_rad(13.1))
	_set_single_camera(_inspect_cam)
	panel.hidden.connect(func() -> void:
		_inspect_cam.fov = 75.0
		_set_single_camera(_player_cam)
	, CONNECT_ONE_SHOT)


func toggle_orbit(instant: bool = false) -> void:
	if _is_switching:
		return
	if _interior_manager != null and bool(_interior_manager.get("is_transferring")):
		return
	if current_mode == Mode.ORBIT:
		await exit_orbit(instant)
	elif current_mode == Mode.FIRST_PERSON:
		await enter_orbit(instant)


func enter_orbit(instant: bool = false) -> void:
	if _is_switching or current_mode == Mode.ORBIT:
		return
	_is_switching = true
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(true)

	# If indoors, run shared render/sun layer handoff to Exterior Layer 1
	if _interior_manager != null and bool(_interior_manager.get("is_indoors")):
		await _interior_manager.enter_exterior_orbit_preview(instant)

	var focus_pt := Vector3(0.0, 19.0, 0.0)
	if _orbit_rig != null and _orbit_rig.has_method("activate"):
		_orbit_rig.activate(focus_pt)
	_set_single_camera(_orbit_cam)
	current_mode = Mode.ORBIT
	_is_switching = false
	mode_changed.emit("orbit")


func exit_orbit(instant: bool = false) -> void:
	if _is_switching or current_mode != Mode.ORBIT:
		return
	_is_switching = true
	if _orbit_rig != null and _orbit_rig.has_method("deactivate"):
		_orbit_rig.deactivate()

	if _interior_manager != null and bool(_interior_manager.get("is_indoors")):
		await _interior_manager.exit_exterior_orbit_preview(instant)

	_set_single_camera(_player_cam)
	current_mode = Mode.FIRST_PERSON
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(false)
	_is_switching = false
	mode_changed.emit("first_person")


func enter_inspect_focus(camera_pose_pos: Vector3, look_target: Vector3, render_layer: int) -> void:
	if current_mode == Mode.ORBIT:
		return
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(true)

	# Fall back to the current player view if the focus pose clips geometry
	var use_custom_pose := _is_pose_unobstructed(camera_pose_pos, look_target, render_layer)
	if use_custom_pose and _player_cam != null:
		_inspect_cam.cull_mask = render_layer
		if _inspect_tween != null:
			_inspect_tween.kill()
		# From an activity to its story, carry on from where the camera already is.
		if not _inspect_cam.current:
			_inspect_cam.global_position = _player_cam.global_position
			_inspect_cam.global_rotation = _player_cam.global_rotation
		_set_single_camera(_inspect_cam)
		var target_xf := Transform3D(Basis.IDENTITY, camera_pose_pos).looking_at(look_target, Vector3.UP)
		if GameState.is_reduced_motion():
			_inspect_cam.global_transform = target_xf # A cut, not a flight.
		else:
			_fly_inspect_camera(target_xf)
	else:
		_set_single_camera(_player_cam)

	current_mode = Mode.INSPECT_FOCUS
	mode_changed.emit("inspect")


func _fly_inspect_camera(to: Transform3D) -> void:
	_inspect_tween = create_tween().set_parallel(true)
	_inspect_tween.tween_property(_inspect_cam, "global_position", to.origin, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_inspect_tween.tween_property(_inspect_cam, "quaternion", to.basis.get_rotation_quaternion(), 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func exit_inspect_focus() -> void:
	if current_mode != Mode.INSPECT_FOCUS:
		return
	_set_single_camera(_player_cam)
	current_mode = Mode.FIRST_PERSON
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(false)
	mode_changed.emit("first_person")


func _is_pose_unobstructed(cam_pos: Vector3, target_pos: Vector3, physics_mask: int) -> bool:
	if _player == null or _player.get_world_3d() == null:
		return true
	var space := _player.get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(cam_pos, target_pos, physics_mask)
	q.exclude = [_player.get_rid()] # The visitor often stands in between.
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var hit_dist := cam_pos.distance_to(hit.get("position", target_pos))
	return hit_dist >= cam_pos.distance_to(target_pos) - 0.6


func _set_single_camera(active_cam: Camera3D) -> void:
	for c in [_player_cam, _orbit_cam, _inspect_cam]:
		if c != null:
			c.current = (c == active_cam)
