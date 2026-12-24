extends InteractionOverlay

## The marks being formed, the text decoded so far, a key to tap, and buttons that need no
## timing. A table of the code can be opened above them.

const Morse := preload("res://scripts/interactions/mini_interactions/morse_key.gd")
const TABLE_COLUMNS := 9

var _marks: Label
var _text: Label
var _table: GridContainer
var _tap_button: Button
var _pace_button: Button
var _table_button: Button


func get_title() -> String:
	return "The Morse key"


func first_focus() -> Control:
	return _tap_button


func _build_controls(area: VBoxContainer) -> void:
	interaction.panel = self
	_table = GridContainer.new()
	_table.columns = TABLE_COLUMNS
	_table.add_theme_constant_override("h_separation", 30)
	_table.add_theme_constant_override("v_separation", 2)
	_column.add_child(_table) # Over the whole width, above the rest.
	_column.move_child(_table, 0)
	for sign_name: String in Morse.CODE:
		if sign_name.length() == 1:
			var entry := add_label(_table, "%s    %s" % [sign_name, Morse.written(Morse.CODE[sign_name])], 18, Kit.ON_PICTURE["text"])
			entry.autowrap_mode = TextServer.AUTOWRAP_OFF

	_marks = add_label(area, "", 28, Kit.ON_PICTURE["brass"])
	_text = add_label(area, "", 23, Kit.ON_PICTURE["text"])

	var row := add_row(area)
	_tap_button = add_button(row, "Key [%s]" % Morse.key_label(Morse.TAP_KEY), func() -> void: pass, true)
	_tap_button.button_down.connect(func() -> void: interaction.key_down("button"))
	_tap_button.button_up.connect(func() -> void: interaction.key_up("button"))
	add_button(row, "Dot [%s]" % Morse.key_label(Morse.DOT_KEY), interaction.add_dot)
	add_button(row, "Dash [%s]" % Morse.key_label(Morse.DASH_KEY), interaction.add_dash)
	add_button(row, "Next letter [%s]" % Morse.key_label(Morse.NEXT_KEY), interaction.next_letter)
	add_button(row, "Erase [%s]" % Morse.key_label(Morse.ERASE_KEY), interaction.erase)

	row = add_row(area)
	add_button(row, "Hear CQD [%s]" % Morse.key_label(Morse.CQD_KEY), interaction.play_example.bind("CQD"))
	add_button(row, "Hear SOS [%s]" % Morse.key_label(Morse.SOS_KEY), interaction.play_example.bind("SOS"))
	_pace_button = add_button(row, "", interaction.toggle_pace)
	_table_button = add_button(row, "", interaction.toggle_table)
	interaction.morse_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var letter: String = Morse.decode(interaction.marks)
	if interaction.marks == "":
		_marks.text = "Key down" if interaction.is_down() else "No marks yet"
	else:
		_marks.text = Morse.written(interaction.marks) + ("   =  " + letter if letter != "" else "")
	_text.text = "Decoded: " + (interaction.text if interaction.text != "" else "nothing yet")
	_pace_button.text = "Tapping: %s [%s]" % ["slow" if interaction.slow else "normal", Morse.key_label(Morse.PACE_KEY)]
	_table_button.text = "%s code [%s]" % ["Hide" if interaction.table_shown else "Show", Morse.key_label(Morse.TABLE_KEY)]
	_table.visible = interaction.table_shown
