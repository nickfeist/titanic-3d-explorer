class_name PanelFocus
extends Control

## Keyboard focus for every panel. Draws an outline around the control that has the
## keyboard, and finds where the keyboard should start when a panel opens.

const OUTLINE := Color(1.0, 0.93, 0.62)

var _by_keyboard := false
var _drawn := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Every control under `root` that the keyboard can reach, in Tab order. Leaves out the old
## cards of a list that has just been rebuilt, which stay in the tree until the frame ends.
static func controls_in(root: Control) -> Array[Control]:
	var found: Array[Control] = []
	if root == null or root.is_queued_for_deletion() or not root.visible:
		return found
	if root.focus_mode == Control.FOCUS_ALL and not (root is BaseButton and (root as BaseButton).disabled):
		found.append(root)
	for child in root.get_children():
		found.append_array(controls_in(child as Control))
	return found


static func first_in(root: Control) -> Control:
	var found := controls_in(root)
	return found[0] if not found.is_empty() else null


## The buttons under `root` whose text is `text`.
static func buttons_named(root: Control, text: String) -> Array[Control]:
	return controls_in(root).filter(func(c: Control) -> bool: return c is Button and c.text == text)


## True if the keyboard is somewhere inside `panel`.
static func is_in(panel: Control) -> bool:
	var focused := panel.get_viewport().gui_get_focus_owner()
	return focused != null and panel.is_ancestor_of(focused)


## Moves the keyboard to `target`, and keeps the focused control in view in scrolling lists.
static func give(panel: Control, target: Control) -> void:
	for scroll: ScrollContainer in panel.find_children("*", "ScrollContainer", true, false):
		scroll.follow_focus = true
	if target != null and target.is_visible_in_tree():
		target.grab_focus()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_by_keyboard = true
	elif event is InputEventMouseButton:
		_by_keyboard = false


func _process(_delta: float) -> void:
	var rect := _outline_rect()
	if rect != _drawn:
		_drawn = rect
		queue_redraw()


func _outline_rect() -> Rect2:
	var focused := get_viewport().gui_get_focus_owner()
	if not _by_keyboard or focused == null or not focused.is_visible_in_tree():
		return Rect2()
	var rect := focused.get_global_rect().grow(4.0)
	var parent := focused.get_parent_control()
	while parent != null:
		if parent is ScrollContainer:
			rect = rect.intersection(parent.get_global_rect().grow(4.0))
		parent = parent.get_parent_control()
	return rect


func _draw() -> void:
	# A kit page shows the focus itself, with its brass rule, and so does an activity.
	var focused := get_viewport().gui_get_focus_owner()
	if _drawn.has_area() and KitPage.of(focused) == null and focused != null and not focused.has_method("rule_rect"):
		draw_rect(_drawn.grow(1.5), Color(0.02, 0.04, 0.08), false, 6.0)
		draw_rect(_drawn, OUTLINE, false, 3.0)
