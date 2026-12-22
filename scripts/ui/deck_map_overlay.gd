extends PanelContainer

## Stylized Fast-Travel Deck Map (M) showing ship side profile, current deck & facing,
## available locations, discovery progress, Guide Me, and Travel Here controls.

signal closed()
signal travel_requested(zone_id: String)
signal guide_route_requested()

var _status_label: Label
var _list_vb: VBoxContainer
var _highlighted_zone: String = ""
var _heading_deg: float = 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 24))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -450
	offset_right = 450
	offset_top = -310
	offset_bottom = 310
	visible = false
	_build_ui()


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
	title.text = "RMS TITANIC — DECK PLAN & FAST TRAVEL"
	title.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	title.add_theme_font_size_override("font_size", 22)
	hv.add_child(title)

	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_status_label.add_theme_font_size_override("font_size", 14)
	hv.add_child(_status_label)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc / M]"
	EdwardianTheme.style_button(close_btn, false)
	close_btn.pressed.connect(close_map)
	hdr.add_child(close_btn)

	# Stylized ship profile bar
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.08, 0.14, 0.24, 0.95), EdwardianTheme.COL_BRASS_DIM, 8, 1, 12))
	vb.add_child(banner)
	var b_lbl := Label.new()
	b_lbl.text = "◀ BOW (−Z)   [ Navigating Bridge ]  —  [ Boat Deck & Welin Davits ]  —  [ Marconi Wireless Room ]   STERN (+Z) ▶"
	b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_lbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.62))
	b_lbl.add_theme_font_size_override("font_size", 13)
	banner.add_child(b_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_list_vb = VBoxContainer.new()
	_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vb.add_theme_constant_override("separation", 10)
	scroll.add_child(_list_vb)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(foot)

	var guide_btn := Button.new()
	guide_btn.text = "Guide Me: Follow a Message Route"
	EdwardianTheme.style_button(guide_btn, false)
	guide_btn.pressed.connect(func() -> void:
		guide_route_requested.emit()
		close_map()
	)
	foot.add_child(guide_btn)


func open_map(heading_deg: float = 0.0, highlight_zone: String = "") -> void:
	_heading_deg = heading_deg
	_highlighted_zone = highlight_zone
	_populate()
	visible = true


func close_map() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _populate() -> void:
	for c in _list_vb.get_children():
		c.queue_free()

	var cur := FactDatabase.get_location(GameState.current_zone_id)
	var compass := _heading_to_ship_bearing(_heading_deg)
	_status_label.text = "Current Location: %s (%s)  •  Facing: %s" % [
		str(cur.get("name", GameState.current_zone_id)),
		str(cur.get("deck", "Boat Deck")),
		compass
	]

	for loc in FactDatabase.get_all_locations():
		var lid := str(loc.get("id", ""))
		var is_here := (lid == GameState.current_zone_id)
		var is_hl := (lid == _highlighted_zone)
		var counts := GameState.get_zone_discovery_counts(lid)

		var card := PanelContainer.new()
		var bg := Color(0.14, 0.22, 0.34, 0.96) if (is_here or is_hl) else Color(0.08, 0.13, 0.21, 0.92)
		var bdr := EdwardianTheme.COL_PARCHMENT if is_hl else EdwardianTheme.COL_BRASS
		card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(bg, bdr, 8, 2 if is_hl else 1, 14))
		_list_vb.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var tag := "  [YOU ARE HERE]" if is_here else ("  [INTERIOR]" if str(loc.get("zone_type", "")) == "interior" else "  [EXTERIOR]")
		var tl := Label.new()
		tl.text = "%s%s" % [str(loc.get("name", lid)), tag]
		tl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
		tl.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(16))
		info.add_child(tl)

		var sub := Label.new()
		sub.text = "%s  •  Landmark: %s  •  Discovered: %d / %d" % [
			str(loc.get("deck", "")),
			str(loc.get("nearest_landmark", "")),
			counts.x,
			counts.y
		]
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
		sub.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(13))
		info.add_child(sub)

		var b_go := Button.new()
		b_go.text = "Travel Here"
		EdwardianTheme.style_button(b_go, not is_here)
		b_go.pressed.connect(func() -> void:
			close_map()
			travel_requested.emit(lid)
		)
		row.add_child(b_go)


func _heading_to_ship_bearing(deg: float) -> String:
	var a := fposmod(deg, 360.0)
	if a < 45.0 or a >= 315.0:
		return "Forward (Bow)"
	if a < 135.0:
		return "Starboard"
	if a < 225.0:
		return "Aft (Stern)"
	return "Port"
