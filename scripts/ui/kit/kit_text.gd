class_name KitText
extends Label

## A label in one of the named styles. Follows the text size and the page's colours.

var style: int
var role: String


func _init(words: String = "", type_style: int = KitType.READING, color_role: String = "text") -> void:
	style = type_style
	role = color_role
	text = words
	uppercase = KitType.STYLES[style][4]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if style == KitType.READING:
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_theme_constant_override("line_spacing", 6)


func _ready() -> void:
	GameState.settings_changed.connect(_restyle)
	_restyle()


func _restyle() -> void:
	KitType.apply(self, style)
	add_theme_color_override("font_color", Kit.color(self, role))
	if style == KitType.READING:
		custom_minimum_size.x = minf(KitType.measure(), 860.0)
