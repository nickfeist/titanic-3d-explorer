extends MiniInteraction

## The Crow's Nest bell and telephone. Ring the bell as often as you like, lift the telephone
## and report to the bridge. The words are those Frederick Fleet gave the British inquiry
## (questions 17285 and 17286). This shows how the signal was sent, and stops there.

## The strokes, the call or the words spoken have changed.
signal signals_changed

enum Call { HUNG_UP, RINGING, ASKED, REPORTED, THANKED }

const BELL_KEY := KEY_B
const TELEPHONE_KEY := KEY_T
const REPORT_KEY := KEY_R

const MEANING := "Three strokes meant something right ahead."
const COUNTS: Array[String] = ["No strokes", "One stroke", "Two strokes", "Three strokes"]

## The clapper's angle as it meets the bell, in radians.
const STRIKE := 0.46
const STRIKE_SECONDS := 0.08
const LIFT_SECONDS := 0.4
## Handset, relative to its mount: hanging, and held up to speak.
const HUNG := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.005, 0.146))
const HELD := Vector3(-0.03, 0.30, 0.25)
const HELD_TILT := Vector3(-0.42, 0.25, 0.30)
const CORD_FROM := Vector3(-0.060, -0.150, 0.062)
const CORD_END := Vector3(0.0, -0.100, -0.010)
## The small parts cannot be made out from farther away than this.
const VISIBLE_TO := 90.0

const RING_AFTER := 0.9
const ANSWER_AFTER := 2.6
const THANKS_AFTER := 1.7
const HANG_UP_AFTER := 2.0

var strokes := 0
var call_state := Call.HUNG_UP
## What has been said in this call: [speaker, words].
var spoken: Array[Array] = []
## The overlay, so that a click on its panel is not taken for a click on the bell behind it.
var panel: Control

## 0 at rest, 1 against the bell.
var swing := 0.0:
	set(value):
		swing = value
		if _clapper != null:
			_clapper.rotation.z = STRIKE * swing
			_rope.rotation.z = -STRIKE * swing * 0.85
## 0 on its hook, 1 held up.
var lift := 0.0:
	set(value):
		lift = value
		if _handset != null:
			_place_handset()

## Goes up with each call and each hanging up, so that an old call cannot go on.
var _call_id := 0
var _view := ""

@onready var _clapper: Node3D = find_child("BellClapper", true, false)
@onready var _rope: Node3D = find_child("BellRope", true, false)
@onready var _bell: Node3D = find_child("LookoutBell", true, false)
@onready var _handset: Node3D = find_child("TelephoneHandset", true, false)
@onready var _cord: Node3D = find_child("TelephoneCord", true, false)


func _ready() -> void:
	for part: GeometryInstance3D in find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = VISIBLE_TO
	_place_handset()


func _play() -> void:
	_look("Bell")
	set_status("Ring the bell. %s" % MEANING)
	signals_changed.emit()


func _reset() -> void:
	strokes = 0
	call_state = Call.HUNG_UP
	spoken.clear()
	_call_id += 1
	swing = 0.0
	lift = 0.0
	_view = ""


## Three strokes, then the call.
func _play_demo() -> void:
	_look("Bell")
	set_status("Three strokes on the bell, then the telephone.")
	signals_changed.emit()
	for i in 3:
		after(0.7 + 0.9 * i, _strike)
	var lifted := 4.4
	after(lifted, _lift_telephone)
	var reported := lifted + ANSWER_AFTER + 1.6
	after(reported, _report)
	after(reported + THANKS_AFTER + HANG_UP_AFTER + 0.5, finish_demo)


func handle_interaction_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		if event.is_command_or_control_pressed() or event.alt_pressed:
			return false
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		var action: Callable = {BELL_KEY: ring, TELEPHONE_KEY: use_telephone, REPORT_KEY: report}.get(code, Callable())
		if not action.is_valid():
			return false
		if event.pressed and not event.echo:
			action.call()
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if panel != null and panel.get_global_rect().has_point(event.position):
			return false
		if _is_near(event.position, _bell.to_global(Vector3(0, 0.13, 0)), 0.19):
			ring()
			return true
		if _is_near(event.position, _handset.global_position, 0.17):
			use_telephone()
			return true
	return false


# --- What a visitor does. Any of these takes over from the demonstration. ---

func ring() -> void:
	_take_over()
	_strike()


func use_telephone() -> void:
	_take_over()
	if call_state == Call.HUNG_UP:
		_lift_telephone()
	else:
		_hang_up()


