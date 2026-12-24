extends Control

## One picture as large as the screen allows, on a dark ground. The dossier owns it and feeds
## it pictures. Keys: Left and Right change picture, or move an enlarged one. Page Up and Page
## Down always change picture. E or + enlarge, Q or - make smaller, 0 fits, Esc goes back.

signal step_requested(by: int)
signal closed()

const MAX_ZOOM := 6.0
const PAN_STEP := 120.0
const GROUND := Color(0.020, 0.030, 0.050)

var _zoom := 1.0
var _pan := Vector2.ZERO
var _shown_zoom := 1.0        ## Follows _zoom, eased.
var _shown_pan := Vector2.ZERO
var _dragging := false

var _page := KitPage.new()
var _stage := Control.new()
var _picture := TextureRect.new()
var _badge := KitText.new("", KitType.LABEL, "brass")
var _count := KitText.new("", KitType.LABEL, "quiet")
var _caption := FolioText.new()
var _credit := FolioText.new("", KitType.READING, "quiet", true)
var _zoom_label := FolioText.new("100%", KitType.READING, "quiet")
var _prev_btn := FolioStep.new(-1, true)
var _next_btn := FolioStep.new(1, true)
var _close_btn := KitItem.new("Back")


func _ready() -> void:
	top_level = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	add_child(_page)
	var ground := ColorRect.new()
	ground.color = GROUND
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.add_child(ground)
	_page.move_child(ground, 1)
	_page.back_requested.connect(close)
	for margin: Array in [["left", 48], ["right", 48], ["top", 28], ["bottom", 78]]:
		_page.content.add_theme_constant_override("margin_" + margin[0], margin[1])
	_page.footer.offset_left = 48
	_page.footer.offset_right = -48
	_page.footer.offset_bottom = -24
	_page.footer.offset_top = -64

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	FolioSheet.fill(_page, column)
	_stage.clip_contents = true
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.gui_input.connect(_on_stage_input)
	_stage.resized.connect(_place_picture)
	column.add_child(_stage)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_picture)
	for step: Array in [[_prev_btn, Control.PRESET_CENTER_LEFT, -1], [_next_btn, Control.PRESET_CENTER_RIGHT, 1]]:
		_stage.add_child(step[0])
		step[0].set_anchors_and_offsets_preset(step[1], Control.PRESET_MODE_MINSIZE, 8)
		step[0].pressed.connect(func() -> void: step_requested.emit(step[2]))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 60)
	column.add_child(foot)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 4)
	foot.add_child(words)
	var over := HBoxContainer.new()
	over.add_theme_constant_override("separation", 34)
	over.add_child(_badge)
	over.add_child(_count)
	words.add_child(over)
	words.add_child(_caption)
	_credit.apart = 0
	words.add_child(_credit)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 30)
	tools.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	foot.add_child(tools)
	_item(tools, "Smaller", zoom_by.bind(1.0 / 1.5))
	_zoom_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tools.add_child(_zoom_label)
	_item(tools, "Larger", zoom_by.bind(1.5))
	_item(tools, "Fit", reset_view)
	tools.add_child(_close_btn)
	_close_btn.pressed.connect(close)
	refresh_fonts()
	GameState.settings_changed.connect(refresh_fonts)


func _item(parent: Control, words: String, action: Callable) -> void:
	var item := KitItem.new(words)
	item.pressed.connect(action)
	parent.add_child(item)


## `item` is a picture as the dossier lists it: badge, caption, credit, rights and alt.
func show_item(item: Dictionary, texture: Texture2D, index: int, count: int) -> void:
	_picture.texture = texture
	if texture != null:
		KitMotion.arrive(_picture)
	_picture.accessibility_name = str(item.get("badge", ""))
	_picture.accessibility_description = str(item.get("alt", ""))
	_badge.text = str(item.get("badge", ""))
	_count.text = "%d of %d" % [index + 1, count]
	_caption.text = str(item.get("caption", ""))
	_credit.text = "\n".join([item.get("credit", ""), item.get("rights", "")].filter(func(t: String) -> bool: return not t.is_empty()))
	_credit.visible = not _credit.text.is_empty()
	_prev_btn.visible = count > 1
	_next_btn.visible = count > 1
	reset_view()
	_shown_zoom = 1.0
	_shown_pan = Vector2.ZERO
	_place_picture()


