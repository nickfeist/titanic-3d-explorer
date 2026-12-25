class_name ChartDrawing
extends Control

## The sheet itself: the starboard profile cut open at the rooms, the plan from above, the
## places, the visitor and the way there. It has the keyboard while places are chosen: the
## arrows step from place to place, and Enter does what `text` says.
##
## The sheet is measured in metres. Across is the ship's -Z, so the bow is at the right, as it
## is when one looks at the starboard side. Down is -Y on the profile. On the plan, whose
## middle line lies at PLAN_AT, down is starboard.

signal chosen(zone_id: String)
signal confirmed()
signal left_at(side: Vector2)  ## An arrow led off the drawing, to the menus beside or above it.

## As in tools/ui/build_chart.py.
const LENGTH := Vector2(-138.0, 138.0)
const PROFILE := Vector2(-12.0, 55.0)
const PLAN := Vector2(-16.0, 16.0)
const PLAN_AT := 46.0
const ART := "res://assets/ui/chart/"
const SHEET := Rect2(-143.0, -68.0, 286.0, 173.0)
const RULER_AT := 73.0
const TITLE_AT := 82.0

const CLOSEST := 5.6    ## As many times as large as the whole sheet.
const STEP_IN := 1.75
const PAN := 900.0      ## Pixels a second.
const LEADER := 176.0   ## From a place to its name, at most, once the ship is near.
const CARMINE := Color(0.60, 0.085, 0.07)
const PAPER := Color(0.938, 0.900, 0.812)
const HULL := Color(0.700, 0.708, 0.675)  ## The black hull, as washed on the paper.

## Names stand in two rows, above the ship and below the keel. Left and right follow a row.
const BELOW := ["third_class", "second_class", "cafe_parisien", "swimming_bath", "boiler_room"]

## Decks inside the hull. C-Deck follows the well decks and the rooms. E- and F-Deck keep the
## stateroom's and the cabin's depth below it, so amidships and forward they are estimates.
const C_DECK: Array[Vector2] = [
	Vector2(-128.0, 12.6), Vector2(-96.4, 10.7), Vector2(-80.8, 10.1), Vector2(-40.0, 9.3), Vector2(30.0, 9.2),
	Vector2(75.0, 9.5), Vector2(102.5, 10.0), Vector2(128.0, 11.0),
]
const LOWER_DECKS := [["C-Deck", 0.0, 32.0], ["E-Deck", 5.9, 2.0], ["F-Deck", 8.5, -28.0]]  ## [name, metres below C-Deck, Z of its name]

## Stairs, the ladder and the ways into the rooms, as (Z, Y), with the places they serve.
const LINKS := [
	[Vector2(-96.4, 13.6), Vector2(-91.8, 10.5), ["bow"]],
	[Vector2(-90.5, 10.5), Vector2(-89.9, 27.6), ["bow", "crows_nest"]],
	[Vector2(-85.2, 10.3), Vector2(-80.8, 15.7), ["bow", "promenade"]],
	[Vector2(-53.9, 17.9), Vector2(-53.9, 15.0), ["boat_deck", "promenade"]],
	[Vector2(75.8, 17.9), Vector2(80.2, 15.0), ["boat_deck", "promenade", "stern"]],
	[Vector2(86.9, 15.1), Vector2(91.2, 9.7), ["promenade", "stern"]],
	[Vector2(98.0, 9.9), Vector2(102.5, 12.8), ["stern"]],
	[Vector2(119.0, 13.3), Vector2(123.0, 16.5), ["stern"]],
	[Vector2(18.26, 14.78), Vector2(23.8, 12.1), ["cafe_parisien", "promenade"]],
	[Vector2(66.0, 17.75), Vector2(69.0, 9.5), ["boat_deck", "second_class"]],
	[Vector2(81.0, 9.5), Vector2(76.5, 3.6), ["second_class"]],
	[Vector2(102.4, 9.92), Vector2(106.6, 10.2), ["stern", "third_class"]],
	[Vector2(117.4, 10.2), Vector2(100.0, 1.7), ["third_class"]],
	[Vector2(-96.3, 10.65), Vector2(-75.7, -8.4), ["bow", "boiler_room"]],
	[Vector2(-41.5, 17.73), Vector2(-39.6, 1.2), ["boat_deck", "swimming_bath"]],
]

