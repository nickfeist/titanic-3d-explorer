class_name Reticle
extends Control

## A small ring in the middle of the view, there only when something can be used.


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER)
	visible = false


func _draw() -> void:
	draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 32, Color(0.02, 0.04, 0.08, 0.55), 4.0, true)
	draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 32, Kit.ON_PICTURE["text"], 1.75, true)
