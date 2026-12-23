extends PanelContainer

## Collectible Captain's Log (J): tracks unique discovered facts, zone progress,
## allows revisiting unlocked dossiers, and jumping to Locate on Map.

signal closed()
signal open_fact_requested(fact_id: String)
signal locate_zone_requested(zone_id: String)

var _summary_label: Label
var _list_vb: VBoxContainer
var _zone_filter: String = "all"


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -520
	offset_right = 520
	offset_top = -350
	offset_bottom = 350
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

	var title := Label.new()
	title.text = "CAPTAIN'S LOG — HISTORICAL DISCOVERIES"
	title.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	title.add_theme_font_size_override("font_size", 26)
	hv.add_child(title)

	_summary_label = Label.new()
	_summary_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_summary_label.add_theme_font_size_override("font_size", 18)
	hv.add_child(_summary_label)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc / J]"
	EdwardianTheme.style_button(close_btn, false)
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.pressed.connect(close_log)
	hdr.add_child(close_btn)

	# Zone filter bar
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 10)
	vb.add_child(filters)
	var choices := [["all", "All Zones"]]
	for loc in FactDatabase.get_all_locations():
		var id := str(loc.get("id", ""))
		if not FactDatabase.get_facts_by_zone(id).is_empty():
			choices.append([id, str(loc.get("map_label", loc.get("name", id)))])
	for pair in choices:
		var b := Button.new()
		b.text = pair[1]
		EdwardianTheme.style_button(b, pair[0] == "all")
		b.add_theme_font_size_override("font_size", 16)
		var zid: String = pair[0]
		b.pressed.connect(func() -> void:
			_zone_filter = zid
			_populate_entries()
		)
		filters.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_list_vb = VBoxContainer.new()
	_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vb.add_theme_constant_override("separation", 12)
	scroll.add_child(_list_vb)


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

	var all_facts := FactDatabase.get_all_facts()
	_summary_label.text = "Discovered %d of %d records across the ship." % [
		GameState.get_discovery_count(),
		all_facts.size()
	]

	for f in all_facts:
		var fid := str(f.get("id", ""))
		var zid := str(f.get("zone", ""))
		if _zone_filter != "all" and zid != _zone_filter:
			continue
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
		tl.text = "%s  —  %s" % [str(f.get("title", fid)) if found else "Undiscovered Record", str(loc.get("name", zid))]
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT if found else EdwardianTheme.COL_MUTED)
		tl.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(20))
		info.add_child(tl)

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
