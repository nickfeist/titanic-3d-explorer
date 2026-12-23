extends MiniInteraction

## The General Room piano: one octave from middle C, a lid, and a short tune.
## Place it at the hinge of PianoKeys, inside a room that has PianoKeys and PianoLid.
## Notes ring until they fade, as they do with the right-hand pedal down.

## Keys went down or up, the lid moved, or the tune started or stopped.
signal piano_changed

const NOTE_NAMES: Array[String] = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B", "C"]
const SOUNDS: Array[String] = ["piano_c4", "piano_cs4", "piano_d4", "piano_ds4", "piano_e4", "piano_f4", "piano_fs4",
	"piano_g4", "piano_gs4", "piano_a4", "piano_as4", "piano_b4", "piano_c5"]
const BLACK: Array[int] = [1, 3, 6, 8, 10]
## By position on the keyboard, so they form a piano on any layout. key_label() gives the letter.
const KEYS: Array[int] = [KEY_A, KEY_W, KEY_S, KEY_E, KEY_D, KEY_F, KEY_T, KEY_G, KEY_Y, KEY_H, KEY_U, KEY_J, KEY_K]
const TUNE_KEY := KEY_P
const LID_KEY := KEY_L

## The model's keyboard, in metres from the PianoKeys hinge: 52 white keys from A, so middle C is the 24th.
const PITCH := 1.222 / 52.0
const MIDDLE_C := -0.611 + PITCH * 23.5
const WHITE_TOP := 0.022
const BLACK_TOP := 0.0325
const WHITE_DEPTH := Vector2(0.002, 0.178)
const BLACK_DEPTH := Vector2(0.002, 0.084)

const LID_SHUT := deg_to_rad(98.0)
const LID_SECONDS := 0.5
const NOTE_DB := -4.0
const LOWER_DB := -10.0

## "Home, Sweet Home", Henry Bishop, 1823: the first eight bars, moved to C to fit the octave.
## [melody, lower part, beats], as semitones above middle C, or -1 for none.
const TUNE_NAME := "Home, Sweet Home, by Henry Bishop"
const BEAT := 0.55
const TUNE := [
	[0, -1, 0.5], [2, -1, 0.5],
	[4, 0, 1.5], [5, 2, 0.5], [5, 2, 1.0], [9, 5, 1.0],
	[7, 4, 2.0], [4, 0, 1.0], [7, 4, 1.0],
	[5, 2, 1.5], [4, 0, 0.5], [5, 2, 1.0], [2, -1, 1.0],
	[4, 0, 2.0], [-1, -1, 1.0], [0, -1, 0.5], [2, -1, 0.5],
	[4, 0, 1.5], [5, 2, 0.5], [5, 2, 1.0], [9, 5, 1.0],
	[7, 4, 2.0], [4, 0, 1.0], [7, 4, 1.0],
	[5, 2, 1.5], [4, 0, 0.5], [5, 2, 1.0], [2, -1, 1.0],
	[0, -1, 3.0],
]

var lid_open := true
var tune_playing := false
## The panel, so that a click on it is not also a click on the piano behind.
var panel: Control

## What is holding a key down ("key 65", "mouse", "tune 0") -> note.
var _held: Dictionary = {}
var _markers: Array[MeshInstance3D] = []
var _range_mark: MeshInstance3D
var _lid: Node3D


func _ready() -> void:
	var room: Node = self
	while room != null and not room.is_in_group("room_space"):
		room = room.get_parent()
	if room != null:
		_lid = room.find_child("PianoLid", true, false) as Node3D
	_build_markers()


# --- The activity ---

func _play() -> void:
	_range_mark.show()
	_show_state()


func _reset() -> void:
	_held.clear()
	tune_playing = false
	lid_open = true
	_place_lid()
	_range_mark.visible = is_active
	_show_state()


func _play_demo() -> void:
	_move_lid(false)
	after(1.4, _move_lid.bind(true))
	for i in 3:
		after(2.6 + 0.5 * i, press.bind([0, 4, 7][i], "tune %d" % i))
	after(5.0, _let_go_of_tune)
	after(5.6, _start_tune.bind(finish_demo))


