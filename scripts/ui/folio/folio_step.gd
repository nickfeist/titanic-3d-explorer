class_name FolioStep
extends Button

## The arrow to the picture before or the next one, drawn with a pen. `on_picture` puts it on
## a dark disc, so that it can be seen over any photograph.

var way: int
var on_picture: bool
var _light := 0.0


func _init(direction: int, over_a_picture: bool = false) -> void:
	way = direction
	on_picture = over_a_picture
	custom_minimum_size = Vector2(76, 76) if on_picture else Vector2(48, 48)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accessibility_name = "Next picture" if way > 0 else "Picture before"
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _process(delta: float) -> void:
	var light := KitMotion.approach(_light, 1.0 if has_focus() else 0.0, delta)
	if light != _light:
		_light = light
		queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	if on_picture:
		draw_circle(middle, 32.0, Color(Kit.NAVY, lerpf(0.72, 0.92, _light)), true, -1.0, true)
	var tint := Kit.color(self, "quiet").lerp(Kit.color(self, "brass"), _light)
	var tip := middle + Vector2(way * (7.0 + 3.0 * _light), 0)
	draw_polyline(PackedVector2Array([tip + Vector2(-way * 12, -14), tip, tip + Vector2(-way * 12, 14)]), tint, 2.5, true)


func rule_rect() -> Rect2:
	return get_global_rect()
