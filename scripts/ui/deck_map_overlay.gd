extends PanelContainer

## Stylized Fast-Travel Deck Map (M) showing interactive 269m ship side-profile
## schematic (with deck tiers, stair runs, Foremast Ladder, and deck-change shortcuts),
## current deck & facing, location cards, discovery progress and Travel Here. Guide Me gives
## directions to any place or story, and the buttons along the foot start and leave the routes.

signal closed()
signal travel_requested(zone_id: String)

## Lettered decks from the top down, as they are named in the "deck" field of locations.json.
const DECKS: Array[String] = ["Boat Deck", "A-Deck", "B-Deck", "C-Deck", "D-Deck", "E-Deck", "F-Deck", "G-Deck"]

var _title_label: Label
var _status_label: Label
var _profile_canvas: ShipProfileSchematic
var _list_vb: VBoxContainer
var _route_bar: HFlowContainer
## The card of the place that the map was opened on.
var _asked_for: Control
## Places whose stories are listed.
var _unfolded: Dictionary = {}
var _highlighted_zone: String = ""
var _heading_deg: float = 0.0


class ShipProfileSchematic extends Control:
	signal zone_clicked(zone_id: String)

	const LOWEST_M := -11.0
	const HIGHEST_M := 38.0
	const STAIR := Color(0.95, 0.82, 0.48, 0.85)
	const LADDER := Color(0.45, 0.85, 0.98, 0.92)
	const SHORTCUT := Color(0.96, 0.66, 0.36, 0.92)

	## Ship outline as (Z, Y) in metres. The part below 4 m was measured on titanic_exterior.glb.
	const HULL_ABOVE: Array[Vector2] = [
		Vector2(-134.5, 0.0), Vector2(-134.5, 15.9), Vector2(-96.4, 13.6), Vector2(-96.4, 10.6), Vector2(-80.8, 10.1),
		Vector2(-80.8, 15.7), Vector2(-76.5, 18.5), Vector2(75.8, 17.9), Vector2(75.8, 14.9), Vector2(86.9, 15.1),
		Vector2(86.9, 9.6), Vector2(102.5, 10.0), Vector2(102.5, 12.8), Vector2(134.4, 14.0), Vector2(134.4, 3.5), Vector2(130.8, 0.0),
	]
	const HULL_BELOW: Array[Vector2] = [
		Vector2(130.8, 0.0), Vector2(124.3, -5.0), Vector2(119.9, -8.0), Vector2(110.0, -10.54),
		Vector2(-128.0, -10.54), Vector2(-132.1, -9.0), Vector2(-134.5, -6.0), Vector2(-134.5, 0.0),
	]
	## C-Deck follows the well decks and the 2C rooms. E- and F-Deck keep the stateroom's
	## and the cabin's depth below it, so amidships and forward they are estimates.
	const C_DECK: Array[Vector2] = [
		Vector2(-128.0, 12.6), Vector2(-96.4, 10.7), Vector2(-80.8, 10.1), Vector2(-40.0, 9.3), Vector2(30.0, 9.2),
		Vector2(75.0, 9.5), Vector2(102.5, 10.0), Vector2(128.0, 11.0),
	]
	## [name, metres below C-Deck, Z of its label]
	const LOWER_DECKS := [["C-Deck", 0.0, 4.0], ["E-Deck", 5.9, 21.0], ["F-Deck", 8.5, -121.0]]

	## Stairs, ladder and shortcuts: [from (Z, Y), to (Z, Y), color].
	const LINKS := [
		[Vector2(-96.4, 13.6), Vector2(-91.8, 10.5), STAIR],     # Forecastle stairs
		[Vector2(-90.5, 10.5), Vector2(-89.9, 27.6), LADDER],    # Foremast Ladder
		[Vector2(-85.2, 10.3), Vector2(-80.8, 15.7), STAIR],     # Fwd well stairs
		[Vector2(-53.9, 17.9), Vector2(-53.9, 15.0), SHORTCUT],  # Fwd Companionway shortcut
		[Vector2(75.8, 17.9), Vector2(80.2, 15.0), STAIR],       # Aft Boat->A-Deck stairs
		[Vector2(86.9, 15.1), Vector2(91.2, 9.7), STAIR],        # Aft well stairs
		[Vector2(98.0, 9.9), Vector2(102.5, 12.8), STAIR],       # Poop stairs
		[Vector2(119.0, 13.3), Vector2(123.0, 16.5), STAIR],     # Docking bridge stairs
		[Vector2(66.0, 17.75), Vector2(69.0, 9.5), SHORTCUT],    # Boat Deck door -> library
		[Vector2(81.0, 9.5), Vector2(76.5, 3.6), SHORTCUT],      # Library -> stateroom
		[Vector2(102.4, 9.92), Vector2(106.6, 10.2), SHORTCUT],  # Aft well deck door -> General Room
		[Vector2(117.4, 10.2), Vector2(100.0, 1.7), SHORTCUT],   # General Room -> cabin
		[Vector2(-96.3, 10.65), Vector2(-75.7, -8.4), SHORTCUT], # Fwd well deck door -> Boiler Room 6
	]
	const MASTS := [[Vector2(-90.5, 10.5), Vector2(-89.0, 37.5)], [Vector2(95.5, 9.8), Vector2(97.0, 36.0)]]
	const FUNNELS: Array[float] = [-58.5, -23.8, 11.8, 47.0]

	var current_zone_id: String = "boat_deck"
	var highlighted_zone: String = ""
	## The visitor's own spot as (Z, Y), when it is not the pin's: the stateroom or the cabin.
	var here_spot := Vector2.INF
	var _pin_rects: Dictionary = {}
	var _label_rects: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(820, 190)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP

	func apply_text_size() -> void:
		custom_minimum_size.y = 190.0 + 6.0 * maxf(_font_size() - 14.0, 0.0)

	func _font_size() -> int:
		return EdwardianTheme.scaled_font(14)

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
		var v := 1.0 - clampf(inverse_lerp(LOWEST_M, HIGHEST_M, y_m), 0.0, 1.0)
		return Vector2(pad_x + u * w, 14.0 + v * (size.y - 26.0 - _font_size()))

	func _map_points(points: Array[Vector2], drop := 0.0) -> PackedVector2Array:
		var mapped := PackedVector2Array()
		for p in points:
			mapped.append(_map_ship(p.x, p.y - drop))
		return mapped

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.05, 0.09, 0.16, 0.96), true)
		var font := ThemeDB.fallback_font
		var fs := _font_size()

		# Hull silhouette. Below the waterline it is tinted, hatched and named.
		var above := _map_points(HULL_ABOVE)
		var below := _map_points(HULL_BELOW)
		draw_colored_polygon(above, Color(0.11, 0.17, 0.27, 0.95))
		draw_colored_polygon(below, Color(0.07, 0.24, 0.31, 0.95))
		var depth := _map_ship(0.0, LOWEST_M).y - _map_ship(0.0, 0.0).y
		for x in range(0, int(size.x), 12):
			var top := Vector2(x, _map_ship(0.0, 0.0).y)
			for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([top, top + Vector2(-depth, depth)]), below):
				draw_polyline(piece, Color(0.45, 0.72, 0.80, 0.20), 1.0)
		draw_polyline(above, Color(0.62, 0.54, 0.36, 0.85), 1.5, true)
		draw_polyline(below, Color(0.62, 0.54, 0.36, 0.85), 1.5, true)
		var waterline_y := _map_ship(0.0, 0.0).y
		draw_line(Vector2(12, waterline_y), Vector2(size.x - 12, waterline_y), Color(0.45, 0.74, 0.95, 0.9), 1.8)

		# Deck tier guide lines (Boat Deck & A-Deck Promenade, then the decks inside the hull)
		draw_line(_map_ship(-76.5, 18.5), _map_ship(75.8, 17.9), Color(0.84, 0.72, 0.45, 0.70), 1.6)
		draw_line(_map_ship(-80.8, 15.7), _map_ship(86.9, 15.1), Color(0.75, 0.84, 0.92, 0.55), 1.3)
		for deck in LOWER_DECKS:
			draw_polyline(_map_points(C_DECK, deck[1]), Color(0.75, 0.84, 0.92, 0.26), 1.0, true)

		# Four tilted buff-and-black funnels
		for fz in FUNNELS:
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

		# Dashed deck changes: stairs, Foremast Ladder, shortcuts and passages
		for ln in LINKS:
			draw_dashed_line(_map_ship(ln[0].x, ln[0].y), _map_ship(ln[1].x, ln[1].y), ln[2], 1.8, 4.0)

		# Bow / Stern & legend labels
		var foot := size.y - 7.0
		draw_string(font, Vector2(14, foot), "◀ BOW (−Z)", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, EdwardianTheme.COL_BRASS)
		draw_string(font, Vector2(0, foot), "STERN (+Z) ▶", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14.0, fs, EdwardianTheme.COL_BRASS)
		draw_string(font, Vector2(0, foot), "Gold: Stairs   ·   Cyan: Foremast Ladder   ·   Amber: Shortcut or Passage", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, EdwardianTheme.COL_MUTED)

		_place_pins_and_labels()
		for text: String in _label_rects:
			if FactDatabase.has_location(text):
				continue
			_draw_label(text, _label_rects[text], Color(0.72, 0.86, 0.94))

		# Clickable waypoint pins. Labels and offsets come from locations.json.
		for loc in FactDatabase.get_all_locations():
			var lid := str(loc.get("id", ""))
			var pt := (_pin_rects[lid] as Rect2).get_center()
			var is_here := (lid == current_zone_id)
			var is_hl := (lid == highlighted_zone)
			var col := Color(0.98, 0.92, 0.62) if is_here else (Color(0.55, 0.86, 1.0) if str(loc.get("zone_type", "")) == "interior" else EdwardianTheme.COL_BRASS)
			if is_here or is_hl:
				draw_arc(pt, 9.5, 0.0, TAU, 24, Color(1.0, 0.94, 0.72, 0.9), 2.0)
			draw_circle(pt, 5.2, col)
			draw_arc(pt, 5.2, 0.0, TAU, 16, Color(0.04, 0.08, 0.14), 1.4)
			_draw_label(str(loc.get("map_label", lid)), _label_rects[lid], EdwardianTheme.COL_PARCHMENT if is_here else Color(0.88, 0.84, 0.72))

		if here_spot != Vector2.INF:
			var at := _map_ship(here_spot.x, here_spot.y)
			var diamond := PackedVector2Array([at + Vector2(0, -7), at + Vector2(7, 0), at + Vector2(0, 7), at + Vector2(-7, 0)])
			draw_colored_polygon(diamond, Color(0.98, 0.92, 0.62))
			diamond.append(diamond[0])
			draw_polyline(diamond, Color(0.04, 0.08, 0.14), 1.6, true)
		draw_rect(rect, EdwardianTheme.COL_BRASS_DIM, false, 1.2)

	func _draw_label(text: String, box: Rect2, color: Color) -> void:
		var font := ThemeDB.fallback_font
		var base := box.position + Vector2(0.0, font.get_ascent(_font_size()))
		draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size(), 5, Color(0.04, 0.08, 0.14, 0.9))
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size(), color)

	## Pins go at their real position plus map_offset. Each label then takes the clearest
	## place around its pin, trying the side that map_label_below asks for first.
	func _place_pins_and_labels() -> void:
		_pin_rects.clear()
		_label_rects.clear()
		var font := ThemeDB.fallback_font
		var fs := _font_size()
		for deck in LOWER_DECKS:
			var extent := font.get_string_size(deck[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			_label_rects[deck[0]] = Rect2(_map_ship(deck[2], _c_deck_y(deck[2]) - deck[1]) - extent * 0.5, extent)
		var under := "Below the waterline"
		var under_size := font.get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		_label_rects[under] = Rect2(_map_ship(0.0, -6.0) - under_size * 0.5, under_size)

		var locations := FactDatabase.get_all_locations()
		for loc in locations:
			var sp := FactDatabase.vec3_from_array(loc.get("ship_position", [0, 18, 0]))
			var nudge: Array = loc.get("map_offset", [0, 0])
			var pt := _map_ship(sp.z, sp.y) + Vector2(float(nudge[0]), float(nudge[1]))
			_pin_rects[str(loc.get("id", ""))] = Rect2(pt - Vector2(11, 11), Vector2(22, 22))

		var lines: Array[PackedVector2Array] = []
		for ln in LINKS + MASTS + FUNNELS.map(func(z: float) -> Array: return [Vector2(z, 18.0), Vector2(z + 2.8, 34.5)]):
			lines.append(PackedVector2Array([_map_ship(ln[0].x, ln[0].y), _map_ship(ln[1].x, ln[1].y)]))
		lines.append(PackedVector2Array([_map_ship(-138.0, 0.0), _map_ship(138.0, 0.0)]))
		for loc in locations:
			var lid := str(loc.get("id", ""))
			var pt := (_pin_rects[lid] as Rect2).get_center()
			var extent := font.get_string_size(str(loc.get("map_label", lid)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var up := -extent.y - 13.0
			var sides: Array[float] = [up, 13.0]
			if bool(loc.get("map_label_below", false)):
				sides.reverse()
			var spots: Array[Vector2] = []
			for y in sides:
				for x: float in [-extent.x * 0.5, 4.0 - extent.x, -4.0]:
					spots.append(Vector2(x, y))
			spots.append(Vector2(13.0, -extent.y * 0.5))
			spots.append(Vector2(-13.0 - extent.x, -extent.y * 0.5))
			var best := Rect2()
			var least := INF
			for spot in spots:
				var box := Rect2(pt + spot, extent)
				var cost := _label_cost(lid, box, lines)
				if cost < least:
					least = cost
					best = box
			_label_rects[lid] = best

	func _label_cost(lid: String, box: Rect2, lines: Array[PackedVector2Array]) -> float:
		# The bottom strip holds the legend.
		var free := Rect2(Vector2.ZERO, size - Vector2(0.0, _font_size() + 8.0))
		var cost := 0.0 if free.encloses(box) else 100.0
		var reach := box.get_center().distance_to((_pin_rects[lid] as Rect2).get_center())
		for other: String in _pin_rects:
			if other == lid:
				continue
			if box.intersects(_pin_rects[other]):
				cost += 100.0
			# A label nearer to another pin would seem to name that one.
			if box.get_center().distance_to((_pin_rects[other] as Rect2).get_center()) < reach:
				cost += 10.0
		if here_spot != Vector2.INF and box.intersects(_here_rect()):
			cost += 100.0
		for other: String in _label_rects:
			if box.grow_individual(8.0, 1.0, 8.0, 1.0).intersects(_label_rects[other]):
				cost += 100.0
		var corners := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
		for line in lines:
			if not Geometry2D.intersect_polyline_with_polygon(line, corners).is_empty():
				cost += 1.0
		return cost

	func _here_rect() -> Rect2:
		return Rect2(_map_ship(here_spot.x, here_spot.y) - Vector2(8, 8), Vector2(16, 16))

	func _c_deck_y(z: float) -> float:
		for i in range(1, C_DECK.size()):
			if z <= C_DECK[i].x:
				return remap(z, C_DECK[i - 1].x, C_DECK[i].x, C_DECK[i - 1].y, C_DECK[i].y)
		return C_DECK[-1].y


func _ready() -> void:
	add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(EdwardianTheme.COL_NAVY_DEEP, EdwardianTheme.COL_BRASS, 12, 2, 22))
	set_anchors_preset(Control.PRESET_CENTER)
	# The canvas is never smaller than 1920 x 1080 units: smaller windows scale it down.
	offset_left = -620
	offset_right = 620
	offset_top = -390
	offset_bottom = 390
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

	_title_label = Label.new()
	_title_label.text = "RMS TITANIC — DECK PLAN & FAST TRAVEL"
	_title_label.add_theme_color_override("font_color", EdwardianTheme.COL_BRASS)
	hv.add_child(_title_label)

	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

	_route_bar = HFlowContainer.new()
	_route_bar.alignment = FlowContainer.ALIGNMENT_END
	_route_bar.add_theme_constant_override("h_separation", 10)
	_route_bar.add_theme_constant_override("v_separation", 6)
	vb.add_child(_route_bar)


func open_map(heading_deg: float = 0.0, highlight_zone: String = "") -> void:
	_heading_deg = heading_deg
	_highlighted_zone = highlight_zone
	_asked_for = null
	_unfolded = {highlight_zone: true}
	_populate()
	visible = true
	# With a goal, the map opens on the way there, unless a place was asked for.
	if highlight_zone == "" and not _guide().goal().is_empty():
		PanelFocus.give(self, PanelFocus.first_in(_list_vb))
	# A place asked for goes to the top, with its stories below it. The list needs two
	# frames: one to be laid out, and one for main.gd to move the keyboard there.
	await get_tree().process_frame
	await get_tree().process_frame
	if visible and is_instance_valid(_asked_for):
		(_list_vb.get_parent() as ScrollContainer).scroll_vertical = int(_asked_for.position.y)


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
	var here := _where_visitor_is(cur)
	_status_label.text = "Current Location: %s (%s)  •  Facing: %s" % [
		str(cur.get("name", GameState.current_zone_id)),
		"%s, %s" % [here["space"], here["deck"]] if here["space"] != "" else str(cur.get("deck", "Boat Deck")),
		compass
	]
	_title_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(21))
	_status_label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))

	_profile_canvas.current_zone_id = GameState.current_zone_id
	_profile_canvas.highlighted_zone = _highlighted_zone
	_profile_canvas.here_spot = here["spot"]
	_profile_canvas.apply_text_size()
	_profile_canvas.queue_redraw()
	_fill_route_bar()
	if not _guide().goal().is_empty():
		_list_vb.add_child(_directions_card())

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
		if is_hl:
			_asked_for = card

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

		var decks_lbl := Label.new()
		decks_lbl.text = "Decks travelled: " + _decks_travelled(here, loc)
		decks_lbl.add_theme_color_override("font_color", EdwardianTheme.COL_PARCHMENT)
		decks_lbl.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(12))
		info.add_child(decks_lbl)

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

		var actions := VBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		actions.add_theme_constant_override("separation", 6)
		row.add_child(actions)
		_add_stories(info, actions, lid)

		var b_go := Button.new()
		b_go.text = "Travel Here"
		EdwardianTheme.style_button(b_go, not is_here)
		b_go.pressed.connect(func() -> void:
			close_map()
			travel_requested.emit(lid)
		)
		actions.add_child(b_go)
		actions.move_child(b_go, 0)
		if not is_here:
			var guide_me := _button(actions, "Guide Me", _start_guiding.bind("place", lid))
			actions.move_child(guide_me, 1)


