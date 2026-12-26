class_name KitChoice
extends Control

## Steps left and right through a few named choices, in place.

signal changed(value: Variant)

var options: Array  ## [[value, "Name"], ...]
var selected := 0
var _slide := 0.0   # how far the new name still has to travel, -1 to 1
var _light := 0.0


func _init(choices: Array = []) -> void:
	options = choices
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	GameState.settings_changed.connect(_refit)
	_refit()


func _refit() -> void:
	var widest := 0.0
	for option: Array in options:
		widest = maxf(widest, KitType.width(KitType.ITEM, option[1]))
	custom_minimum_size = Vector2(maxf(400.0, widest + 100.0), maxf(74.0, KitType.height(KitType.ITEM) + 34.0))
	queue_redraw()


## Another list, with `value` shown, without a signal.
func set_options(choices: Array, value: Variant) -> void:
	if choices != options:
		options = choices
		selected = clampi(selected, 0, options.size() - 1)
		_refit()
	set_value(value)


## Shows the option whose value is `value`, without a signal.
func set_value(value: Variant) -> void:
	for i in options.size():
		if options[i][0] == value:
			selected = i
	queue_redraw()


func go_to(index: int) -> void:
	index = clampi(index, 0, options.size() - 1)
	if index == selected:
		return
	_slide = signf(index - selected)
	selected = index
	KitSound.brass()
	changed.emit(options[selected][0])


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		go_to(selected - 1)
	elif event.is_action_pressed("ui_right", true):
		go_to(selected + 1)
	elif event.is_action_pressed("ui_accept"):
		go_to((selected + 1) % options.size())
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		go_to(selected + (-1 if event.position.x < size.x * 0.5 else 1))
	else:
		return
	accept_event()


func _process(delta: float) -> void:
	var slide := KitMotion.approach(_slide, 0.0, delta)
	var light := KitMotion.approach(_light, 1.0 if has_focus() else 0.0, delta)
	if slide != _slide or light != _light:
		_slide = slide
		_light = light
		queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	var ink := Kit.color(self, "quiet").lerp(Kit.color(self, "text"), _light)
	var name: String = options[selected][1]
	var shift := 0.0 if KitMotion.reduced() else _slide * 18.0
	KitType.draw(self, KitType.ITEM, name, middle.x - KitType.width(KitType.ITEM, name) / 2.0 + shift, middle.y, Color(ink, 1.0 - absf(_slide) * 0.85))
	for side: int in [-1, 1]:
		var more := selected > 0 if side < 0 else selected < options.size() - 1
		var tint := Color(Kit.color(self, "brass"), lerpf(0.62, 1.0, _light)) if more else Color(ink, 0.25)
		var tip := Vector2(14.0 if side < 0 else size.x - 14.0, middle.y)
		draw_polyline(PackedVector2Array([tip + Vector2(-side * 8, -11), tip, tip + Vector2(-side * 8, 11)]), tint, 2.0, true)
	for i in options.size():
		var at := Vector2(middle.x + (i - (options.size() - 1) / 2.0) * 20.0, size.y - 6.0)
		draw_rect(Rect2(at - Vector2(6, 1), Vector2(12, 2)), Kit.color(self, "brass") if i == selected else Color(ink, 0.30))
