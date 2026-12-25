class_name FolioLink
extends KitItem

## A KitItem for a smaller line: a link in small capitals under a picture, or a line of an index.

var style: int
var chosen := false:  ## Marked with a lozenge, as the open line of an index.
	set(on):
		chosen = on
		queue_redraw()


func _init(words: String = "", type_style: int = KitType.LABEL) -> void:
	super(words)
	style = type_style
	_nudge.content_margin_top = 3
	_nudge.content_margin_bottom = 7


func _restyle() -> void:
	KitType.apply(self, style)
	text = KitType.shown(style, text)
	queue_redraw()


func _draw() -> void:
	if note != "":
		KitType.draw(self, style, note, size.x - note_width(), size.y / 2.0 - 2.0, Kit.color(self, "text" if has_focus() or chosen else "quiet"))
	if chosen:
		var at := Vector2(-20.0, size.y / 2.0 - 1.0)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 0), at + Vector2(0, -5), at + Vector2(6, 0), at + Vector2(0, 5)]), Kit.color(self, "brass"))


func note_width() -> float:
	return KitType.width(style, note)
