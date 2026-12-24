extends MiniInteraction

## The operating key in the Marconi Room. Tap it, or build each letter from buttons that need
## no timing, and see it decoded. It also plays the calls CQD and SOS.
##
## A press sounds once, when it is known to be a dot or a dash: a dot as the key comes up, a
## dash at the moment it has been held long enough. Both sounds are short and end by
## themselves, so nothing can go on sounding, however long the key is held.

## The marks, the text, the key or the pace have changed.
signal morse_changed

const TAP_KEY := KEY_SPACE
const DOT_KEY := KEY_D
const DASH_KEY := KEY_F
const NEXT_KEY := KEY_N
const ERASE_KEY := KEY_BACKSPACE
const CQD_KEY := KEY_1
const SOS_KEY := KEY_2
const PACE_KEY := KEY_P
const TABLE_KEY := KEY_T

## International Morse, as in ITU-R M.1677-1, Annex 1. SOS is one sign, sent without letter gaps.
const CODE := {
	"A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.", "G": "--.", "H": "....", "I": "..",
	"J": ".---", "K": "-.-", "L": ".-..", "M": "--", "N": "-.", "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.",
	"S": "...", "T": "-", "U": "..-", "V": "...-", "W": ".--", "X": "-..-", "Y": "-.--", "Z": "--..",
	"1": ".----", "2": "..---", "3": "...--", "4": "....-", "5": ".....",
	"6": "-....", "7": "--...", "8": "---..", "9": "----.", "0": "-----",
	"SOS": "...---...",
}
const MOST_MARKS := 9
const MOST_TEXT := 24
const MEANINGS := {
	"CQD": "CQD: the Marconi Company's distress call.",
	"SOS": "SOS: the international distress signal.",
	"MGY": "MGY: Titanic's own call sign.",
}

## Seconds. Slow tapping gives twice as long, and never ends a letter by itself.
const DASH_AFTER := 0.28
const SLOW_DASH_AFTER := 0.6
const LETTER_AFTER := 1.6
## Seconds from one mark to the next in the examples, slower than an operator would send.
const DOT_STEP := 0.3
const DASH_STEP := 0.5
const LETTER_GAP := 0.7

const DOWN_ANGLE := 0.05
const DOWN_SECONDS := 0.04
const PARTS: Array[String] = ["Morse_Arm", "Morse_KnobStem", "Morse_KnobCap"]
## Where the arm turns on its fulcrum, in the room's own metres.
const PIVOT := Vector3(0.52, 0.885, -1.43)
const KNOB := Vector3(0.52, 0.915, -1.31)

## Marks of the letter being formed, as "." and "-".
var marks := ""
## What has been decoded.
var text := ""
var slow := false
var table_shown := false
var example_playing := false
## The panel, so that a click on it is not also a click on the key behind.
var panel: Control

## 0 up, 1 pressed.
var press := 0.0:
	set(value):
		press = value
		_place_key()

var _held_by := ""
var _made_dash := false
## Goes up with each press and release, so that an old timer cannot act on a later press.
var _press_id := 0
## An example is still on show. The visitor's own first mark clears it.
var _shows_example := false
var _room: Node3D
## The three moving parts -> where each is with the key up.
var _rest: Dictionary = {}


func _ready() -> void:
	_room = get_parent().get_parent() as Node3D
	for part in PARTS:
		var node := _room.find_child(part, true, false) as Node3D
		if node != null:
			_rest[node] = _room.global_transform.affine_inverse() * node.global_transform


# --- The activity ---

func _play() -> void:
	set_status("Tap the key: short for a dot, long for a dash. Or use the buttons and take your time.")
	morse_changed.emit()


func _reset() -> void:
	_let_go()
	marks = ""
	text = ""
	example_playing = false
	_shows_example = false
	press = 0.0
	morse_changed.emit()


func _play_demo() -> void:
	_shows_example = true
	set_status("First the call Phillips began with.")
	var at := _send(1.6, ["C", "Q", "D"])
	after(at + 1.4, _say_next.bind("Then the ship's call sign, so that others knew who was calling."))
	at = _send(at + 3.4, ["M", "G", "Y"])
	after(at + 1.4, _say_next.bind("Later he sent SOS as well: nine marks with no gaps."))
	at = _send(at + 3.4, ["SOS"])
	after(at + 2.0, finish_demo)


