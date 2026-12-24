class_name KitPage
extends Control

## A full screen page over the live scene. Put things in `content`, which already keeps the
## margins, then call `open(first)`. Esc and the controller's B go back one step: out of a
## confirm step first, then `back_requested`.

signal back_requested()
signal chosen(item: Control)  ## Another item has the focus. Use it for a line of explanation.

enum Kind { PICTURE, PAPER }

const PICTURE_SHADER := preload("res://scripts/ui/kit/kit_picture.gdshader")
const PAPER_SHADER := preload("res://scripts/ui/kit/kit_paper.gdshader")
const CLEAR_SHADER := preload("res://scripts/ui/kit/kit_clear.gdshader")
const CEILING := 0.34  ## As in kit_picture.gdshader.
const SHEET_INSET := 72.0
const SHEET_SHADOW := 60.0

var kind: Kind
var content := MarginContainer.new()
var footer := KitFooter.new()
var rule := KitFocusRule.new()
var _picture := ColorRect.new()
var _sheet: ColorRect
var _blur: Tween
var _question: MarginContainer
var _asked_from: Control
var _clear := Vector2.ZERO  ## set_clear(): the type's width and the fade beside it, in pixels.
var _window: Array[Vector2] = [Vector2(0.5, 0.5), Vector2.ZERO]


## The page that holds `node`, or null.
static func of(node: Node) -> KitPage:
	while node != null:
		if node is KitPage:
			return node
		node = node.get_parent()
	return null


func _init(page_kind: Kind = Kind.PICTURE) -> void:
	kind = page_kind
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	KitDevice.watch()
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.material = ShaderMaterial.new()
	(_picture.material as ShaderMaterial).shader = PICTURE_SHADER
	add_child(_picture)
	if kind == Kind.PAPER:
		_sheet = ColorRect.new()
		_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(SHEET_INSET - SHEET_SHADOW))
		var paper := ShaderMaterial.new()
		paper.shader = PAPER_SHADER
		paper.set_shader_parameter("grain", Kit.art("paper"))
		paper.set_shader_parameter("room", SHEET_SHADOW)
		_sheet.material = paper
		_sheet.resized.connect(func() -> void: paper.set_shader_parameter("size", _sheet.size))
		add_child(_sheet)
	_keep_margins(content)
	add_child(content)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	var side := Kit.MARGIN + (40.0 if kind == Kind.PAPER else 0.0)
	footer.offset_left = side
	footer.offset_right = -side
	footer.offset_bottom = -52.0 - (72.0 if kind == Kind.PAPER else 0.0)
	footer.offset_top = footer.offset_bottom - 40.0
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(footer)
	add_child(rule)
	rule.moved.connect(func(to: Control) -> void: chosen.emit(to))


func _keep_margins(box: MarginContainer) -> void:
	var paper := kind == Kind.PAPER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for margin: Array in [["left", 168 if paper else 128], ["right", 168 if paper else 128], ["top", 136 if paper else 108], ["bottom", 180 if paper else 116]]:
		box.add_theme_constant_override("margin_" + margin[0], margin[1])


## `settled`: another page was here a moment ago, so the picture is already out of focus.
func open(first: Control = null, settled: bool = false) -> void:
	_drop_question()
	rule.forget()
	visible = true
	var seconds := Kit.PAGE
	if _blur != null:
		_blur.kill()
	_set_blur(1.0 if settled else 0.0)
	if not settled:
		_blur = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_blur.tween_method(_set_blur, 0.0, 1.0, seconds)
	KitMotion.arrive(content, Vector2(0, 18), seconds)
	KitMotion.arrive(footer, Vector2.ZERO, seconds)
	KitMotion.arrive(rule, Vector2.ZERO, seconds)
	if _sheet != null:
		KitMotion.arrive(_sheet, Vector2(0, 30), seconds)
	_show_hud(0.0)
	KitSound.paper()
	if first != null:
		first.grab_focus()


## Hides the page at once and lets the picture come back into focus behind it.
func close() -> void:
	_drop_question()
	var layer := get_parent()
	while layer is Control:
		layer = layer.get_parent()
	if is_visible_in_tree() and layer != null:
		_show_hud(1.0)
		var ghost := _picture.duplicate() as ColorRect
		ghost.material = _picture.material.duplicate()
		layer.add_child(ghost)
		var clear := ghost.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		clear.tween_method(func(a: float) -> void: (ghost.material as ShaderMaterial).set_shader_parameter("amount", a), 1.0, 0.0, Kit.STEP)
		clear.tween_callback(ghost.queue_free)
	visible = false


## Hides the page at once for another page, which opens with open(first, true).
func leave() -> void:
	_drop_question()
	visible = false


