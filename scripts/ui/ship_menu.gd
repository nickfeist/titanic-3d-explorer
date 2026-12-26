class_name ShipMenu
extends PanelContainer

## The ship's menu, opened by Esc while walking. Left: where to go next. Right: the place, the
## date and the time. main.gd opens the chart, the Log and Settings over it, and comes back here.

signal closed()
signal chart_requested()
signal log_requested()
signal settings_requested()
signal walk_requested(route_id: String)
signal save_requested(slot: int)  ## Answer with show_saved().
signal load_requested(slot: int)
signal safe_spot_requested()
signal title_requested()
signal quit_requested()

const LEFT_WIDTH := 700.0
const RIGHT_WIDTH := 930.0

var _page := KitPage.new()
var _menu := KitMenu.new()
var _walks := VBoxContainer.new()
var _list := WalkList.new()
var _games := VBoxContainer.new()  ## Saves or loads, as `_step` says.
var _games_heading := KitText.new("", KitType.HEADING)
var _saves := SaveList.new()
var _step := ""              ## "walks", "save", "load", or "" for the menu itself.
var _hint := KitText.new("", KitType.READING, "quiet")
var _place := KitText.new("", KitType.DISPLAY)
var _date := KitText.new("", KitType.STRAP, "brass")
var _found := KitText.new("", KitType.READING, "quiet")
var _items: Dictionary = {}  ## Name -> KitItem.
var _last: Control           ## Where the keyboard was when another page opened.


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(_page)
	_page.back_requested.connect(func() -> void:
		if not step_back():
			close())
	_page.chosen.connect(_explain)
	var columns := HBoxContainer.new()
	_page.content.add_child(columns)
	columns.add_child(_build_menu())
	var between := Control.new()
	between.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(between)
	columns.add_child(_build_place())
	GameState.settings_changed.connect(_fit)
	_fit()


func _build_menu() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = LEFT_WIDTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	column.add_child(_menu)
	_items["resume"] = _menu.add("Resume", "Go back to where you were standing.", close)
	_items["chart"] = _menu.add("Chart", "See the whole ship, travel, or ask the way.", _go.bind(chart_requested))
	_items["log"] = _menu.add("Captain’s Log", "Read again the stories you have found.", _go.bind(log_requested))
	_items["walks"] = _menu.add("Guided walks", "Follow a story from place to place.", _show_walks)
	_items["save"] = _menu.add("Save game", "Keep this moment, to come back to later.", _show_games.bind("save"))
	_items["load"] = _menu.add("Load game", "Go back to a game you saved.", _show_games.bind("load"))
	_items["settings"] = _menu.add("Settings", "Looking, sound, reading and picture.", _go.bind(settings_requested))
	_items["safe"] = _menu.add("Return to safe spot", "If you are stuck, go back to the last place you arrived at.", func() -> void:
		close()
		safe_spot_requested.emit())
	_items["title"] = _menu.add("Title screen", "Leave the deck for now. Your progress is saved.", _go.bind(title_requested))
	_items["quit"] = _menu.add("Quit", "Leave the ship. Your progress is saved.", func() -> void: quit_requested.emit())

	_walks.add_theme_constant_override("separation", 0)
	_walks.add_child(KitText.new("Guided walks", KitType.HEADING))
	_walks.add_child(_space(30))
	_walks.add_child(_list)
	_list.chosen.connect(func(id: String) -> void:
		close()
		walk_requested.emit(id))
	_walks.add_child(_space(30))
	var end := KitMenu.new()
	end.add("Back", "Return to the ship’s menu.", step_back)
	_walks.add_child(end)
	column.add_child(_walks)

	_games.add_theme_constant_override("separation", 0)
	_games.add_child(_games_heading)
	_games.add_child(_space(30))
	_games.add_child(_saves)
	_saves.chosen.connect(_on_slot_chosen)
	_games.add_child(_space(30))
	var last := KitMenu.new()
	last.add("Back", "Return to the ship’s menu.", step_back)
	_games.add_child(last)
	column.add_child(_games)
	column.add_child(_space(22))
	column.add_child(_hint)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return column


