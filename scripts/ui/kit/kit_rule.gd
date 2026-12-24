class_name KitRule
extends Control

## The printer's marks: a thin double rule, or the Art Nouveau tailpiece.

var ornament: bool


func _init(tailpiece: bool = false) -> void:
	ornament = tailpiece
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(384, 40) if ornament else Vector2(0, 6)
	if ornament:
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _draw() -> void:
	if ornament:
		draw_texture_rect(Kit.art("ornament"), Rect2(Vector2.ZERO, Vector2(size.y * 9.6, size.y)), false, Kit.color(self, "brass"))
		return
	var ink := Color(Kit.color(self, "text"), 0.55)
	Kit.hairline(self, 0, size.x, 0, ink, 2.0)
	Kit.hairline(self, 0, size.x, 5, Color(ink, 0.4))