# --- Guidance ---

func _guide() -> Guide:
	return owner.hud.guide


func _button(parent: Control, text: String, pressed: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	EdwardianTheme.style_button(button, primary)
	button.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(14))
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _label(parent: Control, text: String, size_: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", EdwardianTheme.scaled_font(size_))
	parent.add_child(label)
	return label


func _start_guiding(kind: String, id: String) -> void:
	if kind == "place":
		_guide().to_place(id)
	else:
		_guide().to_story(id)
	close_map()


## The whole way in words, from where the visitor stands.
func _directions_card() -> PanelContainer:
	var guide := _guide()
	guide.refresh()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", EdwardianTheme.make_panel_style(Color(0.14, 0.22, 0.34, 0.96), EdwardianTheme.COL_PARCHMENT, 8, 2, 12))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	var on_route := guide.chosen_kind == ""
	var title := "The way to %s" % guide.goal_name()
	if on_route:
		var route := FactDatabase.get_route(GameState.active_route_id)
		title = "%s, stop %d of %d: the way there" % [route["title"], GameState.active_route_stop + 1, route["stops"].size()]
	_label(column, title, 16, EdwardianTheme.COL_BRASS)
	var steps := guide.steps(true)
	for i in steps.size():
		_label(column, "%d.  %s" % [i + 1, steps[i]], 14, EdwardianTheme.COL_PARCHMENT)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	column.add_child(row)
	_button(row, "Walk There", close_map, true)
	var zone: String = guide.goal()["zone"]
	if zone != GameState.current_zone_id:
		_button(row, "Travel There", func() -> void:
			close_map()
			travel_requested.emit(zone)
		)
	if not on_route:
		_button(row, "Stop Guiding", func() -> void:
			guide.stop()
			close_map()
		)
	return card


## Each place's stories, folded away so that the list of places stays short.
func _add_stories(info: Control, actions: Control, zone: String) -> void:
	var facts := FactDatabase.get_facts_by_zone(zone)
	if facts.is_empty():
		return
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	rows.visible = _unfolded.has(zone)
	info.add_child(rows)
	for fact in facts:
		var id := str(fact["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		rows.add_child(row)
		var guide_me := _button(row, "Guide Me", _start_guiding.bind("story", id))
		guide_me.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_label(row, "%s: %s" % ["Found" if GameState.is_fact_discovered(id) else "Not found", Guide.story_name(id)], 14, EdwardianTheme.COL_PARCHMENT)
	var words := "%s Stories (" + str(facts.size()) + ")"
	var fold := _button(actions, words % ("Hide" if rows.visible else "Show"), func() -> void: rows.visible = not rows.visible)
	rows.visibility_changed.connect(func() -> void: fold.text = words % ("Hide" if rows.visible else "Show"))


func _fill_route_bar() -> void:
	for old in _route_bar.get_children():
		_route_bar.remove_child(old)
		old.queue_free()
	for id: String in FactDatabase.routes_by_id:
		var route := FactDatabase.get_route(id)
		var found := Guide.found_on(id)
		var total: int = route["stops"].size()
		if id == GameState.active_route_id:
			_button(_route_bar, "Leave Route: %s (%d / %d)" % [route["title"], found, total], func() -> void:
				GameState.clear_route()
				close_map()
			)
		elif found == total:
			var done := _label(_route_bar, "%s: complete" % route["title"], 14, EdwardianTheme.COL_MUTED)
			done.autowrap_mode = TextServer.AUTOWRAP_OFF
			done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			done.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			_button(_route_bar, "%s Route: %s (%d / %d)" % ["Start" if found == 0 else "Resume", route["title"], found, total], func() -> void:
				_guide().stop()
				GameState.start_route(id)
				close_map()
			)
	var pointer := bool(GameState.get_setting("guide_pointer", true))
	_button(_route_bar, "Pointer: %s" % ("On" if pointer else "Off"), func() -> void:
		GameState.set_setting("guide_pointer", not bool(GameState.get_setting("guide_pointer", true)))
		_fill_route_bar()
		PanelFocus.give(self, _route_bar.get_child(-1))
	)


## The visitor's deck and height. In a room with two spaces, such as the General Room and
## its cabin, the record names one deck for each space, in the same order as the scene.
func _where_visitor_is(loc: Dictionary) -> Dictionary:
	var decks := _named_decks(loc)
	var ship_pos := FactDatabase.vec3_from_array(loc.get("ship_position", [0, 18, 0]))
	var here := {"deck": decks[0] if not decks.is_empty() else "", "place": _place_name(loc), "y": ship_pos.y, "space": "", "spot": Vector2.INF}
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
	if index > 0:
		here["spot"] = Vector2(ship_pos.z + space.position.z, here["y"])
	return here


## Deck letters between the visitor's deck and the one where map travel arrives, which is the
## first deck named in the record. Neither the lookout nor the tank top has a letter, so
## trips to and from them give the height difference instead of a made-up count.
func _decks_travelled(here: Dictionary, loc: Dictionary) -> String:
	var decks := _named_decks(loc)
	if here["deck"] == "" or decks.is_empty():
		var rise: float = FactDatabase.vec3_from_array(loc.get("ship_position", [0, 18, 0])).y - here["y"]
		if absf(rise) < 0.5:
			return "none, you are here"
		return "not counted, as the %s has no deck letter  ·  about %d m %s" % [
			(_place_name(loc) if decks.is_empty() else str(here["place"])).to_lower(), roundi(absf(rise)), "up" if rise > 0.0 else "down"]
	var steps := DECKS.find(decks[0]) - DECKS.find(here["deck"])
	if steps == 0:
		return "none, same deck (%s)" % decks[0]
	return "%d %s (%s → %s)" % [absi(steps), "down" if steps > 0 else "up", here["deck"], decks[0]]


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
		return "Forward (Bow)"
	if a < 135.0:
		return "Starboard"
	if a < 225.0:
		return "Aft (Stern)"
	return "Port"