func _build_place() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = RIGHT_WIDTH
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 0)
	_place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place.custom_minimum_size.x = RIGHT_WIDTH
	_place.add_theme_constant_override("line_spacing", -14)
	column.add_child(_place)
	column.add_child(_space(18))
	column.add_child(KitRule.new())
	column.add_child(_space(20))
	column.add_child(_date)
	column.add_child(_space(12))
	column.add_child(_found)
	return column


func _space(high: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = high
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _explain(item: Control) -> void:
	var words: Variant = item.get("hint")
	if words is String and words != _hint.text:
		_hint.text = words
		KitMotion.arrive(_hint)


## `settled`: comes back from another page, to the item that opened it.
func open(settled: bool = false) -> void:
	if not settled:
		_last = null
		_show_step("")
	var place := FactDatabase.get_location(GameState.current_zone_id)
	_place.text = str(place.get("name", "RMS Titanic"))
	_date.text = "14 April 1912, %s" % ("night" if GameState.is_night else "late afternoon")
	var here := GameState.get_zone_discovery_counts(GameState.current_zone_id)
	var all := "%d of %d stories in the Log" % [GameState.get_discovery_count(), FactDatabase.get_all_facts().size()]
	_found.text = all if here.y == 0 else "%d of %d stories found here. %s." % [here.x, here.y, all]
	visible = true
	_page.footer.show_hints([[["ui_up", "ui_down"], "Choose"], [["ui_accept"], "Select"], [["pause_cancel"], "Back"]])
	_page.open(_last if _last != null else _items["resume"], settled)


func close() -> void:
	if not visible:
		return
	_page.close()
	visible = false
	closed.emit()


## Hides behind the page that opens now. main.gd calls open(true) when that one closes.
func step_aside() -> void:
	_page.leave()
	visible = false


## Out of the guided walks or the saved games. False if the menu itself is showing.
func step_back() -> bool:
	if _page.step_back():
		return true
	if _step == "":
		return false
	var from := _items[_step] as Control
	_show_step("")
	KitSound.paper()
	from.grab_focus()
	return true


func _show_walks() -> void:
	var first := _list.refresh()
	_show_step("walks")
	KitSound.paper()
	first.grab_focus()


func _show_games(step: String) -> void:
	_games_heading.text = "Save game" if step == "save" else "Load game"
	var first := _saves.refresh(step == "save")
	_show_step(step)
	KitSound.paper()
	first.grab_focus()


func _on_slot_chosen(slot: int) -> void:
	if _step == "load":
		_page.ask("Load this game?", "You will leave this moment. To keep it, save it first.", "Load game", "Cancel", func() -> void: load_requested.emit(slot))
	elif GameState.is_slot_used(slot):
		_page.ask("Save over this game?", "The game saved here before will be lost.", "Save game", "Cancel", func() -> void: save_requested.emit(slot))
	else:
		save_requested.emit(slot)


func show_saved(slot: int, ok: bool) -> void:
	_saves.refresh(true)
	var item := _saves.get_child(slot - 1) as KitItem
	item.hint = "Your game is saved." if ok else "The game could not be saved. Is the disk full?"
	item.grab_focus()
	_explain(item)


func _show_step(step: String) -> void:
	_step = step
	_menu.visible = step == ""
	_walks.visible = step == "walks"
	_games.visible = step in ["save", "load"]
	_fit()
	KitMotion.arrive(_menu if step == "" else _walks if step == "walks" else _games)


## Keeps the lines under the menu inside its column, and room for all of them, so that the
## menu never moves when they change.
func _fit() -> void:
	# A long name in large text climbs into the window of light, so the window makes room.
	var large := Kit.text_scale() > 1.0
	_page.set_window(Vector2(0.76, 0.05 if large else 0.12), Vector2(0.50, 0.36 if large else 0.50))
	var lines := 1 if _step == "" else 4 if large else 3
	_hint.custom_minimum_size = Vector2(minf(KitType.measure(), LEFT_WIDTH), lines * (KitType.height(KitType.READING) + 6.0))


func _go(to: Signal) -> void:
	_last = get_viewport().gui_get_focus_owner()
	to.emit()
