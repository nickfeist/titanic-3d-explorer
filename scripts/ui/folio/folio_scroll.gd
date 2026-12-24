class_name FolioScroll
extends VBoxContainer

## A column of paper that can be longer than the page. A small mark at its foot shows that it
## goes on. turn() moves it by keys, eased.

const MARK := 22.0

var scroll := ScrollContainer.new()
var column := VBoxContainer.new()
var _mark := Control.new()
var _goal := -1.0


func _init() -> void:
	add_theme_constant_override("separation", 0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.follow_focus = true
	scroll.add_child(column)
	add_child(scroll)
	_mark.custom_minimum_size.y = MARK
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	add_child(_mark)
	var bar := scroll.get_v_scroll_bar()
	bar.changed.connect(_mark.queue_redraw)
	bar.value_changed.connect(func(_at: float) -> void: _mark.queue_redraw())


func furthest() -> float:
	return maxf(0.0, scroll.get_v_scroll_bar().max_value - scroll.size.y)


func turn(by: float) -> void:
	var from := _goal if _goal >= 0.0 else float(scroll.scroll_vertical)
	_goal = clampf(from + by, 0.0, furthest())
	if KitMotion.reduced():
		scroll.scroll_vertical = roundi(_goal)
		_goal = -1.0
	else:
		scroll.scroll_vertical += roundi((_goal - scroll.scroll_vertical) * 0.12)


func to_top() -> void:
	_goal = -1.0
	scroll.scroll_vertical = 0


## Handles Up, Down, Page Up and Page Down. `pages_only` leaves the arrows to the menu.
func read_on(event: InputEvent, pages_only: bool = false) -> bool:
	for way: Array in [[&"ui_page_down", scroll.size.y * 0.8], [&"ui_page_up", -scroll.size.y * 0.8], [&"ui_down", 110.0], [&"ui_up", -110.0]]:
		if event.is_action_pressed(way[0], true) and not (pages_only and way[0] in [&"ui_down", &"ui_up"]):
			turn(way[1])
			return true
	return false


func _process(delta: float) -> void:
	if _goal < 0.0:
		return
	var now := KitMotion.approach(scroll.scroll_vertical, _goal, delta, Kit.STEP)
	var next := roundi(now)
	if next == scroll.scroll_vertical:
		next += int(signf(_goal - now))
	scroll.scroll_vertical = next
	if absf(_goal - next) < 1.5:
		scroll.scroll_vertical = roundi(_goal)
		_goal = -1.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_goal = -1.0


## Lines do not break off at the edge of the page: they fade into the paper.
func _fade_edge(edge: float, inward: float) -> void:
	var paper := Color(0.930, 0.889, 0.797)
	var clear := Color(paper, 0.0)
	# A solid strip on the edge itself, or a row of cut letters shows at small sizes.
	var solid := signf(inward) * 4.0
	_mark.draw_rect(Rect2(-4, edge - 2.0 + minf(solid, 0.0), _mark.size.x + 4, 6.0), paper)
	edge += solid
	inward -= solid
	_mark.draw_polygon(PackedVector2Array([Vector2(-4, edge), Vector2(_mark.size.x, edge), Vector2(_mark.size.x, edge + inward), Vector2(-4, edge + inward)]), PackedColorArray([paper, paper, clear, clear]))


func _draw_mark() -> void:
	if scroll.scroll_vertical > 3:
		_fade_edge(-scroll.size.y, 34.0)
	if furthest() - scroll.scroll_vertical < 3.0:
		return
	_fade_edge(0.0, -40.0)
	var ink := Color(Kit.color(self, "text"), 0.5)
	var middle := _mark.size.x / 2.0
	Kit.hairline(_mark, 0, middle - 22, 9, Color(ink, 0.22))
	Kit.hairline(_mark, middle + 22, _mark.size.x, 9, Color(ink, 0.22))
	_mark.draw_polyline(PackedVector2Array([Vector2(middle - 8, 5), Vector2(middle, 12), Vector2(middle + 8, 5)]), Kit.color(self, "brass"), 2.0, true)
