extends RefCounted

## Checks and review cameras for the "grand_staircase" content set. Positions are metres from this space's own origin.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const LOCATION := "grand_staircase"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(4.3, 2.93, 0), 90, -4],
	["dome", Vector3(2.6, 2.93, 3.4), 38, 14],
	["foyer", Vector3(1.2, 0.05, 6.2), -4, 2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["boat deck gallery", [Vector3(4.3, 2.93, 0), Vector3(4.3, 2.93, 3.3), Vector3(-4.3, 2.93, 3.3), Vector3(-4.3, 2.93, 0)]],
	["starboard flights", [Vector3(1, 0.05, 6), Vector3(1, 1.9, -3.1), Vector3(2.65, 1.9, -3.1), Vector3(2.65, 2.93, 0), Vector3(4.3, 2.93, 0)]],
	["port flights", [Vector3(-1, 0.05, 6), Vector3(-1, 1.9, -3.1), Vector3(-2.65, 1.9, -3.1), Vector3(-2.65, 2.93, 0), Vector3(-4.3, 2.93, 0)]],
]
## Philip Franklin's figures, US Senate inquiry, day 3. Dollars, Southampton to New York.
const FARES := {"first": 125, "second": 66, "third": 40}


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	for id: String in ["staircase_clock", "staircase_glass_dome", "staircase_first_class_access"]:
		await Story.check_story(suite, main, id)
	await Story.check_marker(suite, main, space, "staircase_glass_dome_marker", LOCATION, Vector3(1.6, 2.93, 2.9), ROUTES, "staircase_glass_dome")
	await Story.check_marker(suite, main, space, "staircase_first_class_access_marker", LOCATION, Vector3(2.0, 0.05, 3.7), ROUTES, "staircase_first_class_access")
	_check_flights(suite, space)
	await _check_clock_marker(suite, main, space)
	_check_fares(suite)


## check_marker() measures from the routes. This measures from the steps themselves.
func _check_flights(suite: SceneTree, space: Node3D) -> void:
	# x and z of the lower flight, and of the two upper ones.
	var flights := [Rect2(-1.85, -2.6, 3.7, 3.4), Rect2(1.95, -2.8, 1.4, 1.8), Rect2(-3.35, -2.8, 1.4, 1.8)]
	for id: String in ["staircase_glass_dome", "staircase_first_class_access"]:
		var at := space.to_local((space.find_child(id + "_marker", true, false) as Node3D).get_approach_position())
		var gap := INF
		for flight: Rect2 in flights:
			var spot := Vector2(at.x, at.z)
			gap = minf(gap, spot.distance_to(spot.clamp(flight.position, flight.end)))
		suite._assert(gap > 0.6, "%s is clear of the flights (%.2f m)" % [id, gap])


## The new markers must not take the aim away from the clock.
func _check_clock_marker(suite: SceneTree, main: Node, space: Node3D) -> void:
	var player: CharacterBody3D = main.player
	var clock := space.find_child("StaircaseClockHotspot", true, false) as Node3D
	for stand: Vector3 in [Vector3(2.65, 2.93, -0.2), Vector3(0.6, 1.9, -1.9)]:
		player.global_position = space.to_global(stand)
		await suite._physics(4)
		var way: Vector3 = clock.get_approach_position() - player.head.global_position
		player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
		await suite._physics(8)
		suite._assert(player.get_selected_target() == clock, "The clock can still be aimed at from %s" % stand)


func _check_fares(suite: SceneTree) -> void:
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact("staircase_first_class_access")
	var chart := FileAccess.get_file_as_string("res://assets/media/blueprints/lowest_fares.svg")
	var same := true
	for id: String in FARES:
		for text: String in [fact["headline_stat"], fact["body"], fact["archival_alt"], chart]:
			same = same and text.contains("$%d" % FARES[id])
	suite._assert(same, "The three fares are the same in the story, its headline, its description and its chart")
	var words: String = fact["body"] + fact["summary"] + fact["evidence_note"] + chart
	suite._assert(not words.contains("£") and fact["body"].contains("Southampton to New York") and fact["body"].contains("April 1912")
		and fact["evidence_note"].contains("American dollars"), "The fares state their route, date and currency, and mix in no British price")
	suite._assert(FARES["first"] / 66.0 > 1.8 and FARES["first"] / 66.0 < 2.0 and absf(FARES["first"] / 40.0 - 3.0) < 0.2, "First class cost nearly twice second and about three times third")


func capture(tool: SceneTree, main: Node, space: Node3D, time: String) -> void:
	await capture_stories(tool, main, space, time, ["staircase_clock", "staircase_glass_dome", "staircase_first_class_access"])


## Each story as its marker opens it: the first picture, then each drawing. By day
## also at the largest text size, scrolled to the end. Also used by second_class.gd.
static func capture_stories(tool: SceneTree, main: Node, space: Node3D, time: String, ids: Array) -> void:
	var state: Node = tool.root.get_node("GameState")
	var panel: Control = main.dossier_panel
	for id: String in ids:
		var hotspot := space.find_child(id + "_marker", true, false) as Node3D
		for size: float in ([1.0, 1.3] if time == "day" else [1.0]):
			state.set_setting("text_scale", size, false)
			# With reduced motion the view stays where the visitor stands.
			state.set_setting("reduced_motion", false, false)
			main._open_dossier_for_fact(id, hotspot)
			state.set_setting("reduced_motion", true, false)
			await tool.create_timer(0.6).timeout
			for n in panel._items.size():
				if n == 0 or panel._items[n]["kind"] != "photo":
					await tool._settle(16)
					await tool._capture("%s_%s_%d_%d" % [id, time, roundi(size * 100), n])
				panel._step_picture(1)
			if hotspot != null and size == 1.0:
				panel.hide()
				await tool._settle(16)
				await tool._capture("%s_%s_focus" % [id, time])
				panel.show()
			panel.close_dossier()
			await tool._settle(4)
	state.set_setting("text_scale", 1.0, false)
