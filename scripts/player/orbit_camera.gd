extends Node3D

## 360-degree exterior ship orbit camera.
## Drag with mouse or use arrow keys to orbit; mouse wheel or +/- to zoom.

@onready var camera: Camera3D = $OrbitCamera

@export var pivot_target: Vector3 = Vector3(0.0, 14.0, -10.0)
@export var min_distance: float = 34.0
@export var max_distance: float = 340.0

const TURN := Vector2(58.0, 42.0)   ## Degrees a second, by key or stick.
const TURN_EASE := 7.0              ## How quickly a turn starts and runs out.
const ZOOM_EASE := 7.0
const LOWEST := -4.0
const ABOVE_SEA := 4.0             ## Low enough for her to tower, and clear of the waves.
const HIGHEST := 68.0
const SOFT := 6.0                   ## Degrees before a limit in which the turn slows.
## A smooth shape round the hull, funnels and masts, centred over the middle of the ship.
const KEEP_OUT := Vector3(24.0, 46.0, 155.0)
const KEEP_OUT_Y := 19.0

var yaw_deg: float = 132.0
var pitch_deg: float = 10.0
## Where the zoom is going. The view eases there.
var distance: float = 202.0
var _shown_distance := 202.0
var _spin := Vector2.ZERO           ## Degrees a second.
var _dragged := Vector2.ZERO        ## Since the last frame.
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
	_spin = Vector2.ZERO
	_dragged = Vector2.ZERO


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
		var by := Vector2(-mm.relative.x * 0.25, mm.relative.y * 0.22)
		orbit_by(by.x, by.y * _room(by.y))
		_dragged += by
		return true
	elif event.is_action_pressed("chart_in", true):
		zoom_by(-16.0)
		return true
	elif event.is_action_pressed("chart_out", true):
		zoom_by(16.0)
		return true
	return false


func _process(delta: float) -> void:
	if not is_active:
		return
	# The arrows, the walking keys and both sticks turn the ship.
	var turn := (Input.get_vector("look_left", "look_right", "look_up", "look_down")
		+ Input.get_vector("move_left", "move_right", "move_forward", "move_back")).limit_length()
	if _dragging:
		# The ship is in the hand. Remember its speed, for when the hand lets go.
		_spin = _spin.lerp((_dragged / maxf(delta, 0.001)).limit_length(120.0), 1.0 - exp(-20.0 * delta))
		_dragged = Vector2.ZERO
		if GameState.is_reduced_motion():
			_spin = Vector2.ZERO
	else:
		_spin = _spin.lerp(-turn * TURN, 1.0 - exp(-TURN_EASE * delta))
		if _spin.length_squared() < 0.0025:
			_spin = Vector2.ZERO
		else:
			orbit_by(_spin.x * delta, _spin.y * _room(_spin.y) * delta)
	if _shown_distance != distance:
		var share := 1.0 if GameState.is_reduced_motion() else 1.0 - exp(-ZOOM_EASE * delta)
		_shown_distance = lerpf(_shown_distance, distance, share)
		if absf(_shown_distance - distance) < 0.02:
			_shown_distance = distance
		_place()


## 1 in the open, falling to nothing at the limit that a turn of this sign is heading for.
func _room(way: float) -> float:
	return clampf(((HIGHEST - pitch_deg) if way > 0.0 else (pitch_deg - LOWEST)) / SOFT, 0.0, 1.0)


func orbit_by(delta_yaw_deg: float, delta_pitch_deg: float) -> void:
	yaw_deg = fposmod(yaw_deg + delta_yaw_deg, 360.0)
	pitch_deg = clampf(pitch_deg + delta_pitch_deg, LOWEST, HIGHEST)
	_place()


func zoom_by(delta_dist: float) -> void:
	distance = clampf(distance + delta_dist, min_distance, max_distance)


## Puts the view where `yaw_deg`, `pitch_deg` and `distance` say, at once.
func _update_transform() -> void:
	_shown_distance = distance
	_place()


func _place() -> void:
	var yr := deg_to_rad(yaw_deg)
	var pr := deg_to_rad(pitch_deg)
	var way := Vector3(cos(pr) * sin(yr), sin(pr), cos(pr) * cos(yr))
	# Bias toward the near end of the hull for bow and stern views.
	var focus := pivot_target
	focus.z += cos(yr) * cos(pr) * 46.0
	var nearest := _clear_distance(focus, way)
	# The larger of the two, with the corner between them rounded.
	var close := maxf(12.0 - absf(_shown_distance - nearest), 0.0)
	global_position = focus + way * (maxf(_shown_distance, nearest) + close * close / 48.0)
	global_position.y = maxf(global_position.y, ABOVE_SEA)
	look_at(focus, Vector3.UP)


## How far from `focus` a view in this direction is clear of the ship.
func _clear_distance(focus: Vector3, way: Vector3) -> float:
	var near := 0.0
	var far := 260.0
	for i in 16:
		var middle := (near + far) * 0.5
		if is_in_ship(focus + way * middle):
			near = middle
		else:
			far = middle
	return far


func is_in_ship(at: Vector3) -> bool:
	var p := (at - Vector3(0.0, KEEP_OUT_Y, 0.0)) / KEEP_OUT
	p *= p
	return p.dot(p) < 1.0
