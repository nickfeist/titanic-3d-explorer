extends PanelContainer

## The Captain's Log (J): an album of the ship's stories, place by place. A story that has been
## found is a mounted photograph. One that has not is a set of empty photo corners with its
## question. Left: the index of places, with how many are found in each. Above: the subject.
## Both choices work together. Page Up and Page Down turn the album.

signal closed()
signal open_fact_requested(fact_id: String)
signal locate_zone_requested(zone_id: String)
signal guide_requested(fact_id: String)

const ClassLedger := preload("res://scripts/ui/class_ledger.gd")
## Every category a story may have, in display order. tests/m3/log_and_classes.gd fails for
## any other.
const CATEGORIES := ["command", "safety", "communication", "design", "daily life", "engineering"]
const ALL := "all"
const INDEX := 356.0
const BETWEEN := 38.0
const ACROSS := FolioSheet.WIDE - INDEX - BETWEEN
const GAP := 40.0
const THUMBS := "res://assets/ui/album/%s.jpg"  ## Made by tools/ui/build_album.gd.

var _page := FolioSheet.new()
var _pictures := FolioPictures.new()
var _summary_label := FolioText.new("", KitType.READING, "quiet")
var _subject: KitChoice
var _index := FolioScroll.new()
var _classes := FolioLink.new("Compare the classes", KitType.READING)
var _album := FolioScroll.new()
var _scroll: ScrollContainer = _album.scroll
var _list_vb: VBoxContainer = _album.column
var _ledger: ClassLedger
var _zone_filter: String = ALL
var _category_filter: String = ALL
var _zone_buttons: Dictionary = {}  ## Place -> its line of the index.
var _cards: Array[FolioCard] = []
var _last_id := ""      ## The card that had the keyboard last.
var _beneath := false   ## The ship's menu waits under the page.
var _scale := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(_pictures)
	add_child(_page)
	_page.back_requested.connect(close_log)
	_page.chosen.connect(func(_to: Control) -> void: _show_hints())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	FolioSheet.fill(_page, column)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 40)
	column.add_child(top)
	var title := KitText.new("Captain’s Log", KitType.DISPLAY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_summary_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_summary_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_summary_label)
	_subject = KitChoice.new([[ALL, "Every subject"]] + CATEGORIES.map(func(c: String) -> Array: return [c, c.capitalize() if c != "daily life" else "Daily life"]))
	_subject.changed.connect(func(value: Variant) -> void: choose_category(str(value)))
	top.add_child(_subject)
	column.add_child(KitRule.new())
	column.add_child(FolioSheet.gap(20))

	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", int(BETWEEN))
	column.add_child(spread)
	_index.custom_minimum_size.x = INDEX
	_index.size_flags_horizontal = Control.SIZE_FILL
	_index.column.add_theme_constant_override("separation", 0)
	# Room at the left for the mark of the open line, inside what the list may draw on.
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 28)
	indent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	indent.add_child(lines)
	_index.column.add_child(indent)
	spread.add_child(_index)
	spread.add_child(_album)
	_list_vb.add_theme_constant_override("separation", 44)

	var zones: Array[String] = [ALL]
	for loc in FactDatabase.get_all_locations():
		if not FactDatabase.get_facts_by_zone(str(loc.get("id", ""))).is_empty():
			zones.append(str(loc["id"]))
	for id in zones:
		var line := FolioLink.new("Every place" if id == ALL else FolioDates.written(str(FactDatabase.get_location(id).get("map_label", id))), KitType.READING)
		line.pressed.connect(choose_place.bind(id))
		lines.add_child(line)
		_zone_buttons[id] = line
	_classes.pressed.connect(func() -> void:
		_page.visible = false
		_ledger.open(ClassComparison.topics()[0]["id"]))
	lines.add_child(FolioSheet.gap(8))
	lines.add_child(_classes)

	_ledger = ClassLedger.new()
	add_child(_ledger)
	_ledger.closed.connect(func() -> void:
		_page.visible = true
		_classes.grab_focus())
	GameState.settings_changed.connect(func() -> void:
		if visible and _scale != Kit.text_scale():
			_populate_entries())


## `beneath`: the ship's menu is under the page and comes back when it closes.
func open_log(beneath: bool = false) -> void:
	_beneath = beneath
	visible = true
	_populate_entries()
	_page.turn_to(first_control(), beneath)


