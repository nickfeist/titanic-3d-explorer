class_name ChartSheet
extends VBoxContainer

## The side sheet of the chart. It shows one step at a time: the chosen place and what can be
## done there, its stories, the ways in, the guided walks, or the way to where the visitor is
## being guided. chart steps (`step`) go back one at a time with step_back().

signal travel_asked(zone_id: String)
signal guide_asked(kind: String, id: String)
signal walk_asked(route_id: String)
signal leave_walk_asked()
signal stop_asked()
signal close_asked()
signal step_changed()

enum Step { PLACE, STORIES, WAYS, WALKS, WAY }

var step: Step = Step.PLACE
var plate: KitAction          ## The one main action, if this step has one.
var zone := ""
var guide: Guide
var decks_line := ""          ## "3 decks down from here, …", worked out by the chart.
var _root_step: Step = Step.PLACE  ## The step the chart opened on. Esc closes from there.
var _came_from: String = ""   ## The name of the item that led to this step.
var _came_outside: Control    ## The item itself, if it stands above the drawing.
var _head := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _more := Control.new()    ## Shows that the text goes on below.
var _foot := VBoxContainer.new()


func _init() -> void:
	add_theme_constant_override("separation", 0)
	_head.add_theme_constant_override("separation", 6)
	_body.add_theme_constant_override("separation", 8)
	_foot.add_theme_constant_override("separation", 0)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.add_child(_body)
	add_child(_head)
	add_child(_gap(16))
	add_child(_scroll)
	_more.custom_minimum_size.y = 20
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.draw.connect(_draw_more)
	add_child(_more)
	add_child(_foot)
	var bar := _scroll.get_v_scroll_bar()
	bar.changed.connect(_more.queue_redraw)
	bar.value_changed.connect(func(_at: float) -> void: _more.queue_redraw())


func open_on(first: Step) -> void:
	_root_step = first
	_came_from = ""
	show_step(first)


func show_step(to: Step) -> void:
	step = to
	refresh()
	_scroll.scroll_vertical = 0
	KitMotion.arrive(self)
	step_changed.emit()


## Another place has been chosen on the drawing.
func show_place(id: String) -> void:
	zone = id
	_root_step = Step.PLACE
	if step != Step.PLACE:
		show_step(Step.PLACE)
	else:
		refresh()


## False if there is nowhere to go back to on this sheet.
func step_back() -> bool:
	if step == _root_step:
		return false
	var from := _came_from
	var outside := _came_outside
	show_step(_root_step)
	KitSound.paper()
	if outside != null:
		outside.grab_focus()
		return true
	first().grab_focus()
	for item in PanelFocus.controls_in(_foot):
		if item.name == from:
			item.grab_focus()
	return true


func first() -> Control:
	return plate if plate != null else PanelFocus.first_in(self)


func refresh() -> void:
	plate = null
	for box: Control in [_head, _body, _foot]:
		for old in box.get_children():
			box.remove_child(old)
			old.queue_free()
	match step:
		Step.PLACE:
			_fill_place()
		Step.STORIES:
			_fill_stories()
		Step.WAYS:
			_fill_ways()
		Step.WALKS:
			_fill_walks()
		Step.WAY:
			_fill_way()
	_join_up()


# --- The steps ---

func _fill_place() -> void:
	var place := FactDatabase.get_location(zone)
	var here := zone == GameState.current_zone_id
	_heading(str(place.get("deck", "")), str(place.get("name", zone)))
	_body.add_child(ChartText.new(str(place.get("nearest_landmark", ""))))
	_body.add_child(ChartText.new(decks_line, KitType.READING, "quiet"))
	_plate("Travel Here", func() -> void: travel_asked.emit(zone))
	if not here:
		_item("Guide me", func() -> void: guide_asked.emit("place", zone))
	var counts := GameState.get_zone_discovery_counts(zone)
	if counts.y > 0:
		_item("Stories", _go_to.bind(Step.STORIES), "%d of %d found" % [counts.x, counts.y])
	var ways: Array = place.get("connections", [])
	if not ways.is_empty():
		_item("Ways in", _go_to.bind(Step.WAYS), str(ways.size()))


## Each story is an item. Choosing one asks the way to its marker.
func _fill_stories() -> void:
	_heading(str(FactDatabase.get_location(zone).get("name", zone)), "Stories")
	_body.add_child(ChartText.new("Choose a story to be guided to it.", KitType.READING, "quiet"))
	for found: bool in [false, true]:
		var facts := FactDatabase.get_facts_by_zone(zone).filter(func(f: Dictionary) -> bool: return GameState.is_fact_discovered(str(f["id"])) == found)
		if facts.is_empty():
			continue
		_body.add_child(_gap(6))
		_body.add_child(ChartText.new("Found" if found else "Not found yet", KitType.LABEL, "brass"))
		for fact: Dictionary in facts:
			_long_item(_body, Guide.story_name(str(fact["id"])), func() -> void: guide_asked.emit("story", str(fact["id"])))
	_back_item()


func _fill_ways() -> void:
	var place := FactDatabase.get_location(zone)
	_heading(str(place.get("name", zone)), "Ways in")
	_body.add_child(ChartText.new(str(place.get("description", "")), KitType.READING, "quiet"))
	for way: String in place.get("connections", []):
		_body.add_child(_gap(4))
		_body.add_child(ChartText.new(way.replace(" ↔ ", " to ")))
	_back_item()


