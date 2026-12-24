extends PanelContainer

## Collectible Captain's Log (J): tracks unique discovered facts, zone progress,
## allows revisiting unlocked dossiers, and jumping to Locate on Map.
## Two filters work together: zone and category. Page Up and Page Down scroll the list.

signal closed()
signal open_fact_requested(fact_id: String)
signal locate_zone_requested(zone_id: String)

## Every category a story may have, in display order. tests/m3/log_and_classes.gd fails for
## any other.
const CATEGORIES := ["command", "safety", "communication", "design", "daily life", "engineering"]
const ALL := "all"

var _title_label: Label
var _summary_label: Label
var _close_btn: Button
var _zone_label: Label
var _category_label: Label
var _zone_bar: HFlowContainer
var _category_bar: HFlowContainer
var _scroll: ScrollContainer
var _list_vb: VBoxContainer
var _zone_filter: String = ALL
var _category_filter: String = ALL
## Zone or category -> its button.
var _zone_buttons: Dictionary = {}
var _category_buttons: Dictionary = {}


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -680
	offset_right = 680
	offset_top = -490
	offset_bottom = 490
	visible = false
	_build_ui()
	GameState.settings_changed.connect(func() -> void:
		if visible:
			_populate_entries()
	)


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hv)

	_title_label = Label.new()
	_title_label.text = "CAPTAIN'S LOG — HISTORICAL DISCOVERIES"
	_title_label.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	hv.add_child(_title_label)

	_summary_label = Label.new()
	_summary_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	hv.add_child(_summary_label)

	_close_btn = Button.new()
	_close_btn.text = "Close [Esc / J]"
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	EdwardianTheme.style_button(_close_btn, false)
	_close_btn.pressed.connect(close_log)
	hdr.add_child(_close_btn)

	_zone_label = _filter_label(vb, "Place, with records found")
	_zone_bar = _filter_bar(vb)
	_category_label = _filter_label(vb, "Category, with records in this place")
	_category_bar = _filter_bar(vb)

	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_list_vb = VBoxContainer.new()
	_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vb.add_theme_constant_override("separation", 12)
	scroll.add_child(_list_vb)


func _filter_label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
	parent.add_child(label)
	return label


func _filter_bar(parent: Control) -> HFlowContainer:
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	parent.add_child(bar)
	return bar


## The buttons stay while the panel is in use, so that the one with the keyboard keeps it.
func _build_filters() -> void:
	var zones: Array[String] = [ALL]
	for loc in FactDatabase.get_all_locations():
		if not FactDatabase.get_facts_by_zone(str(loc.get("id", ""))).is_empty():
			zones.append(str(loc["id"]))
	_fill_bar(_zone_bar, _zone_buttons, zones, func(id: String) -> void: _zone_filter = id)
	var categories: Array[String] = [ALL]
	categories.append_array(CATEGORIES)
	_fill_bar(_category_bar, _category_buttons, categories, func(id: String) -> void: _category_filter = id)


func _fill_bar(bar: HFlowContainer, buttons: Dictionary, ids: Array[String], choose: Callable) -> void:
	if buttons.keys() == ids:
		return
	for old in bar.get_children():
		bar.remove_child(old)
		old.queue_free()
	buttons.clear()
	for id in ids:
		var button := Button.new()
		button.pressed.connect(func() -> void:
			AudioManager.play_ui("ui_click")
			choose.call(id)
			_scroll.scroll_vertical = 0
			_populate_entries()
		)
		bar.add_child(button)
		buttons[id] = button


func _refresh_filters() -> void:
	for id: String in _zone_buttons:
		var facts := _matching(id, ALL)
		var found := facts.filter(func(f: Dictionary) -> bool: return GameState.is_fact_discovered(str(f["id"]))).size()
		var loc := FactDatabase.get_location(id)
		var label := "All Places" if id == ALL else str(loc.get("map_label", loc.get("name", id)))
		_style_filter(_zone_buttons[id], "%s: %d/%d" % [label, found, facts.size()], id == _zone_filter)
	for id: String in _category_buttons:
		var label := "All Categories" if id == ALL else id.capitalize()
		_style_filter(_category_buttons[id], "%s (%d)" % [label, _matching(_zone_filter, id).size()], id == _category_filter)