func close_log() -> void:
	if not visible:
		return
	_ledger.close()
	if _beneath:
		_page.leave()
	else:
		_page.close()
	visible = false
	_empty_album()
	closed.emit()


## The card the visitor was at, or the first story to read, or the first question.
func first_control() -> Control:
	for wanted: Callable in [func(c: FolioCard) -> bool: return c.fact_id == _last_id and c.found, func(c: FolioCard) -> bool: return c.found, func(_c: FolioCard) -> bool: return true]:
		var at := _cards.find_custom(wanted)
		if at >= 0:
			return _cards[at].mount
	return _zone_buttons[_zone_filter]


func choose_place(id: String) -> void:
	_zone_filter = id
	_turn_over()


func choose_category(id: String) -> void:
	_category_filter = id
	_subject.set_value(id)
	_turn_over()


func _turn_over() -> void:
	if not visible:
		return
	KitSound.paper()
	_populate_entries()
	KitMotion.arrive(_album)


func _matching(zone: String, category: String) -> Array[Dictionary]:
	return FactDatabase.get_all_facts().filter(func(f: Dictionary) -> bool:
		return (zone == ALL or str(f.get("zone", "")) == zone) and (category == ALL or str(f.get("category", "")) == category))


# --- The page ---

func _empty_album() -> void:
	_pictures.forget()
	_cards.clear()
	for old in _list_vb.get_children():
		_list_vb.remove_child(old)
		old.queue_free()


func _populate_entries() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var held := focused != null and _album.is_ancestor_of(focused)
	_scale = Kit.text_scale()
	_empty_album()
	_album.to_top()
	_subject.set_value(_category_filter)
	_summary_label.text = "%d of %d stories found" % [GameState.get_discovery_count(), FactDatabase.get_all_facts().size()]
	var high := maxf(40.0, KitType.height(KitType.READING) + 6.0)
	for id: String in _zone_buttons:
		var facts := _matching(id, ALL)
		var line: FolioLink = _zone_buttons[id]
		line.note = "%d of %d" % [facts.filter(func(f: Dictionary) -> bool: return GameState.is_fact_discovered(str(f["id"]))).size(), facts.size()]
		line.chosen = id == _zone_filter
	for line: FolioLink in _zone_buttons.values() + [_classes]:
		line.custom_minimum_size = Vector2(INDEX - 28.0, high)

	var shown := _matching(_zone_filter, _category_filter)
	if shown.is_empty():
		_list_vb.add_child(KitRule.new(true))
		var none := FolioText.new("No story here has this subject. Choose another subject, or every place, to see more.")
		_list_vb.add_child(none)
	var alone := _zone_filter != ALL
	var wide := floorf((ACROSS - GAP * 2.0) / 3.0)
	if alone and shown.size() < 3:
		wide = 560.0
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(GAP))
	flow.add_theme_constant_override("v_separation", 40)
	if not shown.is_empty():
		_list_vb.add_child(flow)
	for loc in FactDatabase.get_all_locations():
		var here := shown.filter(func(f: Dictionary) -> bool: return f["zone"] == loc["id"])
		if here.is_empty():
			continue
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 4)
		flow.add_child(section)
		var name_ := KitText.new(FolioDates.written(str(loc["name"])), KitType.HEADING if alone else KitType.ITEM)
		section.add_child(name_)
		section.add_child(KitRule.new())
		section.add_child(FolioSheet.gap(4))
		var grid := GridContainer.new()
		grid.columns = mini(here.size(), 3)
		grid.add_theme_constant_override("h_separation", int(GAP))
		grid.add_theme_constant_override("v_separation", 24)
		section.add_child(grid)
		for fact: Dictionary in here:
			grid.add_child(_make_card(fact, wide))
	var ring: Array = _zone_buttons.values() + [_classes]
	for line: Control in ring:
		line.focus_neighbor_left = NodePath(".")
	FolioSheet.close_ring(_page.content)
	if held:
		first_control().grab_focus()


func _make_card(fact: Dictionary, wide: float) -> FolioCard:
	var id := str(fact["id"])
	var zone := str(fact["zone"])
	var card := FolioCard.new(fact, GameState.is_fact_discovered(id), wide)
	_cards.append(card)
	var show_on_chart := func() -> void:
		close_log()
		locate_zone_requested.emit(zone)
	card.opened.connect(func() -> void:
		if card.found:
			close_log()
			open_fact_requested.emit(id)
		else:
			show_on_chart.call())
	card.chart_asked.connect(show_on_chart)
	card.guide_asked.connect(func() -> void:
		_beneath = false
		close_log()
		guide_requested.emit(id))
	for part: Control in [card.mount, card.chart, card.guide]:
		part.focus_entered.connect(func() -> void:
			_last_id = id
			_bring_into_view(card))
	if card.found:
		_pictures.want(THUMBS % id, card.show_picture)
	return card