## What Enter does here. The plate on the side sheet says the same.
var text := "Travel Here"
var current_zone_id := ""
var chosen_zone := ""
var here_at := Vector3.ZERO     ## The visitor, in ship space.
var heading_deg := 0.0
var route: PackedVector3Array = []  ## The way there, in ship space, from the visitor on.

var _print := ColorRect.new()
var _marks := Control.new()
var _middle := SHEET.get_center()  ## The sheet point at the middle of the view, and how close it is.
var _close := 1.0
var _to_middle := _middle
var _to_close := 1.0
var _pin_rects: Dictionary = {}    ## Place -> the mark, at its real position.
var _label_rects: Dictionary = {}  ## Place -> its name, at the end of the leader.
var _rule := Rect2()
var _glow := 0.0
var _dragged := Vector2.INF
var _was_dragged := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	for child: Control in [_print, _marks]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(child)
	_marks.draw.connect(_draw_marks)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	resized.connect(_settle)


func _ready() -> void:
	GameState.settings_changed.connect(_place_all)
	for file in _files():
		ResourceLoader.load_threaded_request(file)


static func _files() -> Array[String]:
	var all: Array[String] = []
	for part in ["profile", "plan"]:
		for size_ in ["far", "mid", "near", "wash"]:
			all.append(ART + "%s_%s.png" % [part, size_])
	return all


func _load_print() -> void:
	if _print.material != null:
		return
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://scripts/ui/chart/chart_drawing.gdshader")
	for file in _files():
		ink.set_shader_parameter(file.get_file().get_basename(), ResourceLoader.load_threaded_get(file))
	ink.set_shader_parameter("profile_box", Vector4(LENGTH.x, -PROFILE.y, LENGTH.y - LENGTH.x, PROFILE.y - PROFILE.x))
	ink.set_shader_parameter("plan_box", Vector4(LENGTH.x, PLAN_AT + PLAN.x, LENGTH.y - LENGTH.x, PLAN.y - PLAN.x))
	_print.material = ink


# --- Where things lie ---

## Pixels to a metre with the whole sheet in view.
func _whole() -> float:
	return minf(maxf(size.x, 100.0) / SHEET.size.x, maxf(size.y, 100.0) / SHEET.size.y)


func _per_metre() -> float:
	return _whole() * _close


func _to_view(sheet: Vector2) -> Vector2:
	return (sheet - _middle) * _per_metre() + size / 2.0


func _to_sheet(view: Vector2) -> Vector2:
	return (view - size / 2.0) / _per_metre() + _middle


## A point of the ship on the profile.
func _map_ship(z: float, y: float) -> Vector2:
	return _to_view(Vector2(-z, -y))


## The same point on the plan.
func _map_plan(z: float, x: float) -> Vector2:
	return _to_view(Vector2(-z, PLAN_AT + x))


func _place_at(zone: String) -> Vector3:
	return FactDatabase.vec3_from_array(FactDatabase.get_location(zone).get("ship_position", [0, 18, 0]))


## Keeps the sheet in the view, and in its middle where it is smaller than the view.
func _held(middle: Vector2, close: float) -> Vector2:
	var half := size / (_whole() * close) / 2.0
	var at := middle
	for axis in 2:
		if half[axis] * 2.0 >= SHEET.size[axis]:
			at[axis] = SHEET.get_center()[axis]
		else:
			at[axis] = clampf(at[axis], SHEET.position[axis] + half[axis], SHEET.end[axis] - half[axis])
	return at


# --- Moving over the sheet ---

## The whole ship, at once.
func show_whole() -> void:
	_to_close = 1.0
	_to_middle = SHEET.get_center()
	_settle()


func _settle() -> void:
	_to_middle = _held(_to_middle, _to_close)
	_close = _to_close
	_middle = _to_middle
	_place_all()


func is_close() -> bool:
	return _to_close > 1.01


func is_moving() -> bool:
	return not is_equal_approx(_close, _to_close) or not _middle.is_equal_approx(_to_middle)


## Closer (1) or further off (-1). The chosen place comes to the middle.
func zoom(way: int) -> void:
	var goal := clampf(_to_close * (STEP_IN if way > 0 else 1.0 / STEP_IN), 1.0, CLOSEST)
	if goal < 1.15:
		goal = 1.0
	if way > 0 and chosen_zone != "":
		_to_middle = _middle_for(chosen_zone)
	_go_to(_to_middle, goal)