func report() -> void:
	_take_over()
	if call_state == Call.HUNG_UP:
		set_status("Lift the telephone first.")
	elif call_state == Call.RINGING:
		set_status("Wait for the bridge to answer.")
	else:
		_report()


func _take_over() -> void:
	if demo_running:
		replay()


# --- The bell ---

func _strike() -> void:
	strokes += 1
	_look("Bell")
	var count := COUNTS[strokes] if strokes < COUNTS.size() else "%d strokes" % strokes
	var three := strokes == 3
	play_sound("lookout_bell", "[Bell] Three strokes: something right ahead." if three else "[Bell] %s." % count)
	set_status("Three strokes: something right ahead. Now lift the telephone." if three else "%s. %s" % [count, MEANING])
	if not GameState.is_reduced_motion():
		var mine := strokes
		swing = 0.0
		animate(self, ^"swing", 1.0, STRIKE_SECONDS)
		after(STRIKE_SECONDS, func() -> void:
			if mine == strokes:
				animate(self, ^"swing", 0.0, 0.45)
		)
	signals_changed.emit()


# --- The telephone ---

func _lift_telephone() -> void:
	_call_id += 1
	call_state = Call.RINGING
	spoken.clear()
	_look("Telephone")
	animate(self, ^"lift", 1.0, LIFT_SECONDS)
	play_sound("telephone_lift", "[Telephone] The telephone is lifted.")
	set_status("Ringing the bridge.")
	_in_this_call(RING_AFTER, func() -> void: play_sound("telephone_ring", "[Telephone] Ringing the bridge."))
	_in_this_call(ANSWER_AFTER, func() -> void:
		call_state = Call.ASKED
		_say("Bridge", "What do you see?")
		set_status("The bridge has answered. Give your report.")
	)
	signals_changed.emit()


func _report() -> void:
	if call_state != Call.ASKED:
		return
	call_state = Call.REPORTED
	_say("Lookout", "Iceberg right ahead.")
	set_status("The report is given.")
	_in_this_call(THANKS_AFTER, func() -> void:
		call_state = Call.THANKED
		_say("Bridge", "Thank you.")
		set_status("The bridge has the report.")
		_in_this_call(HANG_UP_AFTER, func() -> void:
			_hang_up()
			set_status("Fleet said that he then kept the lookout again.")
		)
	)


func _hang_up() -> void:
	_call_id += 1
	call_state = Call.HUNG_UP
	_look("Telephone")
	animate(self, ^"lift", 0.0, LIFT_SECONDS)
	play_sound("telephone_lift", "[Telephone] The telephone is hung up.")
	set_status("The telephone is back on its hook.")
	signals_changed.emit()


func _say(speaker: String, words: String) -> void:
	spoken.append([speaker, words])
	GameState.post_caption("[%s] \"%s\"" % [speaker, words], 4.0)
	signals_changed.emit()


func _in_this_call(seconds: float, what: Callable) -> void:
	var mine := _call_id
	after(seconds, func() -> void:
		if mine == _call_id:
			what.call()
	)


# --- The model and the camera ---

func _place_handset() -> void:
	var tilt := Basis.from_euler(HELD_TILT * lift)
	_handset.transform = Transform3D(tilt, HUNG.origin.lerp(HELD, lift))
	# The cord is one metre long along its own Z axis, and sags towards its own -Y.
	var along := _handset.transform * CORD_END - CORD_FROM
	var down := Vector3(0.0, -1.0, 0.6)
	var up := -(down - along * (down.dot(along) / along.length_squared())).normalized()
	_cord.transform = Transform3D(Basis(up.cross(along.normalized()), up, along), CORD_FROM)


## The bell and the telephone are on opposite sides of the nest, so the camera turns to each.
func _look(at: String) -> void:
	if at == _view or not is_active:
		return
	_view = at
	var rig := get_tree().root.find_child("CameraRig", true, false)
	if rig != null and rig.get_mode_name() == "inspect":
		rig.enter_inspect_focus((get_node(at + "Pose") as Node3D).global_position, (get_node(at + "Focus") as Node3D).global_position, 1)


func _is_near(click: Vector2, point: Vector3, radius: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(point):
		return false
	var from := camera.project_ray_origin(click)
	return Geometry3D.get_closest_point_to_segment(point, from, from + camera.project_ray_normal(click) * 4.0).distance_to(point) < radius


## The letter printed on that key of the visitor's keyboard.
static func key_label(code: int) -> String:
	if DisplayServer.get_name() != "headless":
		var printed := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		if printed != KEY_NONE:
			return OS.get_keycode_string(printed)
	return OS.get_keycode_string(code)
