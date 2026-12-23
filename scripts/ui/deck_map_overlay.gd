extends PanelContainer

## Stylized Fast-Travel Deck Map (M) showing interactive 269m ship side-profile
## schematic (with deck tiers, stair runs, Foremast Ladder, and deck-change shortcuts),
## current deck & facing, location cards, discovery progress, Guide Me, and Travel Here.

signal closed()
signal travel_requested(zone_id: String)
signal guide_route_requested()

var _status_label: Label
var _profile_canvas: Control
var _list_vb: VBoxContainer
var _highlighted_zone: String = ""
var _heading_deg: float = 0.0


class ShipProfileSchematic extends Control:
	signal zone_clicked(zone_id: String)

	var current_zone_id: String = "boat_deck"
	var highlighted_zone: String = ""
	var _pin_rects: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(820, 152)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var pos: Vector2 = (event as InputEventMouseButton).position
			for zid in _pin_rects.keys():
				if (_pin_rects[zid] as Rect2).has_point(pos):
					zone_clicked.emit(zid)
					accept_event()
					return

	func _map_ship(z_m: float, y_m: float) -> Vector2:
		var pad_x := 44.0
		var w := maxf(size.x - pad_x * 2.0, 200.0)
		var u := (z_m + 138.0) / 276.0
		var v := 1.0 - clampf((y_m - 2.0) / 36.0, 0.0, 1.0)
		return Vector2(pad_x + u * w, 18.0 + v * (size.y - 38.0))

	func _draw() -> void:
		_pin_rects.clear()
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.05, 0.09, 0.16, 0.96), true)
		draw_rect(rect, EdwardianTheme.COL_BRASS_DIM, false, 1.2)

		var waterline_y := _map_ship(0.0, 4.0).y
		draw_line(Vector2(18, waterline_y), Vector2(size.x - 18, waterline_y), Color(0.28, 0.48, 0.68, 0.55), 1.5)

		# Hull silhouette
		var hull_pts := PackedVector2Array([
			_map_ship(-134.5, 15.9),
			_map_ship(-96.4, 13.6),
			_map_ship(-96.4, 10.6),
			_map_ship(-80.8, 10.1),
			_map_ship(-80.8, 15.7),
			_map_ship(-76.5, 18.5),
			_map_ship(75.8, 17.9),
			_map_ship(75.8, 14.9),
			_map_ship(86.9, 15.1),
			_map_ship(86.9, 9.6),
			_map_ship(102.5, 10.0),
			_map_ship(102.5, 12.8),
			_map_ship(134.4, 14.0),
			_map_ship(130.0, 4.0),
			_map_ship(-128.0, 4.0),
		])
		draw_colored_polygon(hull_pts, Color(0.11, 0.17, 0.27, 0.95))
		draw_polyline(hull_pts, Color(0.62, 0.54, 0.36, 0.85), 1.5, true)

		# Deck tier guide lines (Boat Deck & A-Deck Promenade)
		draw_line(_map_ship(-76.5, 18.5), _map_ship(75.8, 17.9), Color(0.84, 0.72, 0.45, 0.70), 1.6)
		draw_line(_map_ship(-80.8, 15.7), _map_ship(86.9, 15.1), Color(0.75, 0.84, 0.92, 0.55), 1.3)

		# Four tilted buff-and-black funnels
		for fz in [-58.5, -23.8, 11.8, 47.0]:
			var fb := _map_ship(fz, 18.0)
			var ft := _map_ship(fz + 2.8, 34.5)
			draw_line(fb, ft, Color(0.78, 0.62, 0.34, 0.85), 7.0)
			var ftop_mid := fb.lerp(ft, 0.78)
			draw_line(ftop_mid, ft, Color(0.10, 0.12, 0.16, 0.95), 7.0)

		# Foremast + Crow's Nest + Mainmast
		draw_line(_map_ship(-90.5, 10.5), _map_ship(-89.0, 37.5), Color(0.82, 0.70, 0.44, 0.85), 2.2)
		draw_line(_map_ship(95.5, 9.8), _map_ship(97.0, 36.0), Color(0.82, 0.70, 0.44, 0.70), 1.8)
		# Docking Bridge accent
		draw_line(_map_ship(123.0, 16.5), _map_ship(125.0, 16.5), Color(0.90, 0.82, 0.62, 0.9), 3.0)

		# Dashed deck-change & stair connections (including Foremast Ladder & Boat<->A-Deck Shortcut)
		var links := [
			[_map_ship(-96.4, 13.6), _map_ship(-91.8, 10.5), Color(0.95, 0.82, 0.48, 0.85)], # Forecastle stairs
			[_map_ship(-90.5, 10.5), _map_ship(-89.9, 27.6), Color(0.45, 0.85, 0.98, 0.92)], # Foremast Ladder
			[_map_ship(-85.2, 10.3), _map_ship(-80.8, 15.7), Color(0.95, 0.82, 0.48, 0.85)], # Fwd well stairs
			[_map_ship(-53.9, 17.9), _map_ship(-53.9, 15.0), Color(0.96, 0.66, 0.36, 0.92)], # Fwd Companionway shortcut
			[_map_ship(75.8, 17.9), _map_ship(80.2, 15.0), Color(0.95, 0.82, 0.48, 0.85)],   # Aft Boat->A-Deck stairs
			[_map_ship(86.9, 15.1), _map_ship(91.2, 9.7), Color(0.95, 0.82, 0.48, 0.85)],    # Aft well stairs
			[_map_ship(98.0, 9.9), _map_ship(102.5, 12.8), Color(0.95, 0.82, 0.48, 0.85)],   # Poop stairs
			[_map_ship(119.0, 13.3), _map_ship(123.0, 16.5), Color(0.95, 0.82, 0.48, 0.85)], # Docking bridge stairs
		]
		for ln in links:
			draw_dashed_line(ln[0], ln[1], ln[2], 1.8, 4.0)

		# Bow / Stern & legend labels
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(14, size.y - 6), "◀ BOW (−Z)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, EdwardianTheme.COL_BRASS)
		draw_string(font, Vector2(size.x - 102, size.y - 6), "STERN (+Z) ▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, EdwardianTheme.COL_BRASS)
		draw_string(font, Vector2(size.x * 0.5 - 195, size.y - 6), "Gold: Stairs   ·   Cyan: Foremast Ladder   ·   Amber: Deck Shortcut", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, EdwardianTheme.COL_MUTED)

		# Clickable waypoint pins for all locations
		var short_names := {
			"bow": "Bow",
			"crows_nest": "Crow's Nest",
			"bridge": "Bridge",
			"boat_deck": "Boat Deck",
			"marconi_room": "Marconi",
			"promenade": "A-Deck",
			"stern": "Stern",
		}
		for loc in FactDatabase.get_all_locations():
			var lid := str(loc.get("id", ""))
			var sp := FactDatabase.vec3_from_array(loc.get("ship_position", [0, 18, 0]))
			var pt := _map_ship(sp.z, sp.y)
			if lid == "marconi_room":
				pt.y += 10.0 # Offset slightly below Boat Deck line for clarity
			var is_here := (lid == current_zone_id)
			var is_hl := (lid == highlighted_zone)
			var col := Color(0.98, 0.92, 0.62) if is_here else (Color(0.55, 0.86, 1.0) if str(loc.get("zone_type", "")) == "interior" else EdwardianTheme.COL_BRASS)
			if is_here or is_hl:
				draw_arc(pt, 9.5, 0.0, TAU, 24, Color(1.0, 0.94, 0.72, 0.9), 2.0)
			draw_circle(pt, 5.2, col)
			draw_arc(pt, 5.2, 0.0, TAU, 16, Color(0.04, 0.08, 0.14), 1.4)
			var lbl: String = short_names.get(lid, lid)
			var label_y := pt.y - 10.0 if lid != "promenade" and lid != "marconi_room" else pt.y + 17.0
			draw_string(font, Vector2(pt.x - 24.0, label_y), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, EdwardianTheme.COL_PARCHMENT if is_here else Color(0.88, 0.84, 0.72))
			_pin_rects[lid] = Rect2(pt - Vector2(22, 14), Vector2(44, 28))


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 22))
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -470
	offset_right = 470
	offset_top = -340
	offset_bottom = 340
	visible = false
	_build_ui()


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hv)

	var title := Label.new()
	title.text = "RMS TITANIC — DECK PLAN & FAST TRAVEL"
	title.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	title.add_theme_font_size_override("font_size", 21)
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

	# Interactive 269m ship side-profile schematic with stairs, ladder & shortcuts
	var schematic := ShipProfileSchematic.new()
	schematic.zone_clicked.connect(func(zid: String) -> void:
		close_map()
		travel_requested.emit(zid)
	)
	_profile_canvas = schematic
	vb.add_child(_profile_canvas)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_list_vb = VBoxContainer.new()
	_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vb.add_theme_constant_override("separation", 8)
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

	if _profile_canvas != null:
		_profile_canvas.set("current_zone_id", GameState.current_zone_id)
		_profile_canvas.set("highlighted_zone", _highlighted_zone)
		_profile_canvas.queue_redraw()

	for loc in FactDatabase.get_all_locations():
		var lid := str(loc.get("id", ""))
		var is_here := (lid == GameState.current_zone_id)
		var is_hl := (lid == _highlighted_zone)
		var counts := GameState.get_zone_discovery_counts(lid)

		var card := PanelContainer.new()
		var bg := Color(0.14, 0.22, 0.34, 0.96) if (is_here or is_hl) else Color(0.08, 0.13, 0.21, 0.92)
		var bdr := EdwardianTheme.COL_PARCHMENT if is_hl else EdwardianTheme.COL_BRASS
		card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(bg, bdr, 8, 2 if is_hl else 1, 12))
		_list_vb.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var tag := "  [YOU ARE HERE]" if is_here else ("  [INTERIOR]" if str(loc.get("zone_type", "")) == "interior" else "  [EXTERIOR]")
		var tl := Label.new()
		tl.text = "%s%s" % [str(loc.get("name", lid)), tag]
		tl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
		tl.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(15))
		info.add_child(tl)

		var sub := Label.new()
		var disc_str := "  •  Discovered: %d / %d" % [counts.x, counts.y] if counts.y > 0 else ""
		sub.text = "%s  •  %s%s" % [
			str(loc.get("deck", "")),
			str(loc.get("nearest_landmark", "")),
			disc_str
		]
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_color_override("font_color", EdwardianTheme.COL_MUTED)
		sub.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(12))
		info.add_child(sub)

		var conns: Variant = loc.get("connections", [])
		if conns is Array and not (conns as Array).is_empty():
			var conn_lbl := Label.new()
			var conn_strs: Array[String] = []
			for cn in conns:
				conn_strs.append(str(cn))
			conn_lbl.text = "Access: " + "  ·  ".join(conn_strs)
			conn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			conn_lbl.add_theme_color_override("font_color", Color(0.84, 0.74, 0.50))
			conn_lbl.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(12))
			info.add_child(conn_lbl)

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