func go_near(zone: String, close: float) -> void:
	_go_to(_middle_for(zone), close)


## The place and its name, both well inside the view.
func _middle_for(zone: String) -> Vector2:
	var at := _place_at(zone)
	return Vector2(-at.z, -at.y + (0.0 if zone in BELOW else -2.0))


func _go_to(middle: Vector2, close: float) -> void:
	_to_close = close
	_to_middle = _held(middle, close)
	if KitMotion.reduced():
		_settle()
		_marks.modulate.a = 0.0
		KitMotion.fade(_marks, 1.0)


## The wheel and the trackpad keep the point under the pointer where it is.
func _zoom_at(view: Vector2, times: float) -> void:
	var under := _to_sheet(view)
	_to_close = clampf(_to_close * times, 1.0, CLOSEST)
	_to_middle = _held(under - (view - size / 2.0) / (_whole() * _to_close), _to_close)
	if KitMotion.reduced():
		_settle()


func choose(zone: String) -> void:
	if zone == "" or zone == chosen_zone:
		return
	chosen_zone = zone
	if is_close():
		_go_to(_middle_for(zone), _to_close)
	_place_all()
	chosen.emit(zone)


## The next place from `zone`, or "" at the end of the row.
func neighbour(zone: String, way: Vector2) -> String:
	var row := _row(zone in BELOW)
	if way.x != 0.0:
		var next := row.find(zone) + int(way.x)
		return row[next] if next >= 0 and next < row.size() else ""
	if (zone in BELOW) == (way.y > 0.0):
		return ""
	var other := _row(way.y > 0.0)
	var x := _place_at(zone).z
	other.sort_custom(func(a: String, b: String) -> bool: return absf(_place_at(a).z - x) < absf(_place_at(b).z - x))
	return other[0] if not other.is_empty() else ""


## The places of one row, from the stern to the bow.
func _row(below: bool) -> Array[String]:
	var row: Array[String] = []
	for loc in FactDatabase.get_all_locations():
		if (str(loc["id"]) in BELOW) == below:
			row.append(str(loc["id"]))
	row.sort_custom(func(a: String, b: String) -> bool: return _place_at(a).z > _place_at(b).z)
	return row


func _gui_input(event: InputEvent) -> void:
	for way: Array in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
		if event.is_action_pressed(way[0], true):
			accept_event()
			var next := neighbour(chosen_zone, way[1])
			if next != "":
				KitSound.tick()
				choose(next)
			else:
				left_at.emit(way[1])
			return
	if event.is_action_pressed("ui_accept"):
		accept_event()
		KitSound.brass()
		confirmed.emit()
	elif event is InputEventMouseButton:
		_on_button(event)
	elif event is InputEventMouseMotion and _dragged != Vector2.INF:
		var moved: Vector2 = event.position - _dragged
		if _was_dragged or moved.length() > 6.0:
			_was_dragged = true
			_dragged = event.position
			_to_middle = _held(_to_middle - moved / _per_metre(), _to_close)
			_middle = _to_middle
			_place_all()
	elif event is InputEventMouseMotion:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _place_under(event.position) != "" else Control.CURSOR_ARROW
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.position, event.factor)
	elif event is InputEventPanGesture:
		_to_middle = _held(_to_middle + event.delta * 24.0 / _per_metre(), _to_close)


func _on_button(event: InputEventMouseButton) -> void:
	accept_event()
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			var turn := 0.14 * (event.factor if event.factor > 0.0 else 1.0)
			_zoom_at(event.position, exp(turn if event.button_index == MOUSE_BUTTON_WHEEL_UP else -turn))
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			_dragged = event.position
			_was_dragged = false
			if event.double_click and _place_under(event.position) == chosen_zone:
				confirmed.emit()
			return
		_dragged = Vector2.INF
		var under := _place_under(event.position)
		if not _was_dragged and under != "" and under != chosen_zone:
			KitSound.tick()
			choose(under)