func _fill_walks() -> void:
	_heading("On board", "Guided walks")
	for id: String in FactDatabase.routes_by_id:
		var route := FactDatabase.get_route(id)
		var total: int = route["stops"].size()
		var found := Guide.found_on(id)
		var title: String = route["title"]
		if id == GameState.active_route_id:
			_long_item(_body, "Leave “%s”" % title, func() -> void: leave_walk_asked.emit())
		elif found == total:
			_body.add_child(ChartText.new(title, KitType.ITEM, "quiet"))
		else:
			_long_item(_body, title if found == 0 else "Carry on with “%s”" % title, func() -> void: walk_asked.emit(id))
		var far := "%d stories" % total if found == 0 else "Complete" if found == total else "%d of %d stories found" % [found, total]
		_body.add_child(ChartText.new(far, KitType.LABEL, "brass"))
		_body.add_child(ChartText.new(str(route["description"]), KitType.READING, "quiet"))
		_body.add_child(_gap(10))
	_pointer_item()
	_back_item()


## The whole way in words, from where the visitor stands.
func _fill_way() -> void:
	guide.refresh()
	var to := guide.goal()
	if to.is_empty():
		return
	var on_walk := guide.chosen_kind == ""
	var over := "The way to"
	if on_walk:
		var route := FactDatabase.get_route(GameState.active_route_id)
		over = "%s, stop %d of %d" % [route["title"], GameState.active_route_stop + 1, route["stops"].size()]
	_heading(over, str(FactDatabase.get_location(to["zone"]).get("name", to["zone"])))
	if to["kind"] == "story":
		_body.add_child(ChartText.new(guide.goal_name(), KitType.READING, "brass"))
	var steps := guide.steps(true)
	for i in steps.size():
		_body.add_child(ChartText.new("%d.  %s" % [i + 1, steps[i]]))
	_plate("Walk There", func() -> void: close_asked.emit())
	if to["zone"] != GameState.current_zone_id:
		_item("Travel There", func() -> void: travel_asked.emit(to["zone"]))
	if not on_walk:
		_item("Stop Guiding", func() -> void: stop_asked.emit())


# --- Pieces ---

func _go_to(to: Step) -> void:
	var from := get_viewport().gui_get_focus_owner()
	_came_from = str(from.name) if from != null else ""
	_came_outside = from if from != null and not is_ancestor_of(from) else null
	if to == Step.WALKS or to == Step.WAY:
		_root_step = Step.PLACE
	show_step(to)
	KitSound.paper()
	first().grab_focus()


func _heading(over: String, title: String) -> void:
	_head.add_child(ChartText.new(over, KitType.LABEL, "brass"))
	_head.add_child(ChartText.new(title, KitType.HEADING))


func _plate(words: String, action: Callable) -> void:
	plate = KitAction.new(words)
	plate.pressed.connect(action)
	_foot.add_child(plate)
	_foot.add_child(_gap(10))


func _item(words: String, action: Callable, note := "") -> KitItem:
	var item := KitItem.new(words)
	item.name = words.validate_node_name()
	item.note = note
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.pressed.connect(action)
	_foot.add_child(item)
	return item


## An item whose words may need more than one line.
func _long_item(box: Control, words: String, action: Callable) -> KitItem:
	var item := KitItem.new(words)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.pressed.connect(action)
	box.add_child(item)
	return item


func _pointer_item() -> void:
	var on := func() -> bool: return bool(GameState.get_setting("guide_pointer", true))
	var item := _item("Pointer while walking", KitSound.tick, "On" if on.call() else "Off")
	item.pressed.connect(func() -> void:
		GameState.set_setting("guide_pointer", not on.call())
		item.note = "On" if on.call() else "Off")


func _back_item() -> void:
	_item("Back", func() -> void:
		if not step_back():
			close_asked.emit())


func _gap(high: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = high
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## Up and down go through the items in order. Text longer than the sheet moves with them, and
## goes on moving at the ends of the list.
func _join_up() -> void:
	var items := PanelFocus.controls_in(self)
	for i in items.size():
		var item := items[i]
		item.focus_neighbor_bottom = item.get_path_to(items[mini(i + 1, items.size() - 1)])
		if i > 0:
			item.focus_neighbor_top = item.get_path_to(items[i - 1])
		item.focus_neighbor_right = NodePath(".")
		item.gui_input.connect(_scroll_text.bind(item))


func _draw_more() -> void:
	if _scroll.scroll_vertical + _scroll.size.y >= _body.size.y - 1.0:
		return
	# The last line sinks into the paper, so that it does not look cut.
	var wide := _more.size.x
	var clear := Color(ChartDrawing.PAPER, 0.0)
	_more.draw_polygon(PackedVector2Array([Vector2(-2, -46), Vector2(wide + 2, -46), Vector2(wide + 2, 0), Vector2(-2, 0)]),
		PackedColorArray([clear, clear, ChartDrawing.PAPER, ChartDrawing.PAPER]))
	var ink := Kit.color(self, "brass")
	Kit.hairline(_more, 0.0, _more.size.x, 1.0, Color(ink, 0.6))
	var at := Vector2(_more.size.x / 2.0, 11.0)
	_more.draw_colored_polygon(PackedVector2Array([at + Vector2(-8, -4), at + Vector2(8, -4), at + Vector2(0, 5)]), ink)


func _scroll_text(event: InputEvent, item: Control) -> void:
	if _body.is_ancestor_of(item):
		return
	var way := int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
	var has_items := not PanelFocus.controls_in(_body).is_empty()
	if way == 0 or has_items or _body.size.y <= _scroll.size.y + 1.0:
		return
	var was := _scroll.scroll_vertical
	_scroll.scroll_vertical += way * 80
	if _scroll.scroll_vertical != was:
		item.accept_event()
