extends RefCounted

## Checks and review cameras for the "bridge" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "bridge"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(4.6, 18.42, -74.3), 75, -4],
	["watch", Vector3(8.0, 18.42, -74.3), -35, -2],
	["wheelhouse_port", Vector3(-6.6, 18.42, -74.6), -80, -2],
	["port_wing", Vector3(-9.3, 18.42, -75.2), -84, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["across the bridge", [Vector3(7.4, 18.42, -74.0), Vector3(5.4, 18.42, -73.6), Vector3(5.4, 18.45, -76.04), Vector3(-5.0, 18.45, -76.04), Vector3(-6.6, 18.42, -74.4)]],
	["boat deck to the bridge, starboard", [Vector3(7.6, 18.3, -66.0), Vector3(7.4, 18.42, -74.0)]],
	["boat deck to the bridge, port", [Vector3(-7.6, 18.3, -66.0), Vector3(-7.4, 18.42, -74.0)]],
]
const TELEGRAPH := "BridgeTelegraphHotspot"
const WHEEL := "bridge_steering_gear_marker"
const WATCH := "bridge_captain_and_watch_marker"
## [marker, feet positions from which it must be the one chosen].
const AIMS := [
	[TELEGRAPH, [Vector3(5.4, 18.42, -74.2), Vector3(5.3, 18.42, -75.6), Vector3(7.2, 18.42, -73.6), Vector3(8.0, 18.42, -75.2)]],
	[WATCH, [Vector3(8.4, 18.42, -74.6), Vector3(7.2, 18.42, -75.4), Vector3(5.4, 18.42, -74.2), Vector3(9.8, 18.42, -74.9)]],
	[WHEEL, [Vector3(-6.0, 18.42, -74.6), Vector3(-5.2, 18.42, -73.2), Vector3(-5.4, 18.45, -75.9), Vector3(-8.0, 18.42, -73.4)]],
	# The nearest doors. The first two are on A-Deck, straight below the wings.
	["ADeckScreenPortal_Stbd_In", [Vector3(10.45, 15.56, -75.5), Vector3(11.2, 15.56, -74.6)]],
	["ADeckScreenPortal_Port_In", [Vector3(-10.45, 15.56, -75.5), Vector3(-11.2, 15.56, -74.6)]],
	["BoatToADeckShortcut_Stbd", [Vector3(3.5, 17.9, -51.8)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	for id: String in ["bridge_engine_telegraphs", "bridge_captain_and_watch", "bridge_steering_gear"]:
		await Story.check_story(suite, main, id)
	await Story.check_marker(suite, main, null, WATCH, LOCATION, Vector3(8.4, 18.42, -74.6), ROUTES, "bridge_captain_and_watch")
	await Story.check_marker(suite, main, null, WHEEL, LOCATION, Vector3(-6.0, 18.42, -74.6), ROUTES, "bridge_steering_gear")
	for row: Array in AIMS:
		for stand: Vector3 in row[1]:
			await check_aim(suite, main, row[0], stand)
	_check_spacing(suite, main)
	_check_testimony(suite, main)


## From `stand`, looking straight at a marker chooses it. It is checked twice: from a fresh
## look, and after first looking at each other marker or door within reach, because the
## player keeps the last choice a little longer.
static func check_aim(suite: SceneTree, main: Node, marker: String, stand: Vector3) -> void:
	var player: CharacterBody3D = main.player
	var hotspot := main.ship_root.find_child(marker, true, false) as Node3D
	player.global_position = main.ship_root.to_global(stand)
	player.velocity = Vector3.ZERO
	await suite._physics(4)
	var rivals: Array = suite.get_nodes_in_group("interactable").filter(func(n: Node) -> bool:
		return n is Node3D and n != hotspot and main.ship_root.is_ancestor_of(n) and _aim_point(n).distance_to(player.head.global_position) < 8.0)
	var right := true
	for first: Node3D in [null] + rivals:
		if first != null:
			_look(player, _aim_point(first))
			await suite._physics(8)
		_look(player, _aim_point(hotspot))
		await suite._physics(8)
		right = right and player.get_selected_target() == hotspot
	suite._assert(right and player.is_on_floor(), "%s is chosen from %s, with %d others near" % [marker, stand, rivals.size()])


static func _aim_point(n: Node3D) -> Vector3:
	return n.get_approach_position() if n.has_method("get_approach_position") else n.global_position


static func _look(player: CharacterBody3D, at: Vector3) -> void:
	var way: Vector3 = at - player.head.global_position
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))


func _check_spacing(suite: SceneTree, main: Node) -> void:
	# Doors on A-Deck are left out here, because the deck hides them. AIMS covers those.
	for marker: String in [WHEEL, WATCH]:
		var at := (main.ship_root.find_child(marker, true, false) as Node3D).global_position
		var nearest := INF
		for other: Node in suite.get_nodes_in_group("interactable"):
			if other is Node3D and main.ship_root.is_ancestor_of(other) and other.name != marker and absf((other as Node3D).global_position.y - at.y) < 2.5:
				nearest = minf(nearest, (other as Node3D).global_position.distance_to(at))
		suite._assert(nearest > 4.5, "%s is %.1f m from any other marker or door on this deck" % [marker, nearest])


## The stories, their drawings and the telegraph's own panel must agree.
func _check_testimony(suite: SceneTree, main: Node) -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	var telegraph: String = db.get_fact("bridge_engine_telegraphs")["body"]
	var orders: Array = (main.ship_root.find_child("BridgeEngineTelegraph", true, false).get_script() as GDScript).get_script_constant_map()["ORDERS"]
	suite._assert(orders[3]["label"] == "STOP" and str(orders[3]["reply"]).contains("red STOP lamps") and telegraph.contains("red light that meant stop"), "Stop shows a red light in the panel and in the story")
	suite._assert(orders[0]["label"] == "FULL ASTERN" and telegraph.contains("\"Stop. Full speed astern.\""), "The demonstration gives the orders that the inquiry's report gives")
	var steering: Dictionary = db.get_fact("bridge_steering_gear")
	var chart := FileAccess.get_file_as_string("res://assets/media/blueprints/helm_order_1912.svg")
	suite._assert(str(steering["summary"]).contains("turned her bow to port") and chart.contains("the bow turns to port") and chart.contains("22.5") and str(steering["body"]).contains("22.5"), "The helm order turns the bow to port in the story and its drawing")
	suite._assert(str(steering["body"]).contains("nothing inside its wheelhouse"), "The story says that this model has no wheel")
	var watch: Dictionary = db.get_fact("bridge_captain_and_watch")
	var rota := FileAccess.get_file_as_string("res://assets/media/blueprints/bridge_watch_rota.svg")
	suite._assert(["Wilde", "Lightoller", "Murdoch", "2 to 6", "6 to 10", "10 to 2"].all(func(n: String) -> bool: return rota.contains(n) and str(watch["headline_stat"]).contains(n)), "The officers' hours are the same in the story and its chart")


func capture(tool: SceneTree, main: Node, _space: Node3D, time: String) -> void:
	await preload("res://tests/m3/grand_staircase.gd").capture_stories(tool, main, main.ship_root, time, ["bridge_captain_and_watch", "bridge_steering_gear", "bridge_engine_telegraphs"])
