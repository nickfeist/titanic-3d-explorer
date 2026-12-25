class_name PaperSlip
extends Node2D

## A small slip of the ship's paper behind its parent, with a soft shadow and a thin rule
## along the head and the foot. Type on it is dark ink (the parent has the meta "paper").

const DAY := Color(0.945, 0.915, 0.840)
const NIGHT := Color(0.840, 0.805, 0.725)

var pad: Vector2
var _drawn := []


func _init(around: Vector2 = Vector2(30, 20)) -> void:
	pad = around
	show_behind_parent = true


func _process(_delta: float) -> void:
	if is_visible_in_tree() and [(get_parent() as Control).size, GameState.is_night] != _drawn:
		queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Control
	_drawn = [parent.size, GameState.is_night]
	var sheet := Rect2(-pad, parent.size + pad * 2.0)
	var paper := StyleBoxFlat.new()
	paper.bg_color = NIGHT if GameState.is_night else DAY
	paper.set_corner_radius_all(2)
	paper.shadow_color = Color(0.02, 0.03, 0.06, 0.30)
	paper.shadow_size = 14
	paper.shadow_offset = Vector2(0, 5)
	draw_style_box(paper, sheet)
	var ink: Color = Kit.ON_PAPER["hair"]
	for y: float in [sheet.position.y + 6.0, sheet.end.y - 7.0]:
		draw_rect(Rect2(sheet.position.x + 10.0, y, sheet.size.x - 20.0, 1.0), ink)