func open() -> void:
	refresh_fonts()
	visible = true
	FolioSheet.close_ring(_page.content)
	_page.open(_next_btn if _next_btn.visible else _close_btn, true)


func close() -> void:
	if not visible:
		return
	_page.leave()
	visible = false
	_dragging = false
	_picture.texture = null
	closed.emit()


func refresh_fonts() -> void:
	_zoom_label.custom_minimum_size.x = KitType.width(KitType.READING, "600%")


func reset_view() -> void:
	_zoom = 1.0
	_pan = Vector2.ZERO
	_settle()


## Zooms about `at`, a point measured from the middle of the stage.
func zoom_by(factor: float, at := Vector2.ZERO) -> void:
	var was := _zoom
	_zoom = clampf(_zoom * factor, 1.0, MAX_ZOOM)
	_pan = at - (at - _pan) * (_zoom / was)
	_settle()


## Keeps the picture on the stage, and starts the way there.
func _settle() -> void:
	_pan = _within(_pan, _zoom)
	_zoom_label.text = "%d%%" % roundi(_zoom * 100.0)
	var enlarged := _zoom > 1.001
	var hints := [[["ui_left", "ui_right", "ui_up", "ui_down"], "Move"], [["ui_page_up", "ui_page_down"], "Turn"]] if enlarged else [[["ui_left", "ui_right"], "Turn"]] if _next_btn.visible else []
	_page.footer.show_hints(hints + [[["chart_out", "chart_in"], "Zoom"], [["pause_cancel"], "Back"]])
	if KitMotion.reduced() or _dragging:
		_shown_zoom = _zoom
		_shown_pan = _pan
	_place_picture()


func _within(pan: Vector2, zoom: float) -> Vector2:
	if _picture.texture == null:
		return Vector2.ZERO
	var fit := _picture.texture.get_size()
	fit *= minf(_stage.size.x / fit.x, _stage.size.y / fit.y)
	var limit := ((fit * zoom - _stage.size) * 0.5).max(Vector2.ZERO)
	return pan.clamp(-limit, limit)


func _process(delta: float) -> void:
	if not visible or _shown_zoom == _zoom and _shown_pan == _pan:
		return
	_shown_zoom = KitMotion.approach(_shown_zoom, _zoom, delta, Kit.STEP)
	_shown_pan = Vector2(KitMotion.approach(_shown_pan.x, _pan.x, delta, Kit.STEP), KitMotion.approach(_shown_pan.y, _pan.y, delta, Kit.STEP))
	_place_picture()


func _place_picture() -> void:
	_picture.size = _stage.size * _shown_zoom
	_picture.position = (_stage.size - _picture.size) * 0.5 + _within(_shown_pan, _shown_zoom)


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var at: Vector2 = event.position - _stage.size * 0.5
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(1.15, at)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(1.0 / 1.15, at)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.double_click:
				_dragging = false
				if _zoom > 1.001:
					reset_view()
				else:
					zoom_by(2.5, at)
	elif event is InputEventMouseMotion and _dragging:
		_pan += event.relative
		_settle()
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
	if event.is_action("chart_in"):
		zoom_by(1.5)
	elif event.is_action("chart_out"):
		zoom_by(1.0 / 1.5)
	elif event.is_action("ui_page_up"):
		step_requested.emit(-1)
	elif event.is_action("ui_page_down"):
		step_requested.emit(1)
	elif event is InputEventKey and (event as InputEventKey).keycode in [KEY_0, KEY_KP_0]:
		reset_view()
	elif event is InputEventKey and (event as InputEventKey).keycode == KEY_PLUS:
		zoom_by(1.5)
	else:
		var zoomed := _zoom > 1.001
		for way: Array in [[&"ui_left", Vector2.RIGHT, -1], [&"ui_right", Vector2.LEFT, 1], [&"ui_up", Vector2.DOWN, 0], [&"ui_down", Vector2.UP, 0]]:
			if event.is_action(way[0]):
				if zoomed:
					_pan += way[1] * PAN_STEP
					_settle()
				elif way[2] != 0:
					step_requested.emit(way[2])
				get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