## The walking display would only be a smudge behind the page.
func _show_hud(alpha: float) -> void:
	var layer := get_parent()
	while layer is Control:
		layer = layer.get_parent()
	var hud := layer.get_node_or_null("HUD") as Control if layer != null else null
	if hud != null:
		KitMotion.fade(hud, alpha, Kit.STEP)


## Lets more light into the part of the picture that carries no type: its middle and its
## reach, as shares of the screen. The rest of the page sinks a little further into navy.
func set_window(middle: Vector2, reach: Vector2) -> void:
	_window = [middle, reach]
	(_picture.material as ShaderMaterial).set_shader_parameter("window_at", middle)
	(_picture.material as ShaderMaterial).set_shader_parameter("window_size", reach)


## Keeps the picture sharp and bright, and darkens it only behind type at the left, `wide`
## pixels of the 1920 x 1080 page from the edge. For a title over a live view.
func set_clear(wide: float, fade: float = 560.0) -> void:
	if _clear == Vector2.ZERO:
		(_picture.material as ShaderMaterial).shader = CLEAR_SHADER
		resized.connect(_fit_clear)
	_clear = Vector2(wide, fade)
	_fit_clear()


func _fit_clear() -> void:
	(_picture.material as ShaderMaterial).set_shader_parameter("reach", _clear.x / maxf(size.x, 1.0))
	(_picture.material as ShaderMaterial).set_shader_parameter("soft", _clear.y / maxf(size.x, 1.0))


## The ground hardest to read on behind `rect`, in shares of the screen: a white sky through
## the grading, or the darkest stain of the paper. A mirror of the two shaders, for tests.
func hardest_ground(rect: Rect2) -> Color:
	if kind == Kind.PAPER:
		return Color(0.78, 0.71, 0.60)
	if _clear != Vector2.ZERO:
		var shade := 1.0 - smoothstep(_clear.x, _clear.x + _clear.y, rect.end.x * size.x)
		var white := Color(0.30, 0.40, 0.56)
		for i in 3:
			white[i] = lerpf(1.0, 0.28 * (1.0 - exp(-white[i] / 0.28)) + [0.004, 0.010, 0.022][i], shade)
		return white
	var window := 0.0
	if _window[1].x > 0.0:
		for i in 25:
			var at: Vector2 = rect.position + rect.size * Vector2(i % 5, i / 5) / 4.0
			window = maxf(window, 1.0 - smoothstep(0.35, 1.0, ((at - _window[0]) / _window[1]).length()))
	var level := CEILING * (1.0 + window)
	var tone := level * (1.0 - exp(-0.60 * 1.08 * (1.0 + 1.2 * window) / level))
	if _window[1].x > 0.0:
		tone = lerpf(tone, 0.092, 0.58 * (1.0 - window))
	return Color(tone + 0.004, tone + 0.010, tone + 0.022)


func _set_blur(amount: float) -> void:
	(_picture.material as ShaderMaterial).set_shader_parameter("amount", amount)


## A confirm step in place of the page. It starts on the safe answer.
func ask(question: String, explained: String, yes: String, no: String, on_yes: Callable) -> void:
	if is_asking():
		return
	_asked_from = get_viewport().gui_get_focus_owner()
	_question = MarginContainer.new()
	_keep_margins(_question)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 26)
	_question.add_child(column)
	column.add_child(KitText.new(question, KitType.HEADING))
	column.add_child(KitText.new(explained, KitType.READING, "quiet"))
	column.add_child(KitRule.new(true))
	var menu := KitMenu.new()
	column.add_child(menu)
	var stay := menu.add(no, "", step_back)
	menu.add(yes, "", func() -> void:
		step_back()
		on_yes.call())
	add_child(_question)
	move_child(rule, -1)
	content.visible = false
	KitMotion.arrive(_question)
	stay.grab_focus()


func is_asking() -> bool:
	return _question != null


## Leaves the confirm step. False if there was none.
func step_back() -> bool:
	if not is_asking():
		return false
	_drop_question()
	KitMotion.arrive(content)
	if is_instance_valid(_asked_from) and _asked_from.is_visible_in_tree():
		_asked_from.grab_focus()
	return true


func _drop_question() -> void:
	content.visible = true
	if _question != null:
		remove_child(_question)
		_question.queue_free()
		_question = null


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 0.5:
		_follow_mouse()
	elif event.is_action_pressed("pause_cancel") and is_asking():
		get_viewport().set_input_as_handled()
		step_back()
	elif event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not step_back():
			back_requested.emit()


## The mouse chooses by pointing, as the keyboard does by stepping.
func _follow_mouse() -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var at := get_viewport().gui_get_hovered_control()
	while at != null and at != self:
		var target: Control = (at as KitRow).control if at is KitRow else at
		if target.focus_mode == Control.FOCUS_ALL and is_ancestor_of(target):
			if not target.has_focus():
				target.grab_focus()
			return
		at = at.get_parent_control()
