extends RefCounted

## The three 2C doors on deck and the Swimming Bath's, their lamps, and the walkways round the second-class
## entrance house. There is no LOCATION here, so only check() runs, out on deck.

## [portal, door lamps]
const DOORS := {
	"SecondClassDoor": ["SecondClassDoorLampForward", "SecondClassDoorLampAft"],
	"ThirdClassDoor": ["ThirdClassDoorLamp"],
	"BoilerRoomDoor": ["BoilerRoomDoorLamp"],
	"SwimmingBathDoor": ["SwimmingBathDoorLamp"],
}
const ROOMS := {"SecondClassDoor": "second_class", "ThirdClassDoor": "third_class", "BoilerRoomDoor": "boiler_room", "SwimmingBathDoor": "swimming_bath"}
## The door in the model, where it was there before its portal.
const DRAWN := {"SwimmingBathDoor": "EntranceHouseAftDoor"}


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var imgr: Node = main.interior_manager
	var player: CharacterBody3D = main.player
	var state: Node = suite.root.get_node("GameState")
	var db: Node = suite.root.get_node("FactDatabase")
	var ship: Node3D = main.get_node("ShipRoot")
	await imgr.travel_to_location("boat_deck", false, true)

	for id: String in DOORS:
		var portal: Node3D = ship.get_node("InteriorDoorPortals/" + id)
		# The plaque must sit just proud of the door's dark plate, not inside the door.
		var panel: Node3D = ship.get_node("ExteriorVisualSlot").find_child(DRAWN.get(id, id), true, false)
		suite._assert(panel != null, "%s can be seen on deck" % id)
		var lamps: Array = DOORS[id].map(func(n: String) -> Node: return ship.get_node("NightLightingRig/" + n))
		state.set_night(true, false)
		var lit: bool = lamps.all(func(l: OmniLight3D) -> bool: return l.visible and not l.shadow_enabled and l.global_position.distance_to(portal.global_position) < 3.0)
		state.set_night(false, false)
		suite._assert(lit and lamps.all(func(l: OmniLight3D) -> bool: return not l.visible), "%s lamps light it at night only" % id)

		var loc: Dictionary = db.get_location(ROOMS[id])
		var back: Vector3 = db.vec3_from_array(loc["exit_return_position"])
		suite._assert(imgr._find_clear_pose(back, loc["exit_return_yaw_deg"], 1) == back, "%s return position is clear" % id)
		player.global_position = back
		await suite._physics(4)
		var way := portal.global_position - back
		await suite._walk(player, rad_to_deg(atan2(-way.x, -way.z)), 90)
		var gap: float = suite._flat_distance(player, portal)
		suite._assert(gap > 0.25 and gap < 0.65 and player.is_on_floor(), "%s stops the visitor %.2f m away" % [id, gap])

	# Both walkways beside the house and the ways across its ends, in both directions.
	var decks: GDScript = load("res://scripts/world/deck_collider_builder.gd")
	var lanes := []
	for x in [-5.4, -3.35, 3.35, 5.4]:
		lanes.append([Vector2(x, 59.5), Vector2(x, 73.8)])
	for z in [61.8, 72.6]:
		lanes.append([Vector2(-5.4, z), Vector2(5.4, z)])
	var troubles: Array[String] = []
	for lane: Array in lanes:
		for ends: Array in [lane, [lane[1], lane[0]]]:
			var from: Vector2 = ends[0]
			var to: Vector2 = ends[1]
			player.global_position = Vector3(from.x, decks.sample_boat_deck_y(from.y) + 0.03, from.y)
			player.velocity = Vector3.ZERO
			player.set_look_angles(atan2(from.x - to.x, from.y - to.y), 0.0)
			await suite._physics(6)
			var off := 0.0
			var drop := 0.0
			var left := from.distance_to(to)
			Input.action_press("move_forward")
			for _i in int(from.distance_to(to) / 4.4 * 60.0) + 14: # A few frames to spare.
				await suite.physics_frame
				var at := Vector2(player.global_position.x, player.global_position.z)
				off = maxf(off, at.distance_to(Geometry2D.get_closest_point_to_segment_uncapped(at, from, to)))
				drop = maxf(drop, absf(player.global_position.y - decks.sample_boat_deck_y(at.y)))
				left = (to - at).dot((to - from).normalized())
				if left <= 0.0:
					break
			Input.action_release("move_forward")
			await suite._physics(8)
			if left > 0.0 or off > 0.05 or drop > 0.03:
				troubles.append("%s to %s: %.2f m short, %.2f m aside, %.2f m off the deck" % [from, to, left, off, drop])
	suite._assert(troubles.is_empty(), "All six lanes round the second-class house are clear %s" % [troubles])

	for spec in [[Vector2(5, 64), 90.0, 2.95], [Vector2(-5, 67), -90.0, -2.95], [Vector2(0, 61), 180.0, 62.95], [Vector2(0, 73), 0.0, 71.05]]:
		player.global_position = Vector3(spec[0].x, decks.sample_boat_deck_y(spec[0].y) + 0.03, spec[0].y)
		await suite._physics(4)
		await suite._walk(player, spec[1], 90)
		var along: float = player.global_position.x if absf(spec[1]) == 90.0 else player.global_position.z
		suite._assert(absf(along - spec[2]) > 0.3 and absf(along - spec[2]) < 0.42, "House wall stops a visitor coming from %s (%.2f m)" % [spec[0], absf(along - spec[2])])
