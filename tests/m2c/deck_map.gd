extends RefCounted

## The Chart as a map: real positions, the ship below the waterline, the ways into the rooms,
## readable names at every size, and travel with the mouse. There is no LOCATION here, so only
## check() runs, out on deck.

## [place, arrival marker of the second space, name and deck in the line at the top, where it is in the ship]
const SECOND_SPACES := [
	["second_class", &"StateroomArrival", "Stateroom, E-Deck", Vector3(10, 3.6, 75)],
	["third_class", &"CabinArrival", "Cabin, F-Deck", Vector3(10.35, 1.7, 100)],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var state: Node = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var imgr: Node = main.interior_manager
	var dmap: PanelContainer = main.deck_map
	var canvas: Control = dmap._drawing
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
		for id: String in db.get_all_locations().map(func(l: Dictionary) -> String: return l["id"]):
			if not canvas._label_rects.has(id):
				clashes.append("no name for " + id)
				continue
			# The names of a row stand in the order of their places, so that no two leaders cross.
			for other: String in canvas._label_rects:
				if (id in canvas.BELOW) == (other in canvas.BELOW) and canvas._pin_rects[id].position.x < canvas._pin_rects[other].position.x \
						and canvas._label_rects[id].position.x > canvas._label_rects[other].position.x:
					clashes.append("%s and %s are the wrong way round" % [id, other])
		suite._assert(boxes.size() == db.get_all_locations().size() * 2 and clashes.is_empty(), "Map pins and labels are clear of each other %s %s" % [label, clashes])
		var screen: Rect2 = suite.root.get_visible_rect()
		var sheet: Rect2 = dmap._sheet.get_global_rect()
		suite._assert(screen.encloses(dmap.get_global_rect()) and screen.encloses(sheet) and screen.encloses(canvas.get_global_rect()) and not sheet.intersects(canvas.get_global_rect())
			and dmap._sheet._foot.get_global_rect().end.y <= sheet.end.y + 1.0, "The chart fits %s (%s in %s)" % [label, canvas.size, screen.size])
		dmap.close_map()
	suite.root.size = window
	state.set_setting("text_scale", text_scale, false)

	# Real positions, with the scale read from the drawing itself.
	await _open(suite, main)
	var sea: float = canvas._map_ship(0.0, 0.0).y
	var per_m: float = (canvas._map_ship(0.0, -10.0).y - sea) / 10.0
	var along_m: float = canvas._map_ship(1.0, 0.0).x - canvas._map_ship(0.0, 0.0).x
	suite._assert(along_m < 0.0 and is_equal_approx(-along_m, per_m), "The bow is at the right, and the scale is the same both ways")
	var astray: Array[String] = []
	for loc: Dictionary in db.get_all_locations():
		var at: Vector2 = canvas._pin_rects[loc["id"]].get_center()
		var pos: Vector3 = db.vec3_from_array(loc["ship_position"])
		if absf((sea - at.y) / per_m - pos.y) > 0.05 or absf((at.x - canvas._map_ship(0.0, 0.0).x) / along_m - pos.z) > 0.05:
			astray.append(loc["id"])
	suite._assert(astray.is_empty(), "Every pin is at its real position %s" % [astray])
	var tank: Vector2 = canvas._pin_rects["boiler_room"].get_center()
	suite._assert(tank.y > sea + 20.0 and tank.y < canvas._map_ship(0.0, -10.54).y and tank.x > canvas.size.x * 0.7,
		"Boiler Room 6 is below the waterline, above the keel and near the bow")
	var pins_below: Array = canvas._pin_rects.keys().filter(func(id: String) -> bool: return canvas._pin_rects[id].get_center().y > sea)
	suite._assert(pins_below == ["boiler_room"], "Only Boiler Room 6 is below the waterline %s" % [pins_below])
	dmap.close_map()

	# The passages drawn on the map start at the real doors.
	var portals: Node = main.get_node("ShipRoot/InteriorDoorPortals")
	for spec in [["SecondClassDoor", "second_class"], ["ThirdClassDoor", "third_class"], ["BoilerRoomDoor", "boiler_room"], ["SwimmingBathDoor", "swimming_bath"]]:
		var door: Vector3 = portals.get_node(spec[0]).global_position
		var inside: Vector3 = db.vec3_from_array(db.get_location(spec[1])["ship_position"])
		var drawn := false
		for ln: Array in canvas.LINKS:
			if ln[0].distance_to(Vector2(door.z, door.y)) < 0.3 and absf(ln[1].y - inside.y) < 0.1 and absf(ln[1].x - inside.z) < 9.0:
				drawn = true
		suite._assert(drawn, "Map draws the way in from %s" % spec[0])

	# Deck counts agree with the "Decks" that the records give for the same trips.
	for spec in [["boat_deck", "second_class", "3 decks down from here, on C-Deck."], ["second_class", "boat_deck", "3 decks up from here, on the Boat Deck."],
			["boat_deck", "swimming_bath", "6 decks down from here, on F-Deck."], ["promenade", "cafe_parisien", "1 deck down from here, on B-Deck."], ["bridge", "boat_deck", "On the same deck as you."],
			["boat_deck", "boiler_room", "About 26 metres down from here. The tank top has no deck letter."],
			["crows_nest", "boat_deck", "About 10 metres down from here. The foremast lookout has no deck letter."]]:
		var said: String = dmap._decks_travelled(dmap._where_visitor_is(db.get_location(spec[0])), db.get_location(spec[1]))
		suite._assert(said == spec[2], "Decks travelled, %s to %s: %s" % [spec[0], spec[1], said])

	# Click every pin with a real mouse event, then open the map again on arrival.
	for loc: Dictionary in db.get_all_locations():
		var id: String = loc["id"]
		await _open(suite, main)
		await _click(suite, canvas.get_global_transform_with_canvas() * canvas._pin_rects[id].get_center())
		suite._assert(dmap.visible and canvas.chosen_zone == id and dmap._sheet.zone == id, "Clicking the mark of %s chooses it" % id)
		await _click(suite, dmap._sheet.plate.get_global_rect().get_center())
		var spawn: Vector3 = db.vec3_from_array(loc["spawn_position"])
		var room_id: String = id if loc["zone_type"] == "interior" else ""
		var there: bool = await suite._until(func() -> bool:
			return not dmap.visible and not imgr.is_transferring and state.current_zone_id == id and imgr.active_interior_id == room_id \
				and main.player.global_position.distance_to(spawn) < 0.2)
		suite._assert(there, "Travel Here then goes to %s" % id)
		await _open(suite, main)
		suite._assert(canvas.current_zone_id == id and canvas.here_at.distance_to(db.vec3_from_array(loc["ship_position"])) < 14.0 and (str(loc["name"]) in dmap._where.text or {"second_class": "Library, C-Deck", "third_class": "General Room, C-Deck"}.get(id, "-") in dmap._where.text), "Map marks %s from inside it" % id)
		dmap.close_map()

	for spec in SECOND_SPACES:
		await imgr.travel_to_location(spec[0], false, true)
		await imgr.travel_within_interior(spec[1], "", "", true)
		await _open(suite, main)
		suite._assert(canvas.current_zone_id == spec[0] and canvas.here_at.distance_to(spec[3]) < 4.0 and spec[2] in dmap._where.text,
			"Map marks %s, and the spot below it, from the %s" % [spec[0], spec[2]])
		var spot := Rect2(canvas._map_ship(canvas.here_at.z, canvas.here_at.y) - Vector2(8, 8), Vector2(16, 16))
		var covered: Array = canvas._label_rects.keys().filter(func(id: String) -> bool: return canvas._label_rects[id].intersects(spot))
		suite._assert(covered.is_empty(), "No name covers the visitor's spot in the %s %s" % [spec[2], covered])
		var back: String = dmap._decks_travelled(dmap._where_visitor_is(db.get_location(spec[0])), db.get_location("boat_deck"))
		suite._assert(back == ("5 decks up from here, on the Boat Deck." if spec[0] == "second_class" else "6 decks up from here, on the Boat Deck."), "Decks travelled from the %s: %s" % [spec[2], back])
		await main.camera_rig.enter_orbit(true)
		await _open(suite, main)
		suite._assert(canvas.here_at.distance_to(spec[3]) < 4.0, "Map still marks the %s during orbit" % spec[2])
		dmap.close_map()
		await main.camera_rig.exit_orbit(true)
	await imgr.travel_to_location("boat_deck", false, true)


func _open(suite: SceneTree, main: Node) -> void:
	main._open_map_panel()
	for _i in 4:
		await suite.process_frame


func _click(suite: SceneTree, at: Vector2) -> void:
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		suite.root.push_input(click, true)
	for _i in 3:
		await suite.process_frame