func _place_under(at: Vector2) -> String:
	for zone: String in _label_rects:
		if (_label_rects[zone] as Rect2).grow(6.0).has_point(at) or (_pin_rects[zone] as Rect2).has_point(at):
			return zone
	return ""


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_load_print()
	var push := Input.get_vector("chart_left", "chart_right", "chart_up", "chart_down")
	if push != Vector2.ZERO:
		_to_middle = _held(_to_middle + push * PAN * delta / _per_metre(), _to_close)
	if is_moving():
		var share := 1.0 - exp(-delta * 11.0)
		# Closeness is eased in steps of the same proportion, so that the ship comes nearer evenly.
		_close = exp(lerpf(log(_close), log(_to_close), share))
		_middle = _middle.lerp(_to_middle, share)
		if absf(_close / _to_close - 1.0) < 0.002 and _middle.distance_to(_to_middle) * _per_metre() < 0.5:
			_close = _to_close
			_middle = _to_middle
		_place_all()
	if _label_rects.has(chosen_zone):
		var goal: Rect2 = _label_rects[chosen_zone]
		var share := 1.0 if KitMotion.reduced() or not _rule.has_area() or is_moving() else 1.0 - exp(-delta * 18.0)
		_rule = Rect2(_rule.position.lerp(goal.position, share), _rule.size.lerp(goal.size, share))
	var now := KitMotion.approach(_glow, 1.0 if has_focus() else 0.0, delta)
	if now != _glow:
		_glow = now
		_marks.queue_redraw()
	if _print.material != null:
		var span := size / _per_metre()
		var from := _middle - span / 2.0
		var ink := _print.material as ShaderMaterial
		ink.set_shader_parameter("window", Vector4(from.x, from.y, span.x, span.y))
		ink.set_shader_parameter("per_metre", _per_metre() * get_viewport().get_final_transform().get_scale().y)


## Under the chosen name, for the page's brass rule.
func rule_rect() -> Rect2:
	return Rect2(global_position + _rule.position, _rule.size + Vector2(0.0, 4.0))


# --- Names ---

func _in_view(at: Vector2) -> bool:
	return at.x > 6.0 and at.y > 6.0 and at.x < size.x - 6.0 and at.y < size.y - 6.0


## Finds a clear spot for each name: straight above or below its place, moved along if a
## neighbour stands there. Only places in view have one.
func _place_all() -> void:
	_pin_rects.clear()
	_label_rects.clear()
	var high := KitType.height(KitType.READING)
	for loc in FactDatabase.get_all_locations():
		var id := str(loc["id"])
		var at := _place_at(id)
		_pin_rects[id] = Rect2(_map_ship(at.z, at.y) - Vector2(5.5, 5.5), Vector2(11, 11))
	for below: bool in [false, true]:
		var row := _row(below).filter(func(id: String) -> bool: return _in_view(_pin_rects[id].get_center()))
		var line := _to_view(Vector2(0.0, 17.5 if below else -61.0)).y
		var boxes: Array[Rect2] = []
		for id: String in row:
			var at: Vector2 = _pin_rects[id].get_center()
			var wide := KitType.width(KitType.READING, name_of(id))
			var y := line
			if is_close():
				y = minf(line, at.y + LEADER) if below else maxf(line, at.y - LEADER)
				y = clampf(y, high * 0.5 + 8.0, size.y - high * 0.5 - 8.0)
			boxes.append(Rect2(at.x - wide / 2.0, y - high / 2.0, wide, high))
		_spread(boxes)
		for i in row.size():
			_label_rects[row[i]] = boxes[i]
	_marks.queue_redraw()


static func _spread_apart(boxes: Array[Rect2], gap: float) -> bool:
	var clear := true
	for i in boxes.size() - 1:
		var over := boxes[i].end.x + gap - boxes[i + 1].position.x
		if over > 0.05:
			boxes[i].position.x -= over / 2.0
			boxes[i + 1].position.x += over / 2.0
			clear = false
	return clear


func _spread(boxes: Array[Rect2]) -> void:
	for turn in 200:
		var clear := _spread_apart(boxes, 22.0)
		for i in boxes.size():
			var held := clampf(boxes[i].position.x, 10.0, maxf(10.0, size.x - 10.0 - boxes[i].size.x))
			clear = clear and is_equal_approx(held, boxes[i].position.x)
			boxes[i].position.x = held
		if clear:
			return


static func name_of(zone: String) -> String:
	return str(FactDatabase.get_location(zone).get("map_label", zone))


# --- Drawing ---

