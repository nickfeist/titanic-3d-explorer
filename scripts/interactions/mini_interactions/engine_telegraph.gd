extends MiniInteraction

## Tactile 3D Chadburn Engine Order Telegraph interaction on Titanic's Navigating Bridge.
## Supports arrow keys, A/D, mouse drag, or button clicks. Animates the brass OrderLever
## immediately with a double brass gong, then receives a delayed red ReplyPointer confirmation
## from the Engine Room six decks below.

signal order_sent(order_name: String, engine_reply_text: String)

const ORDERS: Array[Dictionary] = [
	{"id": "full_astern", "label": "FULL ASTERN", "angle_deg": -72.0, "reply": "Engine Room replies FULL ASTERN — reciprocating engines reversing steam."},
	{"id": "half_astern", "label": "HALF ASTERN", "angle_deg": -48.0, "reply": "Engine Room replies HALF ASTERN — easing steam astern."},
	{"id": "slow_astern", "label": "SLOW ASTERN", "angle_deg": -24.0, "reply": "Engine Room replies SLOW ASTERN — gentle astern revolutions."},
	{"id": "stop",        "label": "STOP",        "angle_deg": 0.0,   "reply": "Engine Room replies STOP — throttle valves shut; red STOP lamps lit in boiler rooms."},
	{"id": "slow_ahead",  "label": "SLOW AHEAD",  "angle_deg": 24.0,  "reply": "Engine Room replies SLOW AHEAD — maneuvering speed engaged."},
	{"id": "half_ahead",  "label": "HALF AHEAD",  "angle_deg": 48.0,  "reply": "Engine Room replies HALF AHEAD — wing engines at half steam."},
	{"id": "full_ahead",  "label": "FULL AHEAD",  "angle_deg": 72.0,  "reply": "Engine Room replies FULL AHEAD — 46,000 hp steam ahead (cruising ~21.5 knots)."},
]

const START_INDEX := 6 # FULL AHEAD (cruising on April 14!)

var _order_lever: Node3D
var _reply_pointer: Node3D
var _current_index: int = START_INDEX
var _reply_index: int = START_INDEX
var _dragging: bool = false
var _drag_accum: float = 0.0
var _reply_seq: int = 0

var _lever_angle_deg: float = 72.0
var _reply_angle_deg: float = 72.0


func _init() -> void:
	interaction_id = "engine_telegraph"
	fact_id = "bridge_engine_telegraphs"
	overlay_script = preload("res://scripts/ui/telegraph_overlay.gd")


func _ready() -> void:
	_find_pivots()
	_apply_angles()


func _find_pivots() -> void:
	_order_lever = find_child("OrderLever", true, false) as Node3D
	_reply_pointer = find_child("ReplyPointer", true, false) as Node3D


func get_current_order_index() -> int:
	return _current_index


func get_current_order_label() -> String:
	return str(ORDERS[_current_index]["label"])


func get_reply_order_label() -> String:
	return str(ORDERS[_reply_index]["label"])


func _play() -> void:
	_show_orders()
	GameState.post_caption("Bridge Telegraph active — move the lever to signal the Engine Room.", 3.5)


func _reset() -> void:
	_current_index = START_INDEX
	_reply_index = START_INDEX
	_lever_angle_deg = float(ORDERS[START_INDEX]["angle_deg"])
	_reply_angle_deg = _lever_angle_deg
	_apply_angles()
	_let_go()


## The lever stays where the visitor left it, and the Engine Room has answered.
func _settle() -> void:
	_reply_index = _current_index
	_let_go()


func cancel_held_inputs() -> void:
	_let_go()


func _let_go() -> void:
	_dragging = false
	_drag_accum = 0.0


func _show_orders() -> void:
	set_status("Bridge Order: %s   |   Engine Room Reply: %s" % [get_current_order_label(), get_reply_order_label()])


func handle_interaction_input(event: InputEvent) -> bool:
	if not is_active:
		return false
	if event is InputEventKey and event.pressed:
		var kc := (event as InputEventKey).keycode
		# The inspection camera faces the starboard dial, with AHEAD on the left.
		if kc == KEY_RIGHT or kc == KEY_D or kc == KEY_DOWN or kc == KEY_S:
			step_order(-1)
			return true
		elif kc == KEY_LEFT or kc == KEY_A or kc == KEY_UP or kc == KEY_W:
			step_order(1)
			return true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_drag_accum = 0.0
			return false # Allow UI overlay buttons to receive clicks cleanly!
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_drag_accum += mm.relative.x
		if absf(_drag_accum) >= 42.0:
			step_order(-1 if _drag_accum > 0.0 else 1)
			_drag_accum = 0.0
			return true
	return false


func step_order(delta_idx: int) -> void:
	var next_idx := clampi(_current_index + delta_idx, 0, ORDERS.size() - 1)
	if next_idx != _current_index:
		set_order_index(next_idx)


func set_order_index(idx: int) -> void:
	_current_index = clampi(idx, 0, ORDERS.size() - 1)
	var entry: Dictionary = ORDERS[_current_index]
	var label := str(entry["label"])
	var reply_txt := str(entry["reply"])
	play_sound("telegraph_bell", "[Bridge Gong] Officer signals: %s — awaiting Engine Room reply..." % label)
	_show_orders()
	order_sent.emit(label, "Awaiting Engine Room acknowledgment...")

	_reply_seq += 1
	var my_seq := _reply_seq
	var delay := 0.25 if GameState.is_reduced_motion() else 0.90
	after(delay, func() -> void:
		if my_seq != _reply_seq:
			return
		_reply_index = _current_index
		play_sound("telegraph_reply", "[Engine Room Reply] %s" % reply_txt, -5.0, 4.2)
		_show_orders()
		order_sent.emit(label, reply_txt)
	)


## The orders reported for the night of April 14: Stop, then Full Astern.
func _play_demo() -> void:
	set_order_index(3)
	after(1.7, func() -> void:
		set_order_index(0)
		finish_demo()
	)


func _process(delta: float) -> void:
	if _order_lever == null:
		_find_pivots()
	var target_lever := float(ORDERS[_current_index]["angle_deg"])
	var target_reply := float(ORDERS[_reply_index]["angle_deg"])
	if GameState.is_reduced_motion():
		_lever_angle_deg = target_lever
		_reply_angle_deg = target_reply
	else:
		_lever_angle_deg = lerpf(_lever_angle_deg, target_lever, clampf(delta * 10.0, 0.0, 1.0))
		_reply_angle_deg = lerpf(_reply_angle_deg, target_reply, clampf(delta * 8.0, 0.0, 1.0))
	_apply_angles()


func _apply_angles() -> void:
	if _order_lever != null:
		_order_lever.rotation_degrees.x = _lever_angle_deg
	if _reply_pointer != null:
		_reply_pointer.rotation_degrees.x = _reply_angle_deg
