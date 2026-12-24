extends PanelContainer

## The Chart (M): a builder's drawing of the whole ship, with every place marked where it lies.
## Left: the drawing (chart_drawing.gd). Right: the side sheet about the chosen place, with
## travel, directions, stories and the ways in (chart_sheet.gd). This script joins the two and
## works out where the visitor is.

signal closed()
signal travel_requested(zone_id: String)

## Lettered decks from the top down, as they are named in the "deck" field of locations.json.
const DECKS: Array[String] = ["Boat Deck", "A-Deck", "B-Deck", "C-Deck", "D-Deck", "E-Deck", "F-Deck", "G-Deck"]
## Where each room lies in the ship (docs/SHIP_GEOMETRY_REFERENCE.md), by its place in walkways.json.
const ROOMS := {
	"grand_staircase": Vector3(0, 14.89, -45.53), "cafe_parisien": Vector3(11.55, 12.10, 36.07), "marconi_room": Vector3(0, 17.87, -52.0),
	"second_class/Library": Vector3(0, 9.5, 75), "second_class/Stateroom": Vector3(10, 3.6, 75),
	"third_class/General Room": Vector3(5.8, 10.2, 112), "third_class/Cabin": Vector3(10.35, 1.7, 100),
	"boiler_room/Boiler Room 6": Vector3(0, -8.4, -67.5),
}
const SHEET_WIDTH := 480.0
const NEAR := 2.6  ## How close the chart comes to a place it was opened for.
## Keys of the chart itself: [action, keys, controller button]. The first key is the one shown.
const KEYS := [
	["chart_out", [KEY_Q, KEY_MINUS, KEY_KP_SUBTRACT], JOY_BUTTON_LEFT_SHOULDER], ["chart_in", [KEY_E, KEY_EQUAL, KEY_KP_ADD], JOY_BUTTON_RIGHT_SHOULDER],
	["chart_up", [KEY_W], -1], ["chart_left", [KEY_A], -1], ["chart_down", [KEY_S], -1], ["chart_right", [KEY_D], -1],
]

var _page := KitPage.new(KitPage.Kind.PAPER)
var _drawing := ChartDrawing.new()
var _sheet := ChartSheet.new()
var _where := KitText.new("", KitType.READING)
var _walks := KitItem.new("Guided walks")
var _way := KitItem.new("Directions")
var _divider := Control.new()
var _heading_deg := 0.0
var _beneath := false  ## The ship's menu waits under the chart.
var _leaving := false  ## The visitor has chosen where to go, so nothing beneath comes back.


func _init() -> void:
	for key: Array in KEYS:
		if InputMap.has_action(key[0]):
			continue
		InputMap.add_action(key[0], 0.3)
		for code: Key in key[1]:
			var press := InputEventKey.new()
			press.physical_keycode = code
			InputMap.action_add_event(key[0], press)
		if key[2] >= 0:
			var button := InputEventJoypadButton.new()
			button.button_index = key[2]
			button.device = -1
			InputMap.action_add_event(key[0], button)


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(_page)
	for margin: Array in [["left", 107], ["right", 150], ["top", 107], ["bottom", 170]]:
		_page.content.add_theme_constant_override("margin_" + margin[0], margin[1])
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 0)
	_page.content.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	columns.add_child(left)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 44)
	var indent := Control.new()
	indent.custom_minimum_size.x = 8
	top.add_child(indent)
	_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_where.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_where)
	top.add_child(_way)
	top.add_child(_walks)
	left.add_child(top)
	left.add_child(_drawing)
	_divider.custom_minimum_size.x = 48
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.draw.connect(_draw_divider)
	columns.add_child(_divider)
	# Not a container, so that a long text on the sheet can never push the page out of shape.
	var frame := Control.new()
	frame.custom_minimum_size.x = SHEET_WIDTH
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.offset_top = 16.0
	frame.add_child(_sheet)
	columns.add_child(frame)

	_page.back_requested.connect(func() -> void:
		if not step_back():
			close_map())
	_page.chosen.connect(func(_to: Control) -> void: _show_hints())
	_drawing.chosen.connect(_on_chosen)
	_drawing.confirmed.connect(func() -> void: _sheet.plate.pressed.emit())
	_drawing.left_at.connect(_leave_drawing)
	_walks.pressed.connect(_sheet._go_to.bind(ChartSheet.Step.WALKS))
	_way.pressed.connect(func() -> void:
		_drawing.choose(_guide().goal()["zone"])
		_sheet._go_to(ChartSheet.Step.WAY))
	_sheet.step_changed.connect(_join_up)
	_sheet.travel_asked.connect(func(zone: String) -> void:
		_go()
		travel_requested.emit(zone))
	_sheet.guide_asked.connect(_start_guiding)
	_sheet.walk_asked.connect(func(id: String) -> void:
		_guide().stop()
		GameState.start_route(id)
		_go())
	_sheet.leave_walk_asked.connect(func() -> void:
		GameState.clear_route()
		_go())
	_sheet.stop_asked.connect(func() -> void:
		_guide().stop()
		_go())
	_sheet.close_asked.connect(_go)
	GameState.settings_changed.connect(_fit)
	_fit()


