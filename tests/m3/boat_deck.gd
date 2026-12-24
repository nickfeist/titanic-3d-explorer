extends RefCounted

## Checks and review cameras for the "boat_deck" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "boat_deck"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(8.1, 18.08, -62.5), 18, -4],
	["gymnasium", Vector3(12.6, 17.75, -29.8), 22, 0],
	["second_funnel", Vector3(1.0, 17.78, -40.4), 175, 50],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["round the gymnasium", [Vector3(6.4, 17.8, -45.5), Vector3(6.6, 17.8, -40.85), Vector3(1.0, 17.8, -40.85), Vector3(1.0, 17.75, -29.35), Vector3(12.4, 17.75, -29.35), Vector3(12.4, 17.78, -39.0)]],
	["past the second funnel", [Vector3(12.4, 17.75, -29.35), Vector3(9.0, 17.75, -26.0), Vector3(10.4, 17.72, -19.0), Vector3(10.4, 17.72, -12.0)]],
	["forward to the davits", [Vector3(6.4, 17.8, -45.5), Vector3(6.4, 17.9, -50.8), Vector3(7.9, 18.0, -53.2), Vector3(8.1, 18.08, -62.5)]],
]
const STORIES := ["boat_deck_whistle", "boat_deck_gymnasium"]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await Story.check_story(suite, main, "welin_davits_lifeboats")
	for id: String in STORIES:
		await Story.check_story(suite, main, id)
	await Story.check_marker(suite, main, null, "boat_deck_whistle_marker", LOCATION, Vector3(-2.2, 17.75, -31.4), ROUTES, "boat_deck_whistle")
	await Story.check_marker(suite, main, null, "boat_deck_gymnasium_marker", LOCATION, Vector3(12.6, 17.75, -30.8), ROUTES, "boat_deck_gymnasium")
	await _check_davits_marker(suite, main)
	_check_spacing(suite, main)
	_check_lifeboats(suite)


## The new markers must not take the aim away from the davits.
func _check_davits_marker(suite: SceneTree, main: Node) -> void:
	var player: CharacterBody3D = main.player
	var davits := main.ship_root.find_child("WelinDavitsHotspot", true, false) as Node3D
	player.global_position = Vector3(7.2, 18.08, -60.6)
	await suite._physics(4)
	var way: Vector3 = davits.get_approach_position() - player.head.global_position
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)
	suite._assert(player.get_selected_target() == davits, "The davits can still be aimed at")


## Only one marker at a time, no door within reach, and Funnel 4 left clear for its cutaway.
func _check_spacing(suite: SceneTree, main: Node) -> void:
	var others: Array = suite.get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n is Node3D and main.ship_root.is_ancestor_of(n))
	for id: String in STORIES:
		var marker := main.ship_root.find_child(id + "_marker", true, false) as Node3D
		var nearest := INF
		for other: Node3D in others:
			if other != marker:
				nearest = minf(nearest, other.global_position.distance_to(marker.global_position))
		suite._assert(others.size() > 5 and nearest > 6.0, "%s is %.1f m from any other marker or door" % [id, nearest])
		suite._assert(marker.global_position.z < 30.0, "%s leaves the deck beside Funnel 4 clear" % id)


## The inquiry's figures, in the story and in its chart.
func _check_lifeboats(suite: SceneTree) -> void:
	suite._assert(14 * 65 + 2 * 40 + 4 * 47 == 1178 and 14 + 2 + 4 == 20 and roundi(9625 / 10.0 - 0.5) == 962, "The boats add up to 1,178 places")
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact("welin_davits_lifeboats")
	var chart := FileAccess.get_file_as_string("res://assets/media/blueprints/welin_davit_schematic.svg")
	for text: String in [fact["body"], chart]:
		suite._assert(["962", "1,178", "2,201", "3,547", "32", "48", "64"].all(func(n: String) -> bool: return text.contains(n)) and not text.contains("2,224"),
			"The lifeboat figures are complete, and use the inquiry's count of people")


func capture(tool: SceneTree, main: Node, _space: Node3D, time: String) -> void:
	await preload("res://tests/m3/grand_staircase.gd").capture_stories(tool, main, main.ship_root, time, STORIES + ["welin_davits_lifeboats"])
