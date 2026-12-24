class_name KitSlider
extends HSlider

## An engraved scale with a brass index. Has every habit of an HSlider.

const HIGH := 58.0
const GRIP := 28

var _shown := -1.0  # where the index is drawn, between 0 and 1
var _light := 0.0
var _designed := -1.0


func _init(low: float = 0.0, high: float = 1.0, by: float = 0.05, designed: float = NAN) -> void:
	min_value = low
	max_value = high
	step = by
	if not is_nan(designed):
		_designed = (designed - low) / (high - low)
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(400, HIGH)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for box in ["slider", "grabber_area", "grabber_area_highlight", "focus"]:
		add_theme_stylebox_override(box, StyleBoxEmpty.new())
	var clear := ImageTexture.create_from_image(Image.create_empty(GRIP, 4, false, Image.FORMAT_RGBA8))
	for icon in ["grabber", "grabber_highlight", "grabber_disabled", "tick"]:
		add_theme_icon_override(icon, clear)
	value_changed.connect(func(_v: float) -> void: KitSound.tick())


func _process(delta: float) -> void:
	var at := ratio if _shown < 0.0 or KitMotion.reduced() else KitMotion.approach(_shown, ratio, delta, 0.12)
	var light := KitMotion.approach(_light, 1.0 if has_focus() else 0.0, delta)
	if at != _shown or light != _light:
		_shown = at
		_light = light
		queue_redraw()


func _draw() -> void:
	var left := GRIP / 2.0
	var long := size.x - GRIP
	var base := size.y - 12.0
	var x := left + long * maxf(_shown, 0.0)
	var brass := Color(Kit.color(self, "brass"), lerpf(0.62, 1.0, _light))
	var pale := Color(Kit.color(self, "text"), lerpf(0.34, 0.50, _light))
	var marks := mini(roundi((max_value - min_value) / step), 40)
	for i in marks + 1:
		var at := left + long * i / marks
		var tall := 17.0 if i in [0, marks] else 13.0 if i % 5 == 0 else 7.0
		draw_line(Vector2(at, base), Vector2(at, base - tall), brass if at <= x + 0.5 else pale, 1.5, true)
	draw_line(Vector2(left, base), Vector2(left + long, base), pale, 1.5, true)
	draw_line(Vector2(left, base + 4), Vector2(left + long, base + 4), Color(pale, pale.a * 0.6), 1.0, true)
	draw_line(Vector2(left, base), Vector2(x, base), brass, 2.5, true)
	if _designed >= 0.0:  # a pin-prick where the setting started
		draw_circle(Vector2(left + long * _designed, base + 9.0), 2.0, Color(Kit.color(self, "text"), 0.6), true, -1, true)
	var wide := 33.0
	var tone := lerpf(0.82, 1.12, _light)
	draw_texture_rect(Kit.art("pointer"), Rect2(x - wide / 2.0, base - wide * 1.333 + 3.0, wide, wide * 1.333), false, Color(tone, tone, tone))
