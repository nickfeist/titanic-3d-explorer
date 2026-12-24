class_name ChartText
extends KitText

## A KitText that is as wide as the chart's side sheet, not as a page.


func _init(words: String = "", type_style: int = KitType.READING, color_role: String = "text") -> void:
	super(words, type_style, color_role)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _restyle() -> void:
	super()
	custom_minimum_size.x = 0.0
	add_theme_constant_override("line_spacing", -8 if style == KitType.HEADING else 3)
