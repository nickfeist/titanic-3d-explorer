class_name SoftShade
extends Node2D

## Shade behind type, with no edge anywhere. A CLOUD lies round a few words, and is thin,
## because the words have a halo of their own (display_text.gd). FOOT and SIDE darken the
## picture from its lower or left edge up to the type, as in a film title, WHOLE all of it,
## and CORNER the upper left. A Node2D, so that a container leaves it alone. Fades with its parent.

enum { CLOUD, FOOT, SIDE, WHOLE, CORNER }

const SHADER := preload("res://scripts/ui/display/soft_shade.gdshader")
const THIN := 0.74
## Under an activity, whose buttons have no halo.
const DENSE := 0.92

var form: int
var reach: Vector2
var _drawn := Rect2()


func _init(kind: int = CLOUD, fade: Vector2 = Vector2(330, 170), dense: float = -1.0) -> void:
	form = kind
	reach = fade
	show_behind_parent = true
	material = ShaderMaterial.new()
	var look := material as ShaderMaterial
	look.shader = SHADER
	look.set_shader_parameter("form", form)
	look.set_shader_parameter("reach", reach)
	look.set_shader_parameter("strength", dense if dense >= 0.0 else (THIN if form == CLOUD else DENSE))


func _process(_delta: float) -> void:
	if is_visible_in_tree() and _box() != _drawn:
		queue_redraw()


func _box() -> Rect2:
	var parent := get_parent() as Control
	if form == CLOUD:
		return Rect2(Vector2.ZERO, parent.size).grow_individual(reach.x, reach.y, reach.x, reach.y)
	var screen := Rect2(-parent.global_position, parent.get_viewport_rect().size)
	if form == FOOT:
		var top := -reach.y - 14.0
		return Rect2(screen.position.x, top, screen.size.x, screen.end.y - top)
	if form == SIDE:
		return Rect2(screen.position, Vector2(parent.size.x + reach.x + 14.0 - screen.position.x, screen.size.y))
	if form == CORNER:
		return Rect2(screen.position, parent.size + reach - screen.position)
	return screen


func _draw() -> void:
	_drawn = _box()
	(material as ShaderMaterial).set_shader_parameter("size", _drawn.size)
	draw_rect(_drawn, Color.WHITE)


## What the shader, and round words their halo, make of a colour. For the contrast check.
static func ground(seen: Color, kind: int) -> Color:
	var held := Color.BLACK
	for i in 3:
		held[i] = 0.27 * (1.0 - exp(-seen[i] / 0.27)) * [0.94, 0.98, 1.08][i] + [0.002, 0.004, 0.010][i]
	return seen.lerp(held, DENSE) if kind != CLOUD else seen.lerp(held, THIN).lerp(DisplayText.HALO, DisplayText.halo_cover())