func handle_interaction_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		return _use_key(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			var was_held := _held.has("mouse")
			release("mouse")
			return was_held
		if panel != null and panel.visible and panel.get_global_rect().has_point(event.position):
			return false
		var note := note_at(event.position)
		if note >= 0:
			press(note, "mouse")
			return true
	return false


func _use_key(event: InputEventKey) -> bool:
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var note := KEYS.find(code)
	if not event.pressed:
		release("key %d" % code)
		return note >= 0
	if event.is_command_or_control_pressed() or event.alt_pressed or (note < 0 and code not in [TUNE_KEY, LID_KEY]):
		return false
	if event.echo:
		return true
	if note >= 0:
		press(note, "key %d" % code)
	elif code == TUNE_KEY:
		toggle_tune()
	else:
		toggle_lid()
	return true


func cancel_held_inputs() -> void:
	for source: String in _held.keys():
		if not source.begins_with("tune"):
			_held.erase(source)
	_show_state()


# --- Playing ---

## `source` is whatever holds the key down. Two of them may hold the same key.
func press(note: int, source: String, volume_db := NOTE_DB) -> void:
	if not is_active or not lid_open:
		return
	_held[source] = note
	play_sound(SOUNDS[note], "[Piano] %s" % (TUNE_NAME if tune_playing else _names_held()), volume_db)
	_show_state()


func release(source: String) -> void:
	if _held.erase(source):
		_show_state()


func is_held(note: int) -> bool:
	return note in _held.values()


func toggle_tune() -> void:
	var was_playing := tune_playing
	_stop_playing()
	if was_playing:
		_show_state()
	elif lid_open:
		_start_tune(Callable())
	else:
		_move_lid(true)
		after(LID_SECONDS + 0.1, _start_tune.bind(Callable()))


func toggle_lid() -> void:
	_stop_playing()
	_move_lid(not lid_open)


## Stops the tune or demonstration, and every note, but leaves the lid where it was going.
func _stop_playing() -> void:
	stop_work()
	_held.clear()
	tune_playing = false
	_place_lid()


func _start_tune(done: Callable) -> void:
	tune_playing = true
	var at := 0.0
	for step: Array in TUNE:
		var seconds: float = step[2] * BEAT
		after(at, _play_step.bind(step))
		# Up a little early, so that a repeated note is seen to be struck again.
		after(at + seconds * 0.85, _let_go_of_tune)
		at += seconds
	after(at, _end_tune.bind(done))
	_show_state()


func _play_step(step: Array) -> void:
	for part in 2:
		if step[part] >= 0:
			press(step[part], "tune %d" % part, [NOTE_DB, LOWER_DB][part])


func _let_go_of_tune() -> void:
	for source: String in _held.keys():
		if source.begins_with("tune"):
			_held.erase(source)
	_show_state()


func _end_tune(done: Callable) -> void:
	tune_playing = false
	_show_state()
	if done.is_valid():
		done.call()


# --- The lid ---

func _move_lid(open: bool) -> void:
	lid_open = open
	_held.clear()
	if _lid != null:
		animate(_lid, ^"rotation:x", 0.0 if open else LID_SHUT, LID_SECONDS)
	_show_state()


func _place_lid() -> void:
	if _lid != null:
		_lid.rotation.x = 0.0 if lid_open else LID_SHUT


# --- What is shown ---

func _names_held() -> String:
	var notes: Array = []
	for note: int in _held.values():
		if note not in notes:
			notes.append(note)
	notes.sort()
	return " ".join(notes.map(func(note: int) -> String: return NOTE_NAMES[note] if note < 12 else "high C"))


func _show_state() -> void:
	for note in _markers.size():
		_markers[note].visible = is_held(note)
	if not lid_open:
		set_status("The lid is shut")
	elif _held.is_empty():
		set_status(TUNE_NAME if tune_playing else "One octave from middle C")
	else:
		set_status("Playing: " + _names_held())
	piano_changed.emit()


## The letter printed on a key of this visitor's keyboard.
static func key_label(code: int) -> String:
	if DisplayServer.get_name() != "headless":
		var printed := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		if printed != KEY_NONE:
			return OS.get_keycode_string(printed)
	return OS.get_keycode_string(code)


## White keys sit in a row. A black key sits between the two beside it.
static func offset_of(note: int) -> float:
	var whites := range(note).filter(func(n: int) -> bool: return n not in BLACK).size()
	return whites - 0.5 if note in BLACK else float(whites)


## The key under a point on the screen, or -1.
func note_at(point: Vector2) -> int:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not lid_open:
		return -1
	var from := to_local(camera.project_ray_origin(point))
	var way := to_local(camera.project_ray_origin(point) + camera.project_ray_normal(point)) - from
	if way.y >= -0.01:
		return -1
	for black: bool in [true, false]:
		var hit := from + way * (((BLACK_TOP if black else WHITE_TOP) - from.y) / way.y)
		var depth := BLACK_DEPTH if black else WHITE_DEPTH
		if hit.z < depth.x or hit.z > depth.y:
			continue
		for note in SOUNDS.size():
			var reach := 0.0062 if black else PITCH * 0.5
			if (note in BLACK) == black and absf(hit.x - MIDDLE_C - PITCH * offset_of(note)) <= reach:
				return note
	return -1


## The model's keyboard is one piece, so a pressed key is shown by a lit slip laid over it.
func _build_markers() -> void:
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(0.95, 0.5, 0.08)
	lit.emission_enabled = true
	lit.emission = Color(1.0, 0.45, 0.05)
	lit.emission_energy_multiplier = 0.35
	lit.roughness = 0.5
	for note in SOUNDS.size():
		var x := MIDDLE_C + PITCH * offset_of(note)
		if note in BLACK:
			_markers.append(_slip(Vector3(x, BLACK_TOP + 0.0006, 0.041), Vector3(0.0108, 0.0012, 0.078), lit))
		else:
			_markers.append(_slip(Vector3(x, WHITE_TOP + 0.0006, 0.139), Vector3(PITCH - 0.003, 0.0012, 0.074), lit))
	# A thin line in front of the keys shows which octave can be played.
	_range_mark = _slip(Vector3(MIDDLE_C + PITCH * 3.5, WHITE_TOP + 0.0006, 0.194), Vector3(PITCH * 8.0, 0.0012, 0.003), lit)


func _slip(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	var slip := MeshInstance3D.new()
	slip.mesh = box
	slip.position = at
	slip.layers = 2
	slip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	slip.hide()
	add_child(slip)
	return slip
