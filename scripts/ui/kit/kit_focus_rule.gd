class_name KitFocusRule
extends Control

## The thin brass rule that slides to whatever has the keyboard on its page. A control, or
## a parent of it, may say where the rule goes with rule_rect(), in screen coordinates.

signal moved(to: Control)

var _owner: Control
var _from := Rect2()
var _now := Rect2()
var _time := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Starts again, so the next item gets the rule at once and without a sound.
func forget() -> void:
	_owner = null
	_now = Rect2()


static func holder(focused: Control) -> Control:
	var at := focused
	while at != null:
		if at.has_method("rule_rect"):
			return at
		at = at.get_parent_control()
	return focused


func _process(delta: float) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var page := KitPage.of(self)
	if focused == null or page == null or not page.is_ancestor_of(focused) or not focused.is_visible_in_tree():
		if _owner != null:
			_owner = null
			queue_redraw()
		return
	var holder_ := holder(focused)
	var goal: Rect2 = holder_.call("rule_rect") if holder_.has_method("rule_rect") else holder_.get_global_rect()
	goal.position -= global_position
	if focused != _owner or goal.position != _goal.position and _time >= 1.0 and holder_ is KitTabs:
		if _owner != null and focused != _owner:
			KitSound.tick()
		_from = _now if _now.has_area() else goal
		_time = 0.0
		_owner = focused
		moved.emit(focused)
	_goal = goal
	if _time < 1.0 or _now != goal:
		_time = minf(1.0, _time + delta / Kit.STEP)
		var eased := 1.0 - pow(1.0 - _time, 3.0)
		_now = goal if KitMotion.reduced() else Rect2(_from.position.lerp(goal.position, eased), _from.size.lerp(goal.size, eased))
		queue_redraw()

var _goal := Rect2()


func _draw() -> void:
	if _owner == null:
		return
	var brass := Kit.color(self, "brass")
	if KitMotion.reduced():
		brass.a = clampf(_time * 1.5, 0.0, 1.0)
	var y := _now.end.y - 1.0
	var x := _now.position.x
	var end := _now.end.x
	var clear := Color(brass, 0.0)
	var fade := minf(140.0, _now.size.x * 0.35)
	draw_polyline_colors(PackedVector2Array([Vector2(x, y), Vector2(end - fade, y), Vector2(end, y)]), PackedColorArray([brass, brass, clear]), 2.5, true)
	var lozenge := PackedVector2Array([Vector2(x, y), Vector2(x + 7, y - 4.5), Vector2(x + 14, y), Vector2(x + 7, y + 4.5)])
	draw_colored_polygon(lozenge, brass)
	lozenge.append(lozenge[0])
	draw_polyline(lozenge, brass, 1.0, true)