func _draw_marks() -> void:
	var ink: Color = Kit.ON_PAPER["text"]
	var brass: Color = Kit.ON_PAPER["brass"]
	_draw_sea()
	_draw_decks(ink)
	_draw_ruler(ink)
	_draw_title(ink)
	for link: Array in LINKS:
		if chosen_zone in link[2]:
			_dots(PackedVector2Array([_map_ship(link[0].x, link[0].y), _map_ship(link[1].x, link[1].y)]), brass, 1.6, 6.0)
	if route.size() > 1:
		for plan: bool in [false, true]:
			var line := PackedVector2Array()
			for at in route:
				line.append(_map_plan(at.z, at.x) if plan else _map_ship(at.z, at.y))
			_dots(line, CARMINE, 2.2, 8.0)
			_marks.draw_arc(line[-1], 7.0, 0.0, TAU, 32, CARMINE, 2.0, true)
	for zone: String in _label_rects:
		if zone != chosen_zone:
			_draw_place(zone, ink, brass)
	_draw_visitor()
	if _label_rects.has(chosen_zone):
		_draw_place(chosen_zone, ink, brass)


func _draw_place(zone: String, ink: Color, brass: Color) -> void:
	var is_chosen := zone == chosen_zone
	var at: Vector2 = _pin_rects[zone].get_center()
	var box: Rect2 = _label_rects[zone]
	var below := box.position.y > at.y
	var foot := Vector2(clampf(at.x, box.position.x + 6.0, box.end.x - 6.0), box.position.y - 2.0 if below else box.end.y + (6.0 if is_chosen else 1.0))
	var tint := brass if is_chosen else ink
	_marks.draw_line(at, foot, Color(PAPER, 0.75), 4.0, true)
	_marks.draw_line(at, foot, Color(tint, 1.0 if is_chosen else 0.72), 2.0 if is_chosen else 1.1, true)
	# An engraved mark: a ring with a dot.
	var ring := 7.0 if is_chosen else 5.0
	_marks.draw_circle(at, ring + 2.0, PAPER, true, -1.0, true)
	_marks.draw_arc(at, ring, 0.0, TAU, 32, tint, 1.8, true)
	_marks.draw_circle(at, 3.4 if is_chosen else 1.9, tint, true, -1.0, true)
	_words(KitType.READING, name_of(zone), box.position.x, box.get_center().y, tint)


## One line, on paper left bare around the letters.
func _words(style: int, words: String, x: float, y: float, tint: Color, ground := PAPER) -> void:
	var face := KitType.font(style)
	var px := KitType.size(style)
	var base := Vector2(x, y + (face.get_ascent(px) - face.get_descent(px)) / 2.0)
	_marks.draw_string_outline(face, base, KitType.shown(style, words), HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, Color(ground, 0.9 * tint.a))
	_marks.draw_string(face, base, KitType.shown(style, words), HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)


func _draw_visitor() -> void:
	var toward := Vector2.RIGHT.rotated(deg_to_rad(heading_deg))
	var on_plan := _map_plan(here_at.z, here_at.x)
	_draw_pointer(on_plan, toward)
	# From the side one sees only whether the visitor looks forward or aft.
	_draw_pointer(_map_ship(here_at.z, here_at.y + 0.9), Vector2(signf(toward.x), 0.0) if absf(toward.x) > 0.35 else Vector2.ZERO)
	var words := "You are here"
	var wide := KitType.width(KitType.READING, words)
	var x := clampf(on_plan.x - wide / 2.0, 10.0, maxf(10.0, size.x - wide - 10.0))
	var y := on_plan.y + 26.0 + KitType.height(KitType.READING) / 2.0
	if y < _to_view(Vector2(0.0, RULER_AT)).y - 14.0 or is_close():
		_words(KitType.READING, words, x, y, CARMINE)


func _draw_pointer(at: Vector2, toward: Vector2) -> void:
	_marks.draw_circle(at, 9.0, PAPER, true, -1.0, true)
	if toward != Vector2.ZERO:
		var side := toward.orthogonal()
		var head := PackedVector2Array([at + toward * 22.0, at + toward * 5.0 + side * 8.5, at + toward * 5.0 - side * 8.5])
		var rim := head.duplicate()
		rim.append(head[0])
		_marks.draw_polyline(rim, PAPER, 5.0, true)
		_marks.draw_colored_polygon(head, CARMINE)
	_marks.draw_circle(at, 6.5, CARMINE, true, -1.0, true)
	_marks.draw_circle(at, 2.4, PAPER, true, -1.0, true)


