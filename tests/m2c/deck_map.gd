extends RefCounted

## The deck map: the ship below the waterline, the new pins and passages, readable labels
## at every size, and travel by clicking a pin. There is no LOCATION here, so only
## check() runs, out on deck.

## [place, arrival marker of the second space, name and deck in the status line, its ship (Z, Y)]
const SECOND_SPACES := [
	["second_class", &"StateroomArrival", "Stateroom, E-Deck", Vector2(75.0, 3.6)],
	["third_class", &"CabinArrival", "Cabin, F-Deck", Vector2(100.0, 1.7)],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var state: Node = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var imgr: Node = main.interior_manager
	var dmap: PanelContainer = main.deck_map
	var canvas: Control = dmap._profile_canvas
	var text_scale: Variant = state.get_setting("text_scale", 1.0)
	var window: Vector2i = suite.root.size
	await imgr.travel_to_location("boat_deck", false, true)

	# 1280 x 720 is the smallest window the project's reviews use. Its canvas is still 1920 x 1080.
	for spec in [[Vector2i(1280, 720), 1.0], [Vector2i(1920, 1080), 0.9], [Vector2i(1920, 1080), 1.0], [Vector2i(1920, 1080), 1.15], [Vector2i(1920, 1080), 1.3], [Vector2i(1280, 720), 1.3]]:
		var label := "at %d x %d, text %.2f" % [spec[0].x, spec[0].y, spec[1]]
		suite.root.size = spec[0]
		state.set_setting("text_scale", spec[1], false)
		await _open(suite, main)
		var boxes: Dictionary = {}
		for id: String in canvas._pin_rects:
			boxes["pin " + id] = canvas._pin_rects[id]
		for id: String in canvas._label_rects:
			boxes["label " + id] = canvas._label_rects[id]
		var clashes: Array[String] = []
		for a: String in boxes:
			if not Rect2(Vector2.ZERO, canvas.size).encloses(boxes[a]):
				clashes.append(a + " leaves the drawing")
			for b: String in boxes:
				if a < b and (boxes[a] as Rect2).intersects(boxes[b]):
					clashes.append("%s / %s" % [a, b])
		var legend := Rect2(0.0, canvas.size.y - canvas._font_size() - 8.0, canvas.size.x, 1.0)
		for id: String in db.get_all_locations().map(func(l: Dictionary) -> String: return l["id"]):
			var box: Rect2 = canvas._label_rects[id]
			var nearest := ""
			for other: String in canvas._pin_rects:
				if nearest == "" or box.get_center().distance_to(canvas._pin_rects[other].get_center()) < box.get_center().distance_to(canvas._pin_rects[nearest].get_center()):
					nearest = other
			if nearest != id:
				clashes.append("label %s is nearer to pin %s" % [id, nearest])
			if box.intersects(legend):
				clashes.append("label %s covers the legend" % id)
		suite._assert(boxes.size() == db.get_all_locations().size() * 2 + 4 and clashes.is_empty(), "Map pins and labels are clear of each other %s %s" % [label, clashes])
		var screen: Rect2 = suite.root.get_visible_rect()
		var list: Control = dmap._list_vb.get_parent()
		suite._assert(screen.encloses(dmap.get_global_rect()) and dmap.get_global_rect().encloses(canvas.get_global_rect()) and list.size.y > 200.0
			and dmap._list_vb.size.x <= list.size.x, "Map panel fits %s (%s in %s)" % [label, dmap.size, screen.size])
		dmap.close_map()
	suite.root.size = window
	state.set_setting("text_scale", text_scale, false)

	# Real positions, with the scale read from the drawing itself.
	await _open(suite, main)
	var sea: float = canvas._map_ship(0.0, 0.0).y
	var per_m: float = (canvas._map_ship(0.0, -10.0).y - sea) / 10.0
	var along_m: float = canvas._map_ship(1.0, 0.0).x - canvas._map_ship(0.0, 0.0).x
	var astray: Array[String] = []
	for loc: Dictionary in db.get_all_locations():
		var at: Vector2 = canvas._pin_rects[loc["id"]].get_center()
		var pos: Vector3 = db.vec3_from_array(loc["ship_position"])
		# The General Room is 11 m long, so its pin may move that much to clear the Stern pin.
		var slack := 5.5 if loc["id"] == "third_class" else 0.05
		if absf((sea - at.y) / per_m - pos.y) > 0.05 or absf((at.x - canvas._map_ship(0.0, 0.0).x) / along_m - pos.z) > slack:
			astray.append(loc["id"])
	suite._assert(astray.is_empty(), "Every pin is at its real position %s" % [astray])
	var tank: Vector2 = canvas._pin_rects["boiler_room"].get_center()
	suite._assert(tank.y > sea + 20.0 and tank.y < canvas._map_ship(0.0, -10.54).y and tank.x < canvas.size.x * 0.3,
		"Boiler Room 6 is below the waterline, above the keel and near the bow")
	var pins_below: Array = canvas._pin_rects.keys().filter(func(id: String) -> bool: return canvas._pin_rects[id].get_center().y > sea)
	suite._assert(pins_below == ["boiler_room"], "Only Boiler Room 6 is below the waterline %s" % [pins_below])
	dmap.close_map()

	# The passages drawn on the map start at the real doors.
	var portals: Node = main.get_node("ShipRoot/InteriorDoorPortals")
	for spec in [["SecondClassDoor", "second_class"], ["ThirdClassDoor", "third_class"], ["BoilerRoomDoor", "boiler_room"]]:
		var door: Vector3 = portals.get_node(spec[0]).global_position
		var inside: Vector3 = db.vec3_from_array(db.get_location(spec[1])["ship_position"])
		var drawn := false
		for ln: Array in canvas.LINKS:
			if ln[0].distance_to(Vector2(door.z, door.y)) < 0.3 and absf(ln[1].y - inside.y) < 0.1 and absf(ln[1].x - inside.z) < 9.0:
				drawn = true
		suite._assert(drawn, "Map draws the way in from %s" % spec[0])

	# Deck counts agree with the "Decks" that the records give for the same trips.
	for spec in [["boat_deck", "second_class", "3 down (Boat Deck → C-Deck)"], ["second_class", "boat_deck", "3 up (C-Deck → Boat Deck)"],
			["promenade", "cafe_parisien", "1 down (A-Deck → B-Deck)"], ["bridge", "boat_deck", "none, same deck (Boat Deck)"],
			["boat_deck", "boiler_room", "not counted, as the tank top has no deck letter  ·  about 26 m down"],
			["crows_nest", "boat_deck", "not counted, as the foremast lookout has no deck letter  ·  about 10 m down"]]:
		var said: String = dmap._decks_travelled(dmap._where_visitor_is(db.get_location(spec[0])), db.get_location(spec[1]))
		suite._assert(said == spec[2], "Decks travelled, %s to %s: %s" % [spec[0], spec[1], said])

	# Click every pin with a real mouse event, then open the map again on arrival.
	for loc: Dictionary in db.get_all_locations():
		var id: String = loc["id"]
		await _open(suite, main)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = canvas.get_global_transform_with_canvas() * canvas._pin_rects[id].get_center()
		click.global_position = click.position
		suite.root.push_input(click, true)
		click = click.duplicate()
		click.pressed = false
		suite.root.push_input(click, true)
		var spawn: Vector3 = db.vec3_from_array(loc["spawn_position"])
		var room_id: String = id if loc["zone_type"] == "interior" else ""
		var there := false
		for _i in 600:
			there = not dmap.visible and not imgr.is_transferring and state.current_zone_id == id and imgr.active_interior_id == room_id \
				and main.player.global_position.distance_to(spawn) < 0.2
			if there:
				break
			await suite.physics_frame
		suite._assert(there, "Clicking the %s pin travels there" % id)
		await _open(suite, main)
		suite._assert(canvas.current_zone_id == id and canvas.here_spot == Vector2.INF and str(loc["name"]) in dmap._status_label.text, "Map marks %s from inside it" % id)
		dmap.close_map()

	for spec in SECOND_SPACES:
		await imgr.travel_to_location(spec[0], false, true)
		await imgr.travel_within_interior(spec[1], "", "", true)
		await _open(suite, main)
		suite._assert(canvas.current_zone_id == spec[0] and canvas.here_spot.distance_to(spec[3]) < 0.05 and spec[2] in dmap._status_label.text,
			"Map marks %s, and the spot below it, from the %s" % [spec[0], spec[2]])
		var covered: Array = canvas._label_rects.keys().filter(func(id: String) -> bool: return canvas._label_rects[id].intersects(canvas._here_rect()))
		suite._assert(covered.is_empty(), "No label covers the visitor's spot in the %s %s" % [spec[2], covered])
		var back: String = dmap._decks_travelled(dmap._where_visitor_is(db.get_location(spec[0])), db.get_location("boat_deck"))
		suite._assert(back == ("5 up (E-Deck → Boat Deck)" if spec[0] == "second_class" else "6 up (F-Deck → Boat Deck)"), "Decks travelled from the %s: %s" % [spec[2], back])
		await main.camera_rig.enter_orbit(true)
		await _open(suite, main)
		suite._assert(canvas.here_spot.distance_to(spec[3]) < 0.05, "Map still marks the %s during orbit" % spec[2])
		dmap.close_map()
		await main.camera_rig.exit_orbit(true)
	await imgr.travel_to_location("boat_deck", false, true)


func _open(suite: SceneTree, main: Node) -> void:
	main._open_map_panel()
	for _i in 4:
		await suite.process_frame
