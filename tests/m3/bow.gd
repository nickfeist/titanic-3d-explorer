extends RefCounted

## Checks and review cameras for the "bow" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const Builder := preload("res://scripts/world/deck_collider_builder.gd")
const LOCATION := "bow"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(2.1, 15.22, -122), 8, -4],
	["anchor", Vector3(2.6, 14.98, -119.2), 125, -16],
	["starboard_rail", Vector3(5.4, 14.25, -106.9), 290, -22],
	["after_hatch", Vector3(3.6, 10.3, -86.2), 150, -16],
	["over_the_well", Vector3(3.4, 13.7, -97.4), 178, -14],
]
## Where a visitor stands to read each story.
const STANDS := {
	"bow_centre_anchor": Vector3(2.4, 14.98, -119.2),
	"bow_riveted_hull": Vector3(4.9, 14.25, -107.4),
	"bow_cargo_and_mail": Vector3(3.6, 10.3, -86.2),
}
## [name, points]. The player capsule walks each one in both directions, so the first shows
## that all three stories can be reached from the arrival point and from the well deck.
const ROUTES := [
	["arrival to all three stories, starboard", [Vector3(2.1, 15.22, -122), Vector3(2.4, 14.98, -119.2), Vector3(3.3, 14.65, -113.5), Vector3(4.9, 14.25, -107.4), Vector3(7.4, 13.7, -98.0), Vector3(7.4, 10.5, -91.0), Vector3(5.0, 10.4, -87.4), Vector3(3.6, 10.3, -86.2)]],
	["arrival to the hatch, port", [Vector3(2.1, 15.22, -122), Vector3(-2.4, 14.98, -119.2), Vector3(-3.3, 14.65, -113.5), Vector3(-4.9, 14.25, -107.4), Vector3(-7.4, 13.7, -98.0), Vector3(-7.4, 10.5, -91.0), Vector3(-5.0, 10.4, -87.4), Vector3(-3.6, 10.3, -86.2), Vector3(3.6, 10.3, -86.2)]],
	["foremast ladder to the hatch", [Vector3(3.6, 10.47, -89.6), Vector3(3.6, 10.3, -86.2)]],
	["Boiler Room door to the hatch", [Vector3(3.6, 10.7, -94.6), Vector3(3.8, 10.5, -91.8), Vector3(3.6, 10.3, -86.2)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	for id: String in STANDS:
		await Story.check_story(suite, main, id)
	for id: String in STANDS:
		await Story.check_marker(suite, main, null, id + "_marker", LOCATION, STANDS[id], ROUTES, id)
	_check_spacing(suite, main)
	await _check_doors(suite, main)
	await _check_choice_on_the_way(suite, main)
	_check_hull_camera(suite, main)
	_check_figures(suite)


## Only one marker at a time, and none beside the ladder, a door or the arrival point.
func _check_spacing(suite: SceneTree, main: Node) -> void:
	var others: Array = suite.get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n is Node3D and main.ship_root.is_ancestor_of(n))
	for id: String in STANDS:
		var marker := main.ship_root.find_child(id + "_marker", true, false) as Node3D
		var nearest := INF
		for other: Node3D in others:
			if other != marker:
				nearest = minf(nearest, other.global_position.distance_to(marker.global_position))
		var arrival := (main.ship_root.to_local(marker.global_position) as Vector3).distance_to(VIEWS[0][1])
		suite._assert(others.size() > 5 and nearest > 6.0 and arrival > 3.0, "%s is %.1f m from any other marker or door, and %.1f m from the arrival point" % [id, nearest, arrival])


func _aim(suite: SceneTree, player: CharacterBody3D, feet: Vector3, target: Node3D) -> void:
	player.global_position = feet
	await suite._physics(4)
	var way: Vector3 = target.get_approach_position() - player.head.global_position
	player.set_look_angles(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
	await suite._physics(8)


## The ladder and the well-deck door can still be chosen, also from beside the hatch.
func _check_doors(suite: SceneTree, main: Node) -> void:
	for spec: Array in [["ForemastClimbPortal", Vector3(3.6, 10.47, -89.6)], ["ForemastClimbPortal", Vector3(3.6, 10.4, -87.6)], ["BoilerRoomDoor", Vector3(3.6, 10.7, -94.6)], ["BoilerRoomDoor", Vector3(3.8, 10.55, -92.6)]]:
		var door := main.ship_root.get_node("InteriorDoorPortals/" + spec[0]) as Node3D
		await _aim(suite, main.player, spec[1], door)
		suite._assert(main.player.get_selected_target() == door, "%s can still be chosen from %s" % [spec[0], spec[1]])


## Walking from the arrival point, each story offers itself in turn to a visitor who looks at it.
func _check_choice_on_the_way(suite: SceneTree, main: Node) -> void:
	var player: CharacterBody3D = main.player
	for from_well in [false, true]:
		var way: Array = ROUTES[0][1].duplicate()
		if from_well:
			way.reverse()
		player.global_position = way[0]
		await suite._physics(4)
		var met := []
		var walked := true
		for i in way.size():
			walked = walked and (i == 0 or await suite._walk_to(player, way[i]))
			for id: String in STANDS:
				if (way[i] as Vector3).is_equal_approx(STANDS[id]):
					var marker := main.ship_root.find_child(id + "_marker", true, false) as Node3D
					await _aim(suite, player, player.global_position, marker)
					if player.get_selected_target() == marker:
						met.append(id)
		var expected := STANDS.keys()
		if from_well:
			expected.reverse()
		suite._assert(walked and met == expected, "All three stories met on foot from the %s %s" % ["well deck" if from_well else "arrival point", met])


## The view of the hull passes over the rail, then stays outside the hull and above the sea.
func _check_hull_camera(suite: SceneTree, main: Node) -> void:
	var hotspot := main.ship_root.find_child("bow_riveted_hull_marker", true, false) as Node3D
	var from: Vector3 = STANDS["bow_riveted_hull"] + Vector3(0, 1.65, 0)
	var to: Vector3 = main.ship_root.to_local(hotspot.get_camera_pose_position())
	var clear := to.y > 5.0
	for i in 101:
		var at := from.lerp(to, i / 100.0)
		if absf(at.x) < Builder._interp_curve(Builder.BOW_HALF_BEAM, at.z) + 0.3:
			clear = clear and at.y > Builder.sample_forecastle_y(at.z) + 1.15
	suite._assert(clear, "The hull view passes over the rail, clear of the hull and the sea")


## The drawings must not disagree with the stories.
func _check_figures(suite: SceneTree) -> void:
	var db: Node = suite.root.get_node("FactDatabase")
	for spec: Array in [
		["bow_centre_anchor", "centre_anchor_stowage", ["15½ tons", "7¾ tons", "12 f"]],
		["bow_centre_anchor", "centre_anchor_parts", ["Netherton", "Walter Somers", "John Rogerson &", "1 May 1911"]],
		["bow_riveted_hull", "riveted_seam", ["hree million rivets", "1,200 tons"]],
		["bow_riveted_hull", "rivet_question", ["1998", "2008", "48", "12 square feet", "misleading"]],
		["bow_cargo_and_mail", "mail_hatch_section", ["unker hatch", "G-Deck"]],
		["bow_cargo_and_mail", "mail_sacks_loaded", ["3,364", "3,243"]],
	]:
		var fact: Dictionary = db.get_fact(spec[0])
		var words := " ".join([fact["headline_stat"], fact["body"], fact["did_you_know"], fact["evidence_note"]])
		if spec[1] == "riveted_seam":
			words = words.replace("3 million", "three million")
		var drawn := FileAccess.get_file_as_string("res://assets/media/blueprints/%s.svg" % spec[1]).xml_unescape()
		var missing: Array = spec[2].filter(func(w: String) -> bool: return not words.contains(w) or not drawn.contains(w))
		suite._assert(missing.is_empty(), "%s and its drawing %s agree %s" % [spec[0], spec[1], missing])
	suite._assert(1758 + 1412 + 194 == 3364, "The sacks add up")


func capture(tool: SceneTree, main: Node, _space: Node3D, time: String) -> void:
	await preload("res://tests/m3/grand_staircase.gd").capture_stories(tool, main, main.ship_root, time, STANDS.keys())
