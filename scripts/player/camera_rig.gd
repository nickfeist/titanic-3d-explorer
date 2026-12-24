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

const INSPECT_FOV := 75.0
const COVER := 0.14     ## Seconds to darken, where a flight would pass through something.
const UNCOVER := 0.26
var _veil: ColorRect
var _veil_goal := 0.0
## Runs once the veil is closed, which then opens again.
var _when_dark := Callable()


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

	# Under the interface, which stays lit.
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_veil = ColorRect.new()
	_veil.color = Color(0.03, 0.05, 0.09, 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.visible = false
	layer.add_child(_veil)

	_set_single_camera(_player_cam)


func _process(delta: float) -> void:
	if _veil.color.a == _veil_goal:
		return
	_veil.color.a = move_toward(_veil.color.a, _veil_goal, delta / (COVER if _veil_goal > 0.0 else UNCOVER))
	_veil.visible = _veil.color.a > 0.0
	if _veil.color.a == 1.0 and _when_dark.is_valid():
		var act := _when_dark
		_lift_veil()
		act.call()


func _lift_veil() -> void:
	_when_dark = Callable()
	_veil_goal = 0.0
	if _player != null and _player.has_method("glide_home"):
		_player.glide_home()


## Darkens the view for a change of camera that has no clear way between.
func _cover(instant: bool) -> void:
	_when_dark = Callable()
	if instant or GameState.is_reduced_motion():
		return
	_veil_goal = 1.0
	while _veil_goal == 1.0 and _veil.color.a < 1.0:
		await get_tree().process_frame


## Panels may have opened or closed behind the veil: give the controls to whoever has them now.
func _sync_controls() -> void:
	var router := get_parent().get_node_or_null("InputRouter")
	if router != null and router.has_method("sync_controls"):
		router.sync_controls()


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


## Lends the inspection camera to the title screen, which moves it. Give it back with
## end_title_view(), and the visitor's own eyes take over.
func begin_title_view() -> Camera3D:
	if _inspect_tween != null:
		_inspect_tween.kill()
	_lift_veil()
	_inspect_cam.cull_mask = 1
	_set_single_camera(_inspect_cam)
	return _inspect_cam


func end_title_view() -> void:
	_inspect_cam.fov = INSPECT_FOV
	_set_single_camera(_player_cam)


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

	await _cover(instant)
	# If indoors, run shared render/sun layer handoff to Exterior Layer 1
	if _interior_manager != null and bool(_interior_manager.get("is_indoors")):
		await _interior_manager.enter_exterior_orbit_preview(true)

	var focus_pt := Vector3(0.0, 19.0, 0.0)
	if _orbit_rig != null and _orbit_rig.has_method("activate"):
		_orbit_rig.activate(focus_pt)
	_set_single_camera(_orbit_cam)
	current_mode = Mode.ORBIT
	_is_switching = false
	_lift_veil()
	if not instant:
		_sync_controls()
	mode_changed.emit("orbit")


func exit_orbit(instant: bool = false) -> void:
	if _is_switching or current_mode != Mode.ORBIT:
		return
	_is_switching = true
	await _cover(instant)
	if _orbit_rig != null and _orbit_rig.has_method("deactivate"):
		_orbit_rig.deactivate()

	if _interior_manager != null and bool(_interior_manager.get("is_indoors")):
		await _interior_manager.exit_exterior_orbit_preview(true)

	_set_single_camera(_player_cam)
	current_mode = Mode.FIRST_PERSON
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(false)
	_is_switching = false
	_lift_veil()
	if not instant:
		_sync_controls()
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
		_lift_veil()
		# From an activity to its story, carry on from where the camera already is.
		if not _inspect_cam.current:
			_inspect_cam.global_transform = _player_cam.global_transform
			_inspect_cam.fov = _player_cam.fov
		_set_single_camera(_inspect_cam)
		var target_xf := Transform3D(Basis.IDENTITY, camera_pose_pos).looking_at(look_target, Vector3.UP)
		if GameState.is_reduced_motion():
			_put_inspect_camera(target_xf) # A cut, not a flight.
		elif is_way_clear(_inspect_cam.global_position, camera_pose_pos, render_layer):
			_fly_inspect_camera(target_xf)
		else:
			_when_dark = _put_inspect_camera.bind(target_xf)
			_veil_goal = 1.0
	else:
		_set_single_camera(_player_cam)

	current_mode = Mode.INSPECT_FOCUS
	mode_changed.emit("inspect")


func _put_inspect_camera(to: Transform3D) -> void:
	_inspect_cam.global_transform = to
	_inspect_cam.fov = INSPECT_FOV


func _fly_inspect_camera(to: Transform3D) -> void:
	var time: float = _player.glide_time(_inspect_cam.global_position.distance_to(to.origin))
	_inspect_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_inspect_tween.tween_property(_inspect_cam, "global_position", to.origin, time)
	_inspect_tween.tween_property(_inspect_cam, "quaternion", to.basis.get_rotation_quaternion(), time)
	_inspect_tween.tween_property(_inspect_cam, "fov", INSPECT_FOV, time)


## The visitor's own camera is the active one at once. It starts from here and glides home.
func exit_inspect_focus() -> void:
	if current_mode != Mode.INSPECT_FOCUS:
		return
	if _inspect_tween != null:
		_inspect_tween.kill()
	_lift_veil()
	if _inspect_cam.current and not GameState.is_reduced_motion() and _player.has_method("glide_from"):
		var clear := is_way_clear(_inspect_cam.global_position, _player.head.global_position, _player.collision_mask)
		_player.glide_from(_inspect_cam.global_transform, _inspect_cam.fov, not clear)
		if not clear:
			_when_dark = _player.glide_home
			_veil_goal = 1.0
	_inspect_cam.fov = INSPECT_FOV
	_set_single_camera(_player_cam)
	current_mode = Mode.FIRST_PERSON
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(false)
	mode_changed.emit("first_person")


## True if a camera can fly straight from one place to the other without passing through a wall.
func is_way_clear(from: Vector3, to: Vector3, physics_mask: int) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.12
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = from
	q.motion = to - from
	q.collision_mask = physics_mask
	q.exclude = [_player.get_rid()]
	return (1.0 - _player.get_world_3d().direct_space_state.cast_motion(q)[0]) * from.distance_to(to) < 0.15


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
