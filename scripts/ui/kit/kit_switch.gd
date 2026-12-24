class_name KitSwitch
extends BaseButton

## A brass knife switch that says its state in words. Left opens it, right closes it.

const PICTURE := Vector2(156, 78)
const FRAMES := 9

var words := ["Off", "On"]
var _at := -1.0
var _light := 0.0


func _init() -> void:
	toggle_mode = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = PICTURE + Vector2(120, 0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggled.connect(func(_on: bool) -> void: KitSound.brass())


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		button_pressed = event.is_action_pressed("ui_right")
		accept_event()


func _process(delta: float) -> void:
	var goal := 1.0 if button_pressed else 0.0
	var at := goal if _at < 0.0 or KitMotion.reduced() else move_toward(_at, goal, delta / 0.14)
	var light := KitMotion.approach(_light, 1.0 if has_focus() else 0.0, delta)
	if at != _at or light != _light:
		_at = at
		_light = light
		queue_redraw()


func _draw() -> void:
	# The blade starts slowly and falls home.
	var frame := roundi(pow(maxf(_at, 0.0), 1.6) * (FRAMES - 1))
	var sheet := Kit.art("switch")
	var cell := sheet.get_size() / 3.0
	var tone := lerpf(0.80, 1.08, _light)
	draw_texture_rect_region(sheet, Rect2(Vector2(6, (size.y - PICTURE.y) / 2.0 - 7.0), PICTURE).grow(-3.0), Rect2(Vector2(frame % 3, frame / 3) * cell, cell).grow(-3.0 * cell.x / PICTURE.x), Color(tone, tone, tone))
	KitType.draw(self, KitType.ITEM, words[int(button_pressed)], PICTURE.x + 30.0, size.y / 2.0, Kit.color(self, "quiet").lerp(Kit.color(self, "text"), _light))