## The whole card, with its caption. A new album has no places for its cards until it is laid out.
func _bring_into_view(card: FolioCard) -> void:
	for i in 3:
		if is_instance_valid(card) and card.is_visible_in_tree() and card.is_ancestor_of(get_viewport().gui_get_focus_owner()):
			# Clear of the edges, where the page fades. Measured on the album itself, because
			# the cards on screen only move when it is next laid out.
			var top := card.global_position.y - _album.column.global_position.y
			var least := top + card.size.y + 44.0 - _scroll.size.y
			var most := maxf(0.0, top - 38.0)
			_scroll.scroll_vertical = roundi(minf(maxf(_scroll.scroll_vertical, least), most))
			# The first row also shows the name of its place.
			if card.global_position.y - _list_vb.global_position.y < 170.0 * Kit.text_scale() and _album._goal < 0.0:
				_scroll.scroll_vertical = 0
		await get_tree().process_frame


# --- Keys ---

func _show_hints() -> void:
	var at := get_viewport().gui_get_focus_owner()
	var hints := [[["ui_left", "ui_right", "ui_up", "ui_down"], "Choose"]]
	if at is FolioCard.Mount:
		hints.append([["ui_accept"], "Read" if at.card.found else "Chart"])
		hints.append([["ui_focus_next"], "More"])
	elif at == _subject:
		hints = [[["ui_left", "ui_right"], "Subject"], [["ui_down"], "Album"]]
	else:
		hints.append([["ui_accept"], "Select"])
	_page.footer.show_hints(hints + [[["pause_cancel"], "Back"]])


func _input(event: InputEvent) -> void:
	if not visible or not _page.visible:
		return
	if _album.read_on(event, true):
		get_viewport().set_input_as_handled()
		return
	var at := get_viewport().gui_get_focus_owner()
	if at == null or not _page.is_ancestor_of(at):
		return
	for way: Array in [[&"ui_left", Vector2.LEFT], [&"ui_right", Vector2.RIGHT], [&"ui_up", Vector2.UP], [&"ui_down", Vector2.DOWN]]:
		if event.is_action_pressed(way[0], true) and _step(at, way[1]):
			get_viewport().set_input_as_handled()
			return


## Arrows go from card to card as they lie on the page, and from the edge to the index or the
## subject. True if the key is used up.
func _step(at: Control, way: Vector2) -> bool:
	var to: Control = null
	var lines: Array = _zone_buttons.values() + [_classes]
	if at == _subject:
		if way == Vector2.DOWN:
			to = first_control()
		elif way == Vector2.UP:
			return true
		else:
			return false
	elif at in lines:
		var i := lines.find(at)
		if way == Vector2.RIGHT:
			to = first_control()
		elif way != Vector2.LEFT:
			to = _subject if i + way.y < 0 else lines[mini(i + int(way.y), lines.size() - 1)]
	else:
		var card := _cards[_cards.find_custom(func(c: FolioCard) -> bool: return c.is_ancestor_of(at))]
		if at == card.chart and way == Vector2.RIGHT:
			to = card.guide
		elif at == card.guide and way == Vector2.LEFT:
			to = card.chart
		elif at != card.mount and way == Vector2.UP:
			to = card.mount
		else:
			var next := _card_beside(card, way)
			if next != null:
				to = next.mount
			elif way == Vector2.LEFT:
				to = _zone_buttons[_zone_filter]
			elif way == Vector2.UP:
				to = _subject
	if to != null:
		to.grab_focus()
	return true


func _card_beside(from: FolioCard, way: Vector2) -> FolioCard:
	var best: FolioCard = null
	var nearest := INF
	var here := from.mount.get_global_rect().get_center()
	for card in _cards:
		var away := card.mount.get_global_rect().get_center() - here
		var along := away.dot(way)
		var aside := absf(away.dot(way.orthogonal()))
		if along < 40.0 or way.y == 0.0 and aside > 40.0:
			continue
		var far := along * (4.0 if way.y != 0.0 else 1.0) + aside
		if far < nearest:
			nearest = far
			best = card
	return best
