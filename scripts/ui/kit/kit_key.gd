class_name KitKey
extends Control

## A picture of the key, mouse button or controller button for an action, for the device
## in use. Hides itself when that device has nothing for the action.

const ARROWS := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
const DPAD := {JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT, JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN}
const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_START: "Menu", JOY_BUTTON_BACK: "View", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3"}
const AXIS_NAMES := {JOY_AXIS_LEFT_X: "L stick", JOY_AXIS_LEFT_Y: "L stick", JOY_AXIS_RIGHT_X: "R stick", JOY_AXIS_RIGHT_Y: "R stick", JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}
const SHORT := {KEY_ESCAPE: "Esc", KEY_ENTER: "Enter", KEY_SPACE: "Space", KEY_SHIFT: "Shift", KEY_TAB: "Tab", KEY_BACKSPACE: "Back", KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn"}
## Where a menu's controller button belongs to another action than the keyboard's.
const PAD_ACTION := {&"pause_cancel": &"ui_cancel"}

var action: StringName  ## An input action, or empty for a fixed key.
var key: Key            ## A fixed key, for example KEY_Q.
var pad_action: StringName  ## For a fixed key: the action whose controller button stands for it.
var device := -1  ## A KitDevice value to show that device only, or -1 for the one in use.
var _event: InputEvent


static func for_action(name: StringName) -> KitKey:
	var made := KitKey.new()
	made.action = name
	return made


static func for_key(code: Key, on_pad: StringName = &"") -> KitKey:
	var made := KitKey.new()
	made.key = code
	made.pad_action = on_pad
	return made


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	KitDevice.watch().changed.connect(_refresh)
	GameState.settings_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	_event = _find_event()
	visible = _event != null
	# The four ways of a stick are one stick.
	if _event is InputEventJoypadMotion and get_parent() != null:
		for other in get_parent().get_children().slice(0, get_index()):
			if other is KitKey and other._event is InputEventJoypadMotion and other._words() == _words():
				visible = false
	var high := roundf(34.0 * Kit.text_scale())
	custom_minimum_size = Vector2(maxf(high, KitType.width(KitType.KEY, _words()) + high * 0.6), high)
	if _is_mouse():
		custom_minimum_size.x = high * 0.72
	queue_redraw()


func _is_mouse() -> bool:
	return _event is InputEventMouseButton


func _find_event() -> InputEvent:
	var using := device if device >= 0 else KitDevice.watch().using
	var wanted := action
	if wanted == &"" and using == KitDevice.PAD:
		wanted = pad_action
	if wanted == &"":
		if using == KitDevice.PAD:
			return null
		var fixed := InputEventKey.new()
		fixed.physical_keycode = key
		return fixed
	var name: StringName = PAD_ACTION.get(wanted, wanted) if using == KitDevice.PAD and KitPage.of(self) != null and device < 0 else wanted
	if using == KitDevice.MOUSE and action == &"ui_accept":
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		return click
	for event in InputMap.action_get_events(name):
		if using == KitDevice.PAD and (event is InputEventJoypadButton or event is InputEventJoypadMotion) or using != KitDevice.PAD and event is InputEventKey:
			return event
	return null


func _code() -> Key:
	var typed := _event as InputEventKey
	if typed == null:
		return KEY_NONE
	return typed.keycode if typed.keycode != KEY_NONE else typed.physical_keycode


func _words() -> String:
	if _event is InputEventKey:
		return "" if ARROWS.has(_code()) else SHORT.get(_code(), OS.get_keycode_string(_code()))
	if _event is InputEventJoypadButton:
		return PAD_NAMES.get((_event as InputEventJoypadButton).button_index, "")
	if _event is InputEventJoypadMotion:
		return AXIS_NAMES.get((_event as InputEventJoypadMotion).axis, "")
	return ""


func _draw() -> void:
	var ink := Kit.color(self, "text")
	var edge := Color(ink, 0.70)
	var box := Rect2(Vector2.ZERO, size)
	var middle := size / 2.0
	if _is_mouse():
		var round_ := size.x / 2.0
		_box(box.grow(-1.0), round_, edge, 1.5)
		draw_line(Vector2(middle.x, 1), Vector2(middle.x, size.y * 0.42), edge, 1.5, true)
		draw_line(Vector2(1.5, size.y * 0.42), Vector2(size.x - 1.5, size.y * 0.42), edge, 1.5, true)
		draw_circle(Vector2(size.x * 0.29, size.y * 0.27), size.x * 0.13, ink, true, -1, true)
		return
	if _event is InputEventJoypadMotion:
		_box(box.grow(-1.0), size.y / 2.0, edge, 1.5)
	if _event is InputEventJoypadButton:
		var button := (_event as InputEventJoypadButton).button_index
		if DPAD.has(button):
			var arm := size.y * 0.17
			var reach := size.y * 0.46
			var cross := PackedVector2Array()
			for turn in 4:
				for corner: Vector2 in [Vector2(-arm, -arm), Vector2(-arm, -reach), Vector2(arm, -reach)]:
					cross.append(middle + corner.rotated(turn * PI / 2.0))
			cross.append(cross[0])
			draw_polyline(cross, edge, 1.5, true)
			var to: Vector2 = DPAD[button]
			_arrow(middle + to * reach * 0.62, to, arm * 0.8, ink)
			return
		_box(box.grow(-1.0), size.y / 2.0, edge, 1.5)
	else:
		# A keycap seen from the front: the top, and the edge of the skirt below it.
		_box(box.grow(-1.0), 6.0, Color(ink, 0.42), 1.5)
		_box(Rect2(1, 1, size.x - 2, size.y - 6), 6.0, edge, 1.5, Color(ink, 0.10))
		middle.y -= 2.5
		if ARROWS.has(_code()):
			_arrow(middle, ARROWS[_code()], size.y * 0.15, ink)
			return
	var words := _words()
	KitType.draw(self, KitType.KEY, words, middle.x - KitType.width(KitType.KEY, words) / 2.0, middle.y, ink)


func _box(rect: Rect2, corner: float, edge: Color, line: float, fill := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(ceili(line))
	style.set_corner_radius_all(roundi(corner))
	draw_style_box(style, rect)


func _arrow(at: Vector2, to: Vector2, reach: float, ink: Color) -> void:
	var side := to.orthogonal() * reach
	draw_colored_polygon(PackedVector2Array([at + to * reach, at - to * reach * 0.7 + side, at - to * reach * 0.7 - side]), ink)