func handle_interaction_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		return _use_key(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			var was_held := _held_by == "mouse"
			key_up("mouse")
			return was_held
		if panel != null and panel.visible and panel.get_global_rect().has_point(event.position):
			return false
		if _is_on_key(event.position):
			key_down("mouse")
			return true
	return false


func _use_key(event: InputEventKey) -> bool:
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == TAP_KEY and not event.pressed:
		key_up("space")
		return true
	if event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	var action: Callable = {
		TAP_KEY: key_down.bind("space"), DOT_KEY: add_dot, DASH_KEY: add_dash, NEXT_KEY: next_letter, ERASE_KEY: erase,
		CQD_KEY: play_example.bind("CQD"), SOS_KEY: play_example.bind("SOS"), PACE_KEY: toggle_pace, TABLE_KEY: toggle_table,
	}.get(code, Callable())
	if not action.is_valid():
		return false
	if event.pressed and not event.echo:
		action.call()
	return true


func cancel_held_inputs() -> void:
	if _held_by != "":
		_let_go()
		_wait_for_letter()
		morse_changed.emit()


# --- What a visitor does. Any of these takes over from an example. ---

## `source` is what holds the key down. A second one is ignored until the first lets go.
func key_down(source: String) -> void:
	if not is_active or _held_by != "":
		return
	_begin_mark()
	_held_by = source
	_made_dash = false
	_press_id += 1
	var mine := _press_id
	animate(self, ^"press", 1.0, DOWN_SECONDS)
	after(SLOW_DASH_AFTER if slow else DASH_AFTER, func() -> void:
		if mine == _press_id:
			_made_dash = true
			_add("-")
	)
	morse_changed.emit()


func key_up(source: String) -> void:
	if source != _held_by or source == "":
		return
	var was_dot := not _made_dash
	_let_go()
	if was_dot:
		_add(".")
	_wait_for_letter()
	morse_changed.emit()


func is_down() -> bool:
	return _held_by != ""


## Untimed: the letter waits until the visitor chooses Next letter.
func add_dot() -> void:
	_add_untimed(".")


func add_dash() -> void:
	_add_untimed("-")


## Ends the letter. With no letter begun, leaves a space between words.
func next_letter() -> void:
	if not is_active:
		return
	_take_over()
	_let_go()
	if marks != "":
		_end_letter()
	elif text != "" and not text.ends_with(" "):
		_write(" ")
		set_status("A space. Begin the next word.")
	morse_changed.emit()


## Takes back the last mark, or the last letter if none is begun.
func erase() -> void:
	if not is_active:
		return
	_take_over()
	_let_go()
	if marks != "":
		marks = marks.left(-1)
		set_status("The last mark is erased.")
	elif text != "":
		text = text.left(-1)
		set_status("The last letter is erased.")
	morse_changed.emit()


func toggle_pace() -> void:
	_let_go()
	slow = not slow
	set_status("Slow tapping: hold longer for a dash, and choose Next letter yourself." if slow
		else "Normal tapping: a pause ends the letter.")
	morse_changed.emit()


func toggle_table() -> void:
	table_shown = not table_shown
	morse_changed.emit()


func play_example(call_sign: String) -> void:
	if not is_active:
		return
	stop_work()
	_reset()
	example_playing = true
	_shows_example = true
	set_status("Playing %s." % call_sign)
	var signs := ["SOS"] if call_sign == "SOS" else Array(call_sign.split(""))
	after(_send(0.4, signs) + 0.1, func() -> void:
		example_playing = false
		morse_changed.emit()
	)
	morse_changed.emit()


# --- Marks and letters ---

func _add_untimed(mark: String) -> void:
	if not is_active:
		return
	_begin_mark()
	_let_go()
	_nod(0.12 if mark == "." else 0.3)
	_add(mark)
	morse_changed.emit()


func _add(mark: String) -> void:
	if marks.length() >= MOST_MARKS:
		set_status("No sign here has more than nine marks. Erase one, or choose Next letter.")
		return
	marks += mark
	var word := "dot" if mark == "." else "dash"
	play_sound("morse_dot" if mark == "." else "morse_dash", "[Morse key] %s" % spoken(marks), -8.0)
	var letter := decode(marks)
	set_status("A %s. That is %s so far." % [word, letter] if letter != "" else "A %s. No letter yet." % word)
	morse_changed.emit()


## After tapping, a pause ends the letter, unless the visitor chose slow tapping.
func _wait_for_letter() -> void:
	_press_id += 1
	if slow or marks == "":
		return
	var mine := _press_id
	after(LETTER_AFTER, func() -> void:
		if mine == _press_id and marks != "":
			_end_letter()
			morse_changed.emit()
	)


func _end_letter() -> void:
	var letter := decode(marks)
	if letter == "":
		set_status("%s is not a letter or number. Nothing is lost: try that one again." % written(marks))
	else:
		_write(letter)
		var meaning := ""
		for call_sign: String in MEANINGS:
			if text.ends_with(call_sign):
				meaning = MEANINGS[call_sign]
		if text.ends_with("SOS") and letter == "S":
			meaning += " The rule was to send it as one sign, without gaps."
		set_status(meaning if meaning != "" else "%s is %s." % [written(marks), letter])
		GameState.post_caption("[Morse key] %s" % text.strip_edges(), 3.0)
	marks = ""


func _write(letter: String) -> void:
	text = (text + letter).right(MOST_TEXT)


static func decode(signs: String) -> String:
	var found: Variant = CODE.find_key(signs)
	return "" if found == null else str(found)


## Marks as they are drawn, wide enough to tell apart.
static func written(signs: String) -> String:
	return " ".join(Array(signs.split("")).map(func(m: String) -> String: return "•" if m == "." else "—"))


static func spoken(signs: String) -> String:
	return " ".join(Array(signs.split("")).map(func(m: String) -> String: return "dot" if m == "." else "dash"))


# --- Examples ---

## Plans the signs from `at` seconds on, and returns when the last one is decoded.
func _send(at: float, signs: Array) -> float:
	for sign_name: String in signs:
		for mark: String in CODE[sign_name].split(""):
			after(at, _send_mark.bind(mark))
			at += DOT_STEP if mark == "." else DASH_STEP
		at += 0.2
		after(at, func() -> void:
			_end_letter()
			morse_changed.emit()
		)
		at += LETTER_GAP
	return at - LETTER_GAP


func _send_mark(mark: String) -> void:
	_nod(0.12 if mark == "." else 0.3)
	_add(mark)


func _say_next(line: String) -> void:
	_write(" ")
	set_status(line)
	morse_changed.emit()


func _take_over() -> void:
	if demo_running or example_playing:
		stop_work()
		_reset()


func _begin_mark() -> void:
	_take_over()
	if _shows_example:
		_shows_example = false
		text = ""


# --- The model ---

## The key goes down and comes up by itself.
func _nod(seconds: float) -> void:
	_press_id += 1
	var mine := _press_id
	animate(self, ^"press", 1.0, DOWN_SECONDS)
	after(seconds, func() -> void:
		if mine == _press_id:
			animate(self, ^"press", 0.0, DOWN_SECONDS)
	)


## Releases the key without adding a mark.
func _let_go() -> void:
	_press_id += 1
	_held_by = ""
	_made_dash = false
	if is_active and press > 0.0:
		animate(self, ^"press", 0.0, DOWN_SECONDS)
	else:
		press = 0.0


func _place_key() -> void:
	if _rest.is_empty() or not is_instance_valid(_room) or not _room.is_inside_tree():
		return
	var turn := Transform3D(Basis(Vector3.RIGHT, DOWN_ANGLE * press), Vector3.ZERO)
	var move := _room.global_transform * Transform3D(Basis.IDENTITY, PIVOT) * turn * Transform3D(Basis.IDENTITY, -PIVOT)
	for part: Node3D in _rest:
		if is_instance_valid(part) and part.is_inside_tree():
			part.global_transform = move * _rest[part]


func _is_on_key(click: Vector2) -> bool:
	var camera := get_viewport().get_camera_3d()
	var knob := _room.to_global(KNOB)
	if camera == null or camera.is_position_behind(knob):
		return false
	var from := camera.project_ray_origin(click)
	return Geometry3D.get_closest_point_to_segment(knob, from, from + camera.project_ray_normal(click) * 4.0).distance_to(knob) < 0.06


## The letter printed on that key of the visitor's keyboard.
static func key_label(code: int) -> String:
	if DisplayServer.get_name() != "headless":
		var printed := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		if printed != KEY_NONE:
			return OS.get_keycode_string(printed)
	return OS.get_keycode_string(code)
