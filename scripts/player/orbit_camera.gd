extends Node3D

## 360-degree exterior ship orbit camera.
## Drag with mouse or use arrow keys to orbit; mouse wheel or +/- to zoom.

@onready var camera: Camera3D = $OrbitCamera

@export var pivot_target: Vector3 = Vector3(0.0, 14.0, -10.0)
@export var min_distance: float = 34.0
@export var max_distance: float = 340.0

var yaw_deg: float = 132.0
var pitch_deg: float = 10.0
var distance: float = 202.0
var is_active: bool = false
var _dragging: bool = false


func _ready() -> void:
	if camera != null:
		camera.cull_mask = 1 # Exterior only
		camera.far = 2600.0
	_update_transform()


func activate(focus_ship_pos: Vector3 = Vector3(0.0, 14.0, -10.0)) -> void:
	is_active = true
	pivot_target = focus_ship_pos
	_update_transform()


func deactivate() -> void:
	is_active = false
	_dragging = false


func handle_input(event: InputEvent) -> bool:
	if not is_active:
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(-14.0)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(14.0)
			return true
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		orbit_by(-mm.relative.x * 0.25, mm.relative.y * 0.22)
		return true
	elif event is InputEventKey and event.pressed:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_EQUAL or kc == KEY_KP_ADD:
			zoom_by(-16.0)
			return true
		elif kc == KEY_MINUS or kc == KEY_KP_SUBTRACT:
			zoom_by(16.0)
			return true
	return false


func _process(delta: float) -> void:
	if not is_active:
		return
	var rot_x := 0.0
	var rot_y := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		rot_x += 58.0 * delta
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		rot_x -= 58.0 * delta
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		rot_y += 42.0 * delta
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		rot_y -= 42.0 * delta
	if absf(rot_x) > 0.001 or absf(rot_y) > 0.001:
		orbit_by(rot_x, rot_y)


func orbit_by(delta_yaw_deg: float, delta_pitch_deg: float) -> void:
	yaw_deg = fposmod(yaw_deg + delta_yaw_deg, 360.0)
	pitch_deg = clampf(pitch_deg + delta_pitch_deg, 3.0, 68.0)
	_update_transform()


func zoom_by(delta_dist: float) -> void:
	distance = clampf(distance + delta_dist, min_distance, max_distance)
	_update_transform()


func _update_transform() -> void:
	var yr := deg_to_rad(yaw_deg)
	var pr := deg_to_rad(pitch_deg)
	var offset := Vector3(
		distance * cos(pr) * sin(yr),
		distance * sin(pr),
		distance * cos(pr) * cos(yr)
	)
	# Bias toward the near end of the hull for bow and stern views.
	var focus := pivot_target
	focus.z += cos(yr) * cos(pr) * 46.0
	global_position = focus + offset
	look_at(focus, Vector3.UP)
