extends InteractionOverlay

## One octave to play with the mouse, or with the arrow keys and Enter. Each key shows its
## note and its letter. A pressed key moves down and shows a dot as well as changing colour.

const Piano := preload("res://scripts/interactions/mini_interactions/piano.gd")
const WHITE_KEY := Vector2(92, 132)
const BLACK_KEY := Vector2(70, 72)
const DROP := 5.0
const LIT := Color(1.0, 0.72, 0.28)
const INK := Color(0.08, 0.08, 0.1)
const IVORY := Color(0.96, 0.94, 0.88)

var _keys: Array[Button] = []
var _tune_button: Button
var _lid_button: Button


func get_title() -> String:
	return "The piano"


func first_focus() -> Control:
	return _keys[0] if not _keys[0].disabled else _lid_button


func _build_controls(area: VBoxContainer) -> void:
	interaction.panel = self
	var board := Control.new()
	board.custom_minimum_size = Vector2(WHITE_KEY.x * 8.0, WHITE_KEY.y + DROP)
	area.add_child(board)
	for note in Piano.SOUNDS.size():
		_keys.append(_make_key(board, note))
	# Black keys lie over the white ones, and take the mouse first.
	for note: int in Piano.BLACK:
		board.move_child(_keys[note], -1)

	var row := add_row(area)
	_tune_button = add_button(row, "", interaction.toggle_tune)
	_lid_button = add_button(row, "", interaction.toggle_lid)

	# Arrow keys move along the octave, and Tab leaves it.
	for note in _keys.size():
		var key := _keys[note]
		var left := _keys[maxi(note - 1, 0)]
		var right := _keys[mini(note + 1, _keys.size() - 1)]
		key.focus_neighbor_left = key.get_path_to(left)
		key.focus_neighbor_right = key.get_path_to(right)
		key.focus_neighbor_bottom = key.get_path_to(_tune_button)
		key.focus_neighbor_top = key.get_path_to(key)
		key.focus_next = key.get_path_to(_tune_button)
	_tune_button.focus_previous = _tune_button.get_path_to(_keys[0])
	_tune_button.focus_neighbor_top = _tune_button.get_path_to(_keys[0])
	_lid_button.focus_neighbor_top = _lid_button.get_path_to(_keys[0])
	interaction.piano_changed.connect(_refresh)
	_refresh()


func _make_key(board: Control, note: int) -> Button:
	var black := note in Piano.BLACK
	var key := Button.new()
	key.name = "Key%d" % note
	key.size = BLACK_KEY if black else WHITE_KEY - Vector2(3, 0)
	key.position.x = WHITE_KEY.x * (Piano.offset_of(note) + 0.5) - key.size.x * 0.5
	key.alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.clip_text = true
	key.button_down.connect(func() -> void: interaction.press(note, "button %d" % note))
	key.button_up.connect(func() -> void: interaction.release("button %d" % note))
	key.add_theme_font_override("font", KitType.font(KitType.KEY))
	_follow_text_size(key, 16)
	key.focus_entered.connect(_refresh)
	key.focus_exited.connect(_refresh)
	board.add_child(key)
	return key


func _refresh() -> void:
	for note in _keys.size():
		var key := _keys[note]
		var down: bool = interaction.is_held(note)
		key.text = "%s%s\n[%s]" % ["● " if down else "", Piano.NOTE_NAMES[note], Piano.key_label(Piano.KEYS[note])]
		key.position.y = DROP if down else 0.0
		key.disabled = not interaction.lid_open
		_paint(key, note in Piano.BLACK, down)
	_tune_button.text = "%s [%s]" % ["Stop the tune" if interaction.tune_playing else "Hear a tune", Piano.key_label(Piano.TUNE_KEY)]
	_lid_button.text = "%s the lid [%s]" % ["Shut" if interaction.lid_open else "Open", Piano.key_label(Piano.LID_KEY)]


func _paint(key: Button, black: bool, down: bool) -> void:
	var face := LIT if down else (INK if black else IVORY)
	var ink := IVORY if black and not down else INK
	var style := StyleBoxFlat.new()
	style.bg_color = face
	style.border_color = Color(0.05, 0.05, 0.07)
	style.set_border_width_all(1)
	style.border_width_bottom = 5 if not down else 1 # The front of the key.
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.set_content_margin_all(3)
	if key.has_focus():
		style.border_color = Kit.ON_PICTURE["brass"]
		style.border_width_bottom = 7
	# White keys are named at the front, clear of the black keys.
	style.content_margin_top = 3.0 if black else BLACK_KEY.y
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		key.add_theme_stylebox_override(state, style)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		key.add_theme_color_override(colour, ink)
	key.add_theme_color_override("font_disabled_color", Color(ink, 0.45))
