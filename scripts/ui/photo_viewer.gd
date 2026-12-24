extends Control

## One picture over the whole screen, with zoom. The dossier owns it and feeds it pictures.
## Keys: Left and Right change picture, or move a zoomed one. Page Up and Page Down always
## change picture. + and - zoom, 0 fits, Esc goes back.

signal step_requested(by: int)
signal closed()

const MAX_ZOOM := 6.0
const PAN_STEP := 120.0

var _zoom := 1.0
var _pan := Vector2.ZERO
var _dragging := false

var _stage: Control
var _picture: TextureRect
var _badge: Label
var _count: Label
var _caption: Label
var _credit: Label
var _zoom_label: Label
var _next_btn: Button
var _prev_btn: Button
var _close_btn: Button


func _ready() -> void:
	top_level = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var back := ColorRect.new()
	back.color = Color(0.015, 0.025, 0.045, 1.0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)
	_badge = Label.new()
	_badge.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	top.add_child(_badge)
	_count = Label.new()
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	top.add_child(_count)

	_prev_btn = _button(top, "◀ Previous", func() -> void: step_requested.emit(-1))
	_next_btn = _button(top, "Next ▶", func() -> void: step_requested.emit(1))
	_button(top, "Zoom out [−]", func() -> void: zoom_by(1.0 / 1.5))
	_zoom_label = Label.new()
	_zoom_label.custom_minimum_size = Vector2(76, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	top.add_child(_zoom_label)
	_button(top, "Zoom in [+]", func() -> void: zoom_by(1.5))
	_button(top, "Fit [0]", reset_view)
	_close_btn = _button(top, "Back to the story [Esc]", close)
	# Tab stays inside the viewer.
	_close_btn.focus_next = _close_btn.get_path_to(_prev_btn)
	_prev_btn.focus_previous = _prev_btn.get_path_to(_close_btn)

	_stage = Control.new()
	_stage.clip_contents = true
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.gui_input.connect(_on_stage_input)
	_stage.resized.connect(_place_picture)
	column.add_child(_stage)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_picture)

	_caption = _text(column, EdwardianTheme.COL_PARCHMENT)
	_credit = _text(column, EdwardianTheme.COL_MUTED)


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	EdwardianTheme.style_button(button, false)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _text(parent: Control, colour: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


## `item` is a picture as the dossier lists it: badge, caption, credit, rights and alt.
func show_item(item: Dictionary, texture: Texture2D, index: int, count: int) -> void:
	_picture.texture = texture
	_picture.accessibility_name = str(item.get("badge", ""))
	_picture.accessibility_description = str(item.get("alt", ""))
	_badge.text = str(item.get("badge", ""))
	_count.text = "•  %d of %d" % [index + 1, count]
	_caption.text = str(item.get("caption", ""))
	_credit.text = "\n".join([item.get("credit", ""), item.get("rights", "")].filter(func(t: String) -> bool: return not t.is_empty()))
	_credit.visible = not _credit.text.is_empty()
	_prev_btn.visible = count > 1
	_next_btn.visible = count > 1
	reset_view()


func open() -> void:
	refresh_fonts()
	visible = true
	(_next_btn if _next_btn.visible else _close_btn).grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	_dragging = false
	_picture.texture = null
	closed.emit()


func refresh_fonts() -> void:
	for spec: Array in [[_badge, 20], [_count, 18], [_zoom_label, 16], [_caption, 19], [_credit, 15]]:
		spec[0].add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(spec[1]))


func reset_view() -> void:
	_zoom = 1.0
	_pan = Vector2.ZERO
	_place_picture()


## Zooms about `at`, a point measured from the middle of the stage.
func zoom_by(factor: float, at := Vector2.ZERO) -> void:
	var was := _zoom
	_zoom = clampf(_zoom * factor, 1.0, MAX_ZOOM)
	_pan = at - (at - _pan) * (_zoom / was)
	_place_picture()


func _place_picture() -> void:
	# The picture cannot be dragged off the stage.
	var limit := Vector2.ZERO
	if _picture.texture != null:
		var fit := _picture.texture.get_size()
		fit *= minf(_stage.size.x / fit.x, _stage.size.y / fit.y)
		limit = ((fit * _zoom - _stage.size) * 0.5).max(Vector2.ZERO)
	_pan = _pan.clamp(-limit, limit)
	_picture.size = _stage.size * _zoom
	_picture.position = (_stage.size - _picture.size) * 0.5 + _pan
	_zoom_label.text = "%d%%" % roundi(_zoom * 100.0)


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var at: Vector2 = event.position - _stage.size * 0.5
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(1.15, at)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(1.0 / 1.15, at)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_pan += event.relative
		_place_picture()
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor, event.position - _stage.size * 0.5)


func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if event.is_action("pause_cancel"):
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			close()
		return
	if not (event is InputEventKey):
		return
	var zoomed := _zoom > 1.001
	match (event as InputEventKey).keycode:
		KEY_PAGEUP:
			step_requested.emit(-1)
		KEY_PAGEDOWN:
			step_requested.emit(1)
		KEY_LEFT when zoomed:
			_nudge(Vector2.RIGHT)
		KEY_RIGHT when zoomed:
			_nudge(Vector2.LEFT)
		KEY_LEFT:
			step_requested.emit(-1)
		KEY_RIGHT:
			step_requested.emit(1)
		KEY_UP:
			_nudge(Vector2.DOWN)
		KEY_DOWN:
			_nudge(Vector2.UP)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			zoom_by(1.5)
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_by(1.0 / 1.5)
		KEY_0, KEY_KP_0:
			reset_view()
		_:
			return
	get_viewport().set_input_as_handled()


func _nudge(way: Vector2) -> void:
	_pan += way * PAN_STEP
	_place_picture()
