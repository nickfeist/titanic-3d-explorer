class_name PlayButton
extends Button

## A choice inside an activity: words on the picture, with the key that does the same drawn
## as a key. `text` keeps the whole line, "Ring the bell [B]", and "▶ " or "● " in front for
## a choice that is on, so the button says everything by itself. The brass rule marks the focus.

const ON_MARKS := ["▶ ", "● "]
const ARROWS := {"←": Vector2.LEFT, "→": Vector2.RIGHT, "↑": Vector2.UP, "↓": Vector2.DOWN, "Down": Vector2.DOWN}

var style: int
var small: bool:
	get:
		return style == KitType.LABEL
var _light := 0.0
var _made := ""


func _init(words: String = "", type_style: int = KitType.READING) -> void:
	text = words
	style = type_style
	clip_text = true
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for name_: String in KitItem.COLORS + ["font_disabled_color"]:
		add_theme_color_override(name_, Color.TRANSPARENT)


func _ready() -> void:
	GameState.settings_changed.connect(_fit)
	KitDevice.watch().changed.connect(_fit)
	_fit()


func words() -> String:
	var said := text
	for mark: String in ON_MARKS:
		said = said.trim_prefix(mark)
	var at := said.rfind(" [")
	return said if at < 0 else said.left(at) + said.substr(said.find("]", at) + 1)


func key() -> String:
	var at := text.rfind(" [")
	return "" if at < 0 or KitDevice.watch().using == KitDevice.PAD else text.substr(at + 2, text.find("]", at) - at - 2)


func is_on() -> bool:
	return ON_MARKS.any(func(mark: String) -> bool: return text.begins_with(mark))


func _cap_size() -> Vector2:
	var high := roundf((28.0 if small else 32.0) * Kit.text_scale())
	return Vector2.ZERO if key() == "" else Vector2(high if ARROWS.has(key()) else maxf(high, KitType.width(KitType.KEY, key()) + high * 0.55), high)


func _fit() -> void:
	_made = text
	var wide := 0.0
	var lines := words().split("\n")
	for line in lines:
		wide = maxf(wide, KitType.width(style, line))
	var cap := _cap_size().x
	custom_minimum_size = Vector2(ceilf(wide + (cap + 11.0 if cap > 0.0 else 0.0) + (20.0 if is_on() else 0.0)) + 4.0, ceilf(KitType.height(style) * lines.size() + (12.0 if small else 16.0)))
	queue_redraw()


func _process(delta: float) -> void:
	if text != _made:
		_fit()
	var light := KitMotion.approach(_light, 1.0 if has_focus() or is_hovered() else 0.0, delta)
	if light != _light:
		_light = light
		queue_redraw()


func rule_rect() -> Rect2:
	return get_global_rect()


func _draw() -> void:
	var ink := (Kit.ON_PICTURE["quiet"] as Color).lerp(Color.WHITE, _light) if not is_on() else (Kit.ON_PICTURE["brass"] as Color).lerp(Color.WHITE, _light * 0.5)
	if disabled:
		ink.a = 0.45
	var x := 0.0
	var middle := size.y * 0.5 - 1.0
	if is_on():
		draw_colored_polygon(PackedVector2Array([Vector2(1, middle), Vector2(7, middle - 6), Vector2(13, middle), Vector2(7, middle + 6)]), Kit.ON_PICTURE["brass"])
		x = 20.0
	var cap := _cap_size()
	if cap.x > 0.0:
		_draw_cap(Rect2(Vector2(x, middle - cap.y * 0.5), cap), ink)
		x += cap.x + 11.0
	var lines := words().split("\n")
	for i in lines.size():
		var at := x if alignment == HORIZONTAL_ALIGNMENT_LEFT or lines.size() == 1 else x + (size.x - 4.0 - x - KitType.width(style, lines[i])) * 0.5
		KitType.draw(self, style, lines[i], at, middle + (i - (lines.size() - 1) * 0.5) * KitType.height(style), ink)
	if has_focus():
		var brass: Color = Kit.ON_PICTURE["brass"]
		var y := size.y - 2.0
		draw_polyline_colors(PackedVector2Array([Vector2(0, y), Vector2(size.x * 0.65, y), Vector2(size.x, y)]), PackedColorArray([brass, brass, Color(brass, 0.0)]), 2.5, true)
		draw_colored_polygon(PackedVector2Array([Vector2(0, y), Vector2(7, y - 4.5), Vector2(14, y), Vector2(7, y + 4.5)]), brass)


## As in kit_key.gd, but it takes any letter: a keyboard may print another one on the key.
func _draw_cap(box: Rect2, ink: Color) -> void:
	for part: Array in [[box, 0.42, 0.0], [box.grow_individual(0, 0, 0, -5), 0.70, 0.10]]:
		var look := StyleBoxFlat.new()
		look.bg_color = Color(ink, ink.a * part[2])
		look.border_color = Color(ink, ink.a * part[1])
		look.set_border_width_all(2)
		look.set_corner_radius_all(6)
		draw_style_box(look, part[0])
	var middle := box.get_center() - Vector2(0, 2.5)
	if ARROWS.has(key()):
		var to: Vector2 = ARROWS[key()] * box.size.y * 0.16
		var side := to.orthogonal()
		draw_colored_polygon(PackedVector2Array([middle + to, middle - to * 0.7 + side, middle - to * 0.7 - side]), ink)
	else:
		KitType.draw(self, KitType.KEY, key(), middle.x - KitType.width(KitType.KEY, key()) * 0.5, middle.y, ink)
