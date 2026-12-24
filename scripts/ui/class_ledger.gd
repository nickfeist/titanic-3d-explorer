extends Control

## The three classes side by side, as a printed table, one topic at a time. The dossier and the
## Log each own one, and hide their page while it shows.
## Keys: Left and Right turn to another topic. Up, Down, Page Up and Page Down read on. Esc
## goes back.

signal closed()

const FIRST := 372.0  ## The column of the row titles. The classes share the rest.
const PAD := 22

var _topic: Dictionary = {}
var _page := FolioSheet.new()
var _panel: Control          ## The printed part of the sheet.
var _tabs: KitTabs
var _close_btn := KitItem.new("Back")
var _intro := FolioText.new()
var _heads: Array[Label] = []
var _table := FolioScroll.new()
var _scroll: ScrollContainer = _table.scroll
var _rows: VBoxContainer = _table.column


func _ready() -> void:
	top_level = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	add_child(_page)
	_page.back_requested.connect(close)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	FolioSheet.fill(_page, column)
	_panel = column
	var top := HBoxContainer.new()
	column.add_child(top)
	var title := KitText.new("The three classes compared", KitType.HEADING)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_close_btn.pressed.connect(close)
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_close_btn)

	_tabs = KitTabs.new(ClassComparison.topics().map(func(t: Dictionary) -> String: return t["title"]))
	_tabs.hint = ""
	_tabs.changed.connect(func(at: int) -> void: show_topic(ClassComparison.topics()[at]["id"]))
	column.add_child(_tabs)
	column.add_child(FolioSheet.gap(14))
	column.add_child(_intro)
	column.add_child(FolioSheet.gap(14))
	column.add_child(KitRule.new())

	# The names of the classes stay in place while the rows scroll.
	var heads := _columns(column)
	_cell(heads, 0)
	for class_id: String in ClassComparison.CLASSES:
		var head := FolioText.new(str(ClassComparison.CLASSES[class_id]), KitType.LABEL, "brass")
		_cell(heads, 1).add_child(head)
		_heads.append(head)
	column.add_child(_table)
	_rows.add_theme_constant_override("separation", 0)
	FolioSheet.close_ring(_page.content)


func open(topic_id: String) -> void:
	visible = true
	show_topic(topic_id)
	_page.footer.show_hints([[["ui_left", "ui_right"], "Turn"], [["ui_up", "ui_down"], "Read on"], [["pause_cancel"], "Back"]])
	_page.open(_tabs, true)


func close() -> void:
	if not visible:
		return
	_page.leave()
	visible = false
	closed.emit()


func show_topic(topic_id: String) -> void:
	var topics := ClassComparison.topics()
	var at := maxi(0, topics.find_custom(func(t: Dictionary) -> bool: return t["id"] == topic_id))
	_topic = topics[at]
	_tabs.current = at
	_tabs.queue_redraw()
	_intro.text = FolioDates.written(str(_topic["intro"]))
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for row: Dictionary in _topic["rows"]:
		_add_row(row)
	_add_sources()
	_table.to_top()
	KitMotion.arrive(_table)


func _add_row(row: Dictionary) -> void:
	var line := _columns(_rows)
	line.draw.connect(func() -> void: Kit.hairline(line, 0, line.size.x, 0, Color(Kit.ON_PAPER["text"], 0.42)))
	var name_ := _cell(line, 0)
	name_.add_child(FolioText.new(FolioDates.written(str(row["title"])), KitType.ITEM))
	name_.add_child(FolioText.new(FolioDates.written(str(row["basis"])), KitType.READING, "quiet", true))
	for class_id: String in ClassComparison.CLASSES:
		var entry: Dictionary = row["entries"][class_id]
		var found: bool = entry["status"] == "found"
		var cell := _cell(line, 1)
		cell.add_child(FolioText.new(FolioDates.written(ClassComparison.value_of(entry)).replace(" • ", "\u00a0•\u00a0"), KitType.ITEM, "text" if found else "quiet"))
		if int(entry.get("aboard", 0)) > 0:
			cell.add_child(_share(float(entry["saved"]) / float(entry["aboard"])))
		cell.add_child(FolioText.new(FolioDates.written(str(entry["detail"])), KitType.READING, "text" if found else "quiet"))
		var numbers: Array = entry["source_ids"].map(func(id: Variant) -> String: return str(ClassComparison.source_ids(_topic).find(str(id)) + 1))
		cell.add_child(FolioText.new("%s: %s" % ["Source" if found and numbers.size() == 1 else "Sources" if found else "Looked in", ", ".join(numbers)], KitType.READING, "quiet", true))


## An engraved bar: how large a part of the whole.
func _share(part: float) -> Control:
	var bar := Control.new()
	bar.custom_minimum_size.y = 20
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(func() -> void:
		var ink: Color = Kit.ON_PAPER["brass"]
		bar.draw_rect(Rect2(0, 5, bar.size.x * part, 9), Color(ink, 0.85))
		bar.draw_rect(Rect2(1, 5, bar.size.x - 2.0, 9), Color(Kit.ON_PAPER["text"], 0.5), false, 1.6))
	return bar


func _add_sources() -> void:
	_rows.add_child(KitRule.new())
	_rows.add_child(FolioSheet.gap(16))
	_rows.add_child(FolioText.new("Sources", KitType.LABEL, "brass"))
	_rows.add_child(FolioSheet.gap(6))
	var lines: Array[String] = []
	var ids := ClassComparison.source_ids(_topic)
	for i in ids.size():
		var source := ClassComparison.source(ids[i])
		var year := "" if source.get("year") == null else " (%d)" % int(source["year"])
		lines.append("%d. %s, %s%s — %s" % [i + 1, FolioDates.written(str(source.get("title", ids[i]))), source.get("author", ""), year, FolioDates.written(str(source.get("reference", "")))])
	_rows.add_child(FolioText.new("\n".join(lines), KitType.READING, "quiet", true))


func _columns(parent: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	return box


## A cell of the table with a hairline at its left, but for the first.
func _cell(line: Control, which: int) -> VBoxContainer:
	var room := MarginContainer.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.custom_minimum_size.x = FIRST if which == 0 else (FolioSheet.WIDE - FIRST) / 3.0
	room.add_theme_constant_override("margin_left", 0 if which == 0 else PAD)
	room.add_theme_constant_override("margin_right", PAD)
	room.add_theme_constant_override("margin_top", 12)
	room.add_theme_constant_override("margin_bottom", 14)
	if which > 0:
		room.draw.connect(func() -> void: room.draw_line(Vector2(0, 0), Vector2(0, room.size.y), Color(Kit.ON_PAPER["text"], 0.30), 1.2, true))
	line.add_child(room)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 4)
	room.add_child(words)
	return words


func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if event.is_action("pause_cancel"):
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			close()
	elif _table.read_on(event):
		get_viewport().set_input_as_handled()