## A line of round dots at even distances, through all its corners.
func _dots(line: PackedVector2Array, tint: Color, radius: float, every: float) -> void:
	var left := every
	var view := Rect2(Vector2.ZERO, size).grow(20.0)
	for i in range(1, line.size()):
		var from := line[i - 1]
		var long := from.distance_to(line[i])
		while left < long:
			var at := from.lerp(line[i], left / long)
			if view.has_point(at):
				_marks.draw_circle(at, radius + 1.0, Color(PAPER, 0.8), true, -1.0, true)
				_marks.draw_circle(at, radius, tint, true, -1.0, true)
			left += every
		left -= long


func _c_deck_y(z: float) -> float:
	for i in range(1, C_DECK.size()):
		if z <= C_DECK[i].x:
			return remap(z, C_DECK[i - 1].x, C_DECK[i].x, C_DECK[i - 1].y, C_DECK[i].y)
	return C_DECK[-1].y


func _draw_decks(ink: Color) -> void:
	for deck: Array in LOWER_DECKS:
		var line := PackedVector2Array()
		for at in C_DECK:
			line.append(_map_ship(at.x, at.y - deck[1]))
		for i in range(1, line.size()):
			_marks.draw_dashed_line(line[i - 1], line[i], Color(ink, 0.42), 1.0, 9.0, true, true)
		var at := _map_ship(deck[2], _c_deck_y(deck[2]) - deck[1])
		_words(KitType.LABEL, deck[0], at.x, at.y, ink, HULL)


func _draw_sea() -> void:
	var sea := Color(0.14, 0.30, 0.40)
	var left := _to_view(Vector2(SHEET.position.x + 2.0, 0.0))
	var right := _to_view(Vector2(SHEET.end.x - 2.0, 0.0))
	_marks.draw_line(left, right, Color(sea, 0.85), 1.6, true)


## Metres ahead and astern of amidships, where the ship's own measures begin.
func _draw_ruler(ink: Color) -> void:
	var y := _to_view(Vector2(0.0, RULER_AT)).y
	_marks.draw_line(Vector2(_map_ship(134.5, 0.0).x, y), Vector2(_map_ship(-134.5, 0.0).x, y), ink, 1.2, true)
	for z in range(-134, 135, 1 if is_close() else 2):
		var x := _map_ship(z, 0.0).x
		if x < -40.0 or x > size.x + 40.0:
			continue
		var tall := 9.0 if z % 10 == 0 else 4.0
		_marks.draw_line(Vector2(x, y), Vector2(x, y - tall), Color(ink, 0.8), 1.0, true)
		if z % 20 == 0:
			var words := str(absi(z))
			_words(KitType.KEY, words, x - KitType.width(KitType.KEY, words) / 2.0, y + 15.0 * Kit.text_scale(), ink)


## Fades as the ship comes nearer, since it is lettered in the size of the page.
func _title_alpha() -> float:
	return clampf(1.0 - (_close - 1.0) * 4.0, 0.0, 1.0)


## [words, style, rectangle] for each line of the title block.
func title_lines() -> Array:
	var top := _to_view(Vector2(0.0, TITLE_AT))
	var left := _map_ship(134.5, 0.0).x
	var right := _map_ship(-134.5, 0.0).x
	var tall := KitType.height(KitType.HEADING)
	var small := KitType.height(KitType.READING)
	var lines := [["R.M.S. Titanic", KitType.HEADING, Rect2(left, top.y + 6.0, KitType.width(KitType.HEADING, "R.M.S. Titanic"), tall)]]
	var row := 0
	for words: String in ["Side and plan, open at the rooms", "269 metres, drawn for this game"]:
		var wide := KitType.width(KitType.READING, words)
		lines.append([words, KitType.READING, Rect2(right - wide, top.y + 6.0 + row * small, wide, small)])
		row += 1
	return lines


func _draw_title(ink: Color) -> void:
	var alpha := _title_alpha()
	if alpha <= 0.0:
		return
	var y := _to_view(Vector2(0.0, TITLE_AT)).y
	var left := _map_ship(134.5, 0.0).x
	var right := _map_ship(-134.5, 0.0).x
	_marks.draw_line(Vector2(left, y), Vector2(right, y), Color(ink, alpha), 1.8, true)
	_marks.draw_line(Vector2(left, y + 4.0), Vector2(right, y + 4.0), Color(ink, alpha * 0.8), 1.0, true)
	for line: Array in title_lines():
		_words(line[1], line[0], line[2].position.x, line[2].get_center().y, Color(ink, alpha))
