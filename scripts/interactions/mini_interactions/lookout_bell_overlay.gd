extends InteractionOverlay

## Bell, telephone and report, with the words of the call written out below them.

const Bell := preload("res://scripts/interactions/mini_interactions/lookout_bell.gd")
const SOURCE := "Words as Frederick Fleet gave them to the British inquiry. Others recalled parts of the call differently: choose Read more."
const BEFORE_CALL := "The telephone goes straight to the wheelhouse on the bridge."

var _bell_button: Button
var _telephone_button: Button
var _words: Label
var _note: Label


func get_title() -> String:
	return "Crow's Nest bell and telephone"


func first_focus() -> Control:
	return _bell_button


func _build_controls(area: VBoxContainer) -> void:
	interaction.panel = self
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	area.add_child(row)
	_bell_button = add_button(row, "Ring the bell [%s]" % Bell.key_label(Bell.BELL_KEY), interaction.ring, true)
	_telephone_button = add_button(row, "", interaction.use_telephone)
	add_button(row, "Report: \"Iceberg right ahead\" [%s]" % Bell.key_label(Bell.REPORT_KEY), interaction.report)
	_words = add_label(area, "", 14, EdwardianTheme.COL_PARCHMENT)
	_note = add_label(area, "", 13, EdwardianTheme.COL_BRASS)
	interaction.signals_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	_telephone_button.text = "%s [%s]" % ["Lift the telephone" if interaction.call_state == Bell.Call.HUNG_UP else "Hang up", Bell.key_label(Bell.TELEPHONE_KEY)]
	var said: Array = interaction.spoken
	_words.text = BEFORE_CALL if said.is_empty() else "   ".join(said.map(func(line: Array) -> String: return "%s: \"%s\"" % line))
	_note.text = SOURCE