## `beneath`: the ship's menu is under the chart and comes back when it closes.
func open_map(heading_deg: float = 0.0, highlight_zone: String = "", beneath: bool = false) -> void:
	_heading_deg = heading_deg
	_beneath = beneath
	_leaving = false
	visible = true
	_sheet.guide = _guide()
	var goal := _guide().goal()
	var here := GameState.current_zone_id
	var on_way := highlight_zone == "" and not goal.is_empty()
	_way.visible = not goal.is_empty()
	_drawing.current_zone_id = here
	_drawing.heading_deg = heading_deg
	_drawing.here_at = _visitor_at()
	_drawing.route = _route()
	_drawing.chosen_zone = ""
	_drawing.choose(highlight_zone if FactDatabase.has_location(highlight_zone) else goal["zone"] if on_way else here)
	_drawing.show_whole()
	var place := _where_visitor_is(FactDatabase.get_location(here))
	_where.text = "You are %s, facing %s." % [
		"in the %s, %s" % [place["space"], place["deck"]] if place["space"] != "" else "at %s" % FactDatabase.get_location(here).get("name", here),
		_heading_to_ship_bearing(heading_deg)]
	_sheet.open_on(ChartSheet.Step.WAY if on_way else ChartSheet.Step.PLACE)
	_fit()
	_page.open(_drawing, beneath)
	if highlight_zone != "":
		_drawing.go_near(highlight_zone, NEAR)
	_show_hints()


func close_map() -> void:
	if not visible:
		return
	if _beneath and not _leaving:
		_page.leave()
	else:
		_page.close()
	visible = false
	closed.emit()


## One step back on the side sheet. False if it shows what the chart opened with.
func step_back() -> bool:
	return _sheet.step_back()


## Closes the chart for good, since the visitor is on the way.
func _go() -> void:
	_leaving = true
	close_map()


func first_control() -> Control:
	return _drawing


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _page.visible:
		return
	if event.is_action_pressed("pause_cancel"):
		if step_back():
			get_viewport().set_input_as_handled()
		return
	for way: Array in [["chart_in", 1], ["chart_out", -1]]:
		if event.is_action_pressed(way[0], true):
			get_viewport().set_input_as_handled()
			_drawing.zoom(way[1])
			_show_hints()


func _fit() -> void:
	_where.custom_minimum_size.x = 560.0
	_divider.queue_redraw()


func _on_chosen(zone: String) -> void:
	_sheet.zone = zone
	_sheet.decks_line = _decks_travelled(_where_visitor_is(FactDatabase.get_location(GameState.current_zone_id)), FactDatabase.get_location(zone))
	_sheet.show_place(zone)


# --- The keyboard ---

## The side sheet lies to the right of the drawing, and the two items above it.
func _join_up() -> void:
	_drawing.text = _sheet.plate.text if _sheet.plate != null else ""
	for item in PanelFocus.controls_in(_sheet):
		item.focus_neighbor_left = item.get_path_to(_drawing)
	var first := _sheet.first()
	if first != null:
		first.focus_neighbor_top = first.get_path_to(_walks)
		for item: Control in [_walks, _way]:
			item.focus_neighbor_right = item.get_path_to(first)
			item.focus_neighbor_bottom = item.get_path_to(_drawing)
			item.focus_neighbor_top = NodePath(".")
		if _way.visible:
			_way.focus_neighbor_right = _way.get_path_to(_walks)
		_walks.focus_neighbor_left = _walks.get_path_to(_way if _way.visible else _drawing)
		_way.focus_neighbor_left = _way.get_path_to(_drawing)


func _leave_drawing(side: Vector2) -> void:
	if side == Vector2.RIGHT and _sheet.first() != null:
		_sheet.first().grab_focus()
	elif side == Vector2.UP:
		(_way if _way.visible else _walks).grab_focus()


func _show_hints() -> void:
	var back := [["pause_cancel"], "Back"]
	var zoom := [["chart_out", "chart_in"], "Zoom"]
	if _drawing.has_focus():
		var hints := [[["ui_left", "ui_right", "ui_up", "ui_down"], "Places"], [["ui_accept"], _drawing.text], [["ui_focus_next"], "More"], zoom]
		if _drawing.is_close():
			hints.append([["chart_up", "chart_left", "chart_down", "chart_right"], "Move"])
		_page.footer.show_hints(hints + [back])
	else:
		_page.footer.show_hints([[["ui_up", "ui_down"], "Choose"], [["ui_accept"], "Select"], [["ui_left"], "Drawing"], zoom, back])