## A mark as well as a colour shows which filter is on.
func _style_filter(button: Button, text: String, chosen: bool) -> void:
	button.text = ("▶ " if chosen else "") + text
	EdwardianTheme.style_button(button, chosen)
	button.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box: StyleBox = button.get_theme_stylebox(state)
		box.content_margin_top = 5
		box.content_margin_bottom = 5


func _matching(zone: String, category: String) -> Array[Dictionary]:
	return FactDatabase.get_all_facts().filter(func(f: Dictionary) -> bool:
		return (zone == ALL or str(f.get("zone", "")) == zone) and (category == ALL or str(f.get("category", "")) == category))


func open_log() -> void:
	_populate_entries()
	visible = true


func close_log() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _populate_entries() -> void:
	for c in _list_vb.get_children():
		c.queue_free()
	_build_filters()
	_refresh_filters()
	for spec: Array in [[_title_label, 26], [_summary_label, 18], [_close_btn, 16], [_zone_label, 14], [_category_label, 14]]:
		spec[0].add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(spec[1]))

	var shown := _matching(_zone_filter, _category_filter)
	_summary_label.text = "Discovered %d of %d records across the ship. Showing %d." % [
		GameState.get_discovery_count(),
		FactDatabase.get_all_facts().size(),
		shown.size()
	]
	if shown.is_empty():
		var none := Label.new()
		none.text = "No record in this place has this category. Choose “All Places” or “All Categories” to see more."
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
		none.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(18))
		_list_vb.add_child(none)

	for f in shown:
		var fid := str(f.get("id", ""))
		var zid := str(f.get("zone", ""))
		var found := GameState.is_fact_discovered(fid)
		var loc := FactDatabase.get_location(zid)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg := Color(0.10, 0.16, 0.26, 0.95) if found else Color(0.06, 0.09, 0.15, 0.85)
		card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(bg, EdwardianTheme.COL_BRASS if found else EdwardianTheme.COL_BRASS_DIM, 8, 1, 16))
		_list_vb.add_child(card)

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		var tl := Label.new()
		tl.text = str(f.get("title", fid)) if found else "Undiscovered Record"
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT if found else EdwardianTheme.COL_MUTED)
		tl.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(20))
		info.add_child(tl)

		var place := Label.new()
		place.text = "%s  •  %s" % [str(loc.get("name", zid)), str(f.get("category", "")).capitalize()]
		place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		place.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
		place.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
		info.add_child(place)

		var sub := Label.new()
		sub.text = str(f.get("headline_stat", "")) if found else ("Hint: Explore %s to log this record." % str(loc.get("name", zid)))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS if found else Color(0.60, 0.65, 0.72))
		sub.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(16))
		info.add_child(sub)

		var btns := HBoxContainer.new()
		btns.alignment = BoxContainer.ALIGNMENT_CENTER
		btns.add_theme_constant_override("separation", 10)
		row.add_child(btns)

		if found:
			var b_open := Button.new()
			b_open.text = "Read Dossier"
			EdwardianTheme.style_button(b_open, true)
			b_open.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
			b_open.pressed.connect(func() -> void:
				close_log()
				open_fact_requested.emit(fid)
			)
			btns.add_child(b_open)

		var b_map := Button.new()
		b_map.text = "Locate on Map"
		EdwardianTheme.style_button(b_map, false)
		b_map.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
		b_map.pressed.connect(func() -> void:
			close_log()
			locate_zone_requested.emit(zid)
		)
		btns.add_child(b_map)


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed:
		return
	var way := int(event.keycode == KEY_PAGEDOWN) - int(event.keycode == KEY_PAGEUP)
	if way != 0:
		_scroll.scroll_vertical += int(way * _scroll.size.y * 0.8)
		get_viewport().set_input_as_handled()
