extends Node3D

## Tactile 3D Chadburn Engine Order Telegraph interaction on Titanic's Navigating Bridge.
## Supports arrow keys, A/D, mouse drag, or button clicks. Animates the brass OrderLever
## immediately with a double brass gong, then receives a delayed red ReplyPointer confirmation
## from the Engine Room six decks below.

signal interaction_closed(open_dossier: bool)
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

var _order_lever: Node3D
var _reply_pointer: Node3D
var _current_index: int = 6 # Start at FULL AHEAD (cruising on April 14!)
var _reply_index: int = 6
var _is_active: bool = false
var _dragging: bool = false
var _drag_accum: float = 0.0
var _reply_seq: int = 0
var _demo_running: bool = false

var _lever_angle_deg: float = 72.0
var _reply_angle_deg: float = 72.0


func _ready() -> void:
	add_to_group("mini_interaction")
	_find_pivots()
	_apply_angles()


func _find_pivots() -> void:
	_order_lever = find_child("OrderLever", true, false) as Node3D
	_reply_pointer = find_child("ReplyPointer", true, false) as Node3D


func get_interaction_id() -> String:
	return "engine_telegraph"


func get_current_order_label() -> String:
	return str(ORDERS[_current_index]["label"])


func get_reply_order_label() -> String:
	return str(ORDERS[_reply_index]["label"])


func start_interaction() -> void:
	_is_active = true
	_dragging = false
	_demo_running = false
	GameState.mark_fact_discovered("bridge_engine_telegraphs")
	GameState.mark_interaction_completed("engine_telegraph")
	GameState.post_caption("Bridge Telegraph active — move the lever to signal the Engine Room.", 3.5)


func end_interaction(open_dossier: bool = false) -> void:
	_is_active = false
	_dragging = false
	_demo_running = false
	interaction_closed.emit(open_dossier)


func handle_interaction_input(event: InputEvent) -> bool:
	if not _is_active:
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
	AudioManager.play_sfx("telegraph_bell", -4.0)
	GameState.post_caption("[Bridge Gong] Officer signals: %s — awaiting Engine Room reply..." % label, 3.0)
	order_sent.emit(label, "Awaiting Engine Room acknowledgment...")

	_reply_seq += 1
	var my_seq := _reply_seq
	var delay := 0.25 if GameState.is_reduced_motion() else 0.90
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if my_seq != _reply_seq:
			return
		_reply_index = _current_index
		AudioManager.play_sfx("telegraph_reply", -5.0)
		GameState.post_caption("[Engine Room Reply] %s" % reply_txt, 4.2)
		order_sent.emit(label, reply_txt)
	)


func play_captioned_demo() -> void:
	if _demo_running:
		return
	_demo_running = true
	set_order_index(3) # STOP
	get_tree().create_timer(1.7).timeout.connect(func() -> void:
		if not _is_active:
			_demo_running = false
			return
		set_order_index(0) # FULL ASTERN
		_demo_running = false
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
