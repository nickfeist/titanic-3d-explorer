extends Control

## The three classes side by side, one topic at a time. It covers the screen above the dossier,
## which owns it, as it owns the photograph viewer.
## Keys: Left and Right move along the topics and Enter opens one. Up, Down, Page Up and
## Page Down scroll. Esc goes back.

signal closed()

const LINE_STEP := 90.0

var _topic: Dictionary = {}
var _panel: PanelContainer
var _title: Label
var _intro: Label
var _close_btn: Button
var _topic_buttons: Dictionary = {}
var _heads: Array[Label] = []
var _scroll: ScrollContainer
var _rows: VBoxContainer


func _ready() -> void:
	top_level = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.025, 0.045, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -740
	_panel.offset_right = 740
	_panel.offset_top = -490
	_panel.offset_bottom = 490
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	_title = _label(top, EdwardianTheme.COL_BRASS)
	_title.text = "THE THREE CLASSES COMPARED"
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_close_btn = Button.new()
	_close_btn.text = "Back to the story [Esc]"
	EdwardianTheme.style_button(_close_btn, false)
	_close_btn.pressed.connect(close)
	top.add_child(_close_btn)

	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 10)
	tabs.add_theme_constant_override("v_separation", 8)
	column.add_child(tabs)
	var last: Button = _close_btn
	for topic: Dictionary in ClassComparison.topics():
		var button := Button.new()
		button.pressed.connect(func() -> void:
			AudioManager.play_ui("ui_click")
			show_topic(topic["id"])
		)
		tabs.add_child(button)
		_topic_buttons[topic["id"]] = button
		last = button
	# Tab stays inside the ledger.
	last.focus_next = last.get_path_to(_close_btn)
	_close_btn.focus_previous = _close_btn.get_path_to(last)

	_intro = _label(column, EdwardianTheme.COL_PARCHMENT)

	# The names of the classes stay in place while the rows scroll. The bar is always shown,
	# so that they keep the width of the columns below.
	var frame := MarginContainer.new()
	column.add_child(frame)
	var heads := _columns(frame)
	for class_id: String in ClassComparison.CLASSES:
		var head := _label(heads, EdwardianTheme.COL_BRASS)
		head.text = str(ClassComparison.CLASSES[class_id]).to_upper()
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_heads.append(head)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	column.add_child(_scroll)
	frame.add_theme_constant_override("margin_right", int(_scroll.get_v_scroll_bar().get_combined_minimum_size().x))
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 10)
	_scroll.add_child(_rows)

	GameState.settings_changed.connect(func() -> void:
		if visible:
			show_topic(_topic["id"])
	)


func open(topic_id: String) -> void:
	visible = true
	show_topic(topic_id)
	(_topic_buttons[_topic["id"]] as Button).grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func show_topic(topic_id: String) -> void:
	var topics := ClassComparison.topics()
	_topic = topics[maxi(0, topics.find_custom(func(t: Dictionary) -> bool: return t["id"] == topic_id))]
	for topic: Dictionary in topics:
		var button: Button = _topic_buttons[topic["id"]]
		var chosen: bool = topic["id"] == _topic["id"]
		# A mark as well as a colour shows which one is open.
		button.text = ("▶ " if chosen else "") + str(topic["title"])
		EdwardianTheme.style_button(button, chosen)
		_font(button, 17)
	_font(_title, 26)
	_font(_close_btn, 16)
	_intro.text = str(_topic["intro"])
	_font(_intro, 18)
	for head in _heads:
		_font(head, 20)

	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for row: Dictionary in _topic["rows"]:
		_add_row(row)
	_add_sources()
	_scroll.scroll_vertical = 0


func _add_row(row: Dictionary) -> void:
	var title := _label(_rows, EdwardianTheme.COL_PARCHMENT)
	title.text = str(row["title"])
	_font(title, 22)
	var basis := _label(_rows, EdwardianTheme.COL_MUTED)
	basis.text = str(row["basis"])
	_font(basis, 15)
	var cells := _columns(_rows)
	for class_id: String in ClassComparison.CLASSES:
		var entry: Dictionary = row["entries"][class_id]
		var found: bool = entry["status"] == "found"
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style := EdwardianTheme.make_panel_style(Color(0.10, 0.16, 0.26, 0.95) if found else Color(0.05, 0.07, 0.11, 0.9),
			EdwardianTheme.COL_BRASS if found else EdwardianTheme.COL_BRASS_DIM, 6, 1, 14)
		style.shadow_size = 0
		card.add_theme_stylebox_override("panel", style)
		cells.add_child(card)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 4)
		card.add_child(text)
		var value := _label(text, Color(0.95, 0.84, 0.56) if found else EdwardianTheme.COL_MUTED)
		value.text = ClassComparison.value_of(entry)
		_font(value, 21)
		var detail := _label(text, EdwardianTheme.COL_PARCHMENT if found else EdwardianTheme.COL_MUTED)
		detail.text = str(entry["detail"])
		_font(detail, 17)
		var numbers: Array = entry["source_ids"].map(func(id: Variant) -> String: return str(ClassComparison.source_ids(_topic).find(str(id)) + 1))
		var note := _label(text, EdwardianTheme.COL_MUTED)
		note.text = "%s: %s" % ["Source" if found and numbers.size() == 1 else "Sources" if found else "Looked in", ", ".join(numbers)]
		_font(note, 14)
	_rows.add_child(HSeparator.new())


func _add_sources() -> void:
	var lines: Array[String] = ["Sources:"]
	var ids := ClassComparison.source_ids(_topic)
	for i in ids.size():
		var source := ClassComparison.source(ids[i])
		var year := "" if source.get("year") == null else " (%d)" % int(source["year"])
		lines.append("%d. %s, %s%s — %s" % [i + 1, source.get("title", ids[i]), source.get("author", ""), year, source.get("reference", "")])
	var label := _label(_rows, Color(0.68, 0.74, 0.82))
	label.text = "\n".join(lines)
	_font(label, 14)


func _columns(parent: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	parent.add_child(box)
	return box


func _label(parent: Control, colour: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _font(control: Control, size_at_100: int) -> void:
	control.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(size_at_100))


func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if event.is_action("pause_cancel"):
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			close()
		return
	if not (event is InputEventKey):
		return
	var by := 0.0
	match (event as InputEventKey).keycode:
		KEY_DOWN:
			by = LINE_STEP
		KEY_UP:
			by = -LINE_STEP
		KEY_PAGEDOWN:
			by = _scroll.size.y * 0.8
		KEY_PAGEUP:
			by = -_scroll.size.y * 0.8
		_:
			return
	_scroll.scroll_vertical += int(by)
	get_viewport().set_input_as_handled()
