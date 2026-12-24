class_name FolioText
extends KitText

## A KitText as wide as the column it stands in. `note` sets it small, for credits and sources.

const NOTE := 19.0

var note: bool
var apart := 9  ## Space between the paragraphs of a note.


func _init(words: String = "", type_style: int = KitType.READING, color_role: String = "text", as_note: bool = false) -> void:
	super(words, type_style, color_role)
	note = as_note
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _restyle() -> void:
	super()
	custom_minimum_size.x = 0.0
	if note:
		add_theme_font_size_override("font_size", note_size())
	add_theme_constant_override("paragraph_spacing", apart if note else 0)
	add_theme_constant_override("line_spacing", -8 if style == KitType.HEADING else 4 if note else 5)


static func note_size() -> int:
	return roundi(NOTE * Kit.text_scale())


## How high `words` stand in a column `wide` pixels across.
static func high(words: String, wide: float, as_note: bool = false) -> float:
	if words.is_empty():
		return 0.0
	var px := note_size() if as_note else KitType.size(KitType.READING)
	var face := KitType.font(KitType.READING)
	var lines := roundf(face.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, wide, px).y / face.get_height(px))
	return lines * (face.get_height(px) + (4.0 if as_note else 5.0))
