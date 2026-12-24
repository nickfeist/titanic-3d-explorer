class_name KitTabs
extends Control

## A line of small capitals over a hairline. One stop for the keyboard: left and right turn
## to another tab. Q and E do so from anywhere on the page.

signal changed(index: int)

const GAP := 52.0

var names: PackedStringArray
var current := 0
var hint := "Turn to another part of the settings."
var _marker := Rect2()  # the rule under the open tab


func _init(tab_names: PackedStringArray = []) -> void:
	names = tab_names
	focus_mode = Control.FOCUS_ALL


func _ready() -> void:
	GameState.settings_changed.connect(_refit)
	KitDevice.watch().changed.connect(queue_redraw)
	_refit()


func select(index: int, quiet: bool = false) -> void:
	index = clampi(index, 0, names.size() - 1)
	if index == current:
		return
	current = index
	queue_redraw()
	changed.emit(current)
	if not quiet:
		KitSound.paper()


func tab_rect(index: int) -> Rect2:
	var x := 0.0
	for i in index:
		x += KitType.width(KitType.LABEL, names[i]) + GAP
	return Rect2(x, 0, KitType.width(KitType.LABEL, names[index]), size.y)


func rule_rect() -> Rect2:
	var rect := tab_rect(current)
	rect.position += global_position
	return rect


func _refit() -> void:
	var last := tab_rect(names.size() - 1)
	custom_minimum_size = Vector2(last.end.x, KitType.height(KitType.LABEL) + 34.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true) and current > 0:
		select(current - 1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		select(current + 1)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in names.size():
			if tab_rect(i).grow_individual(GAP / 2, 0, GAP / 2, 0).has_point(event.position):
				select(i)
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var typed := event as InputEventKey
	var page := KitPage.of(self)
	if not typed.pressed or typed.echo or not is_visible_in_tree() or page != null and page.is_asking():
		return
	if typed.physical_keycode == KEY_Q or event.is_action_pressed("ui_page_up"):
		select(current - 1)
	elif typed.physical_keycode == KEY_E or event.is_action_pressed("ui_page_down"):
		select(current + 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _draw() -> void:
	Kit.hairline(self, 0, size.x, size.y - 1, Kit.color(self, "hair"))
	Kit.hairline(self, 0, size.x, size.y - 5, Kit.color(self, "hair"))
	for i in names.size():
		var rect := tab_rect(i)
		KitType.draw(self, KitType.LABEL, names[i], rect.position.x, size.y / 2.0 - 2.0, Kit.color(self, "text" if i == current else "quiet") * Color(1, 1, 1, 1.0 if i == current else 0.86))
		if i == current:
			draw_rect(Rect2(rect.position.x, size.y - 6, rect.size.x, 3), Kit.color(self, "brass"))