func _draw_divider() -> void:
	var hair: Color = Kit.ON_PAPER["text"]
	for line: Array in [[4.0, 0.62], [9.0, 0.42]]:
		_divider.draw_line(Vector2(line[0], 0.0), Vector2(line[0], _divider.size.y), Color(hair, line[1]), 1.2, true)


# --- Guidance ---

func _guide() -> Guide:
	return owner.hud.guide


func _start_guiding(kind: String, id: String) -> void:
	if kind == "place":
		_guide().to_place(id)
	else:
		_guide().to_story(id)
	_go()


## The points still to walk, in ship space, from the visitor on. A room lies where it is in the ship.
func _route() -> PackedVector3Array:
	var line := PackedVector3Array()
	var guide := _guide()
	if guide.goal().is_empty():
		return line
	guide.refresh()
	line.append(_visitor_at())
	for point in guide._path:
		line.append(point["at"] + (ROOMS.get(point["place"], Vector3.ZERO) as Vector3))
	return line


# --- Where the visitor is ---

func _visitor_at() -> Vector3:
	var guide := _guide()
	return guide._position() + (ROOMS.get(guide._here(), Vector3.ZERO) as Vector3)


## The visitor's deck and height. In a room with two spaces, such as the General Room and
## its cabin, the record names one deck for each space, in the same order as the scene.
func _where_visitor_is(loc: Dictionary) -> Dictionary:
	var decks := _named_decks(loc)
	var ship_pos := FactDatabase.vec3_from_array(loc.get("ship_position", [0, 18, 0]))
	var here := {"id": str(loc.get("id", "")), "deck": decks[0] if not decks.is_empty() else "", "place": _place_name(loc), "y": ship_pos.y, "space": ""}
	var manager := owner.get_node_or_null("InteriorManager") if owner != null else null
	if manager == null or manager.active_interior_id != str(loc.get("id", "")) or not is_instance_valid(manager.active_space):
		return here
	var space: Node3D = manager.active_space
	if not space.is_in_group("room_space"):
		return here
	var spaces := space.get_parent().get_children().filter(func(n: Node) -> bool: return n.is_in_group("room_space"))
	var index := spaces.find(space)
	if spaces.size() < 2 or decks.size() != spaces.size():
		return here
	here["space"] = str(space.name)
	here["deck"] = decks[index]
	here["y"] = ship_pos.y + space.position.y
	return here


## Deck letters between the visitor's deck and the one where map travel arrives, which is the
## first deck named in the record. Neither the lookout nor the tank top has a letter, so
## trips to and from them give the height difference instead of a made-up count.
func _decks_travelled(here: Dictionary, loc: Dictionary) -> String:
	var decks := _named_decks(loc)
	if here["deck"] == "" or decks.is_empty():
		var rise: float = FactDatabase.vec3_from_array(loc.get("ship_position", [0, 18, 0])).y - here["y"]
		if absf(rise) < 0.5:
			return "You are here."
		return "About %d metres %s from here. The %s has no deck letter." % [
			roundi(absf(rise)), "up" if rise > 0.0 else "down", (_place_name(loc) if decks.is_empty() else str(here["place"])).to_lower()]
	if here["id"] == str(loc.get("id", "")) and decks[0] == here["deck"]:
		return "You are here."
	var steps := DECKS.find(decks[0]) - DECKS.find(here["deck"])
	if steps == 0:
		return "On the same deck as you."
	return "%d deck%s %s from here, on %s." % [absi(steps), "" if absi(steps) == 1 else "s", "down" if steps > 0 else "up",
		"the Boat Deck" if decks[0] == "Boat Deck" else decks[0]]


func _place_name(loc: Dictionary) -> String:
	return str(loc.get("deck", "")).get_slice(" (", 0)


## Lettered decks in a record's "deck" field, in the order they are written.
func _named_decks(loc: Dictionary) -> Array[String]:
	var text := str(loc.get("deck", ""))
	var found: Array[String] = []
	for deck in DECKS:
		if deck in text:
			found.append(deck)
	found.sort_custom(func(a: String, b: String) -> bool: return text.find(a) < text.find(b))
	return found


func _heading_to_ship_bearing(deg: float) -> String:
	var a := fposmod(deg, 360.0)
	if a < 45.0 or a >= 315.0:
		return "the bow"
	if a < 135.0:
		return "starboard"
	if a < 225.0:
		return "the stern"
	return "port"
