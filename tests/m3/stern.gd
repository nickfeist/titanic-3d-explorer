extends RefCounted

## Checks and review cameras for the "stern" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const Builder := preload("res://scripts/world/deck_collider_builder.gd")
const LOCATION := "stern"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(4.5, 13.15, 113.5), 172, -4],
	["over_the_well", Vector3(3.4, 12.87, 105.6), 12, -14],
	["wake", Vector3(0.6, 13.85, 130.6), 188, -16],
	["from_the_well", Vector3(6.6, 9.8, 95.5), 168, 8],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["well to poop, starboard", [Vector3(6.8, 9.8, 95.5), Vector3(9.6, 9.8, 96.4), Vector3(9.6, 12.85, 104.6), Vector3(5.0, 13.0, 108.5), Vector3(4.5, 13.1, 113.5)]],
	["well to poop, port", [Vector3(-6.8, 9.8, 95.5), Vector3(-9.6, 9.8, 96.4), Vector3(-9.6, 12.85, 104.6), Vector3(-5.0, 13.0, 108.5), Vector3(-4.5, 13.1, 113.5)]],
	["poop to the stern rail", [Vector3(3.0, 13.1, 113.5), Vector3(3.0, 13.5, 122.0), Vector3(0.2, 13.75, 129.8)]],
	["across the poop", [Vector3(-7.5, 12.95, 107.5), Vector3(7.5, 12.95, 107.5)]],
]
const STORIES := ["stern_third_class_deck", "stern_propellers"]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	for id: String in STORIES:
		await Story.check_story(suite, main, id)
	await Story.check_marker(suite, main, null, "stern_third_class_deck_marker", LOCATION, Vector3(2.8, 12.87, 105.4), ROUTES, "stern_third_class_deck")
	await Story.check_marker(suite, main, null, "stern_propellers_marker", LOCATION, Vector3(0.6, 13.8, 130.6), ROUTES, "stern_propellers")
	_check_propeller_camera(suite, main)
	_check_propeller_figures(suite)


## The view of the propeller story goes over the rail, outside the hull and above the sea.
func _check_propeller_camera(suite: SceneTree, main: Node) -> void:
	var hotspot := main.ship_root.find_child("stern_propellers_marker", true, false) as Node3D
	var from := Vector3(0.6, 15.45, 130.6)
	var to: Vector3 = main.ship_root.to_local(hotspot.get_camera_pose_position())
	var clear := to.y > 5.0
	for i in 101:
		var at := from.lerp(to, i / 100.0)
		# The teak rail is about 1.1 m above the deck, along the edge of the hull.
		if at.z < 134.4 and absf(at.x) < _half_beam(at.z) + 0.3:
			clear = clear and at.y > 13.96 + 1.15
	suite._assert(clear, "The propeller view passes over the rail, clear of the hull and the sea")


static func _half_beam(z: float) -> float:
	return Builder._interp_curve(Builder.STERN_HALF_BEAM, z)


## The story, its photographs and its drawings must not disagree about the blades.
func _check_propeller_figures(suite: SceneTree) -> void:
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact("stern_propellers")
	var chart := FileAccess.get_file_as_string("res://assets/media/blueprints/centre_propeller_blades.svg")
	suite._assert(chart.contains("16 ft 6 in, four blades") and chart.contains("17 ft, three blades")
		and fact["body"].contains("centre propeller of 17 feet, with three blades") and fact["body"].contains("16 feet 6 inches, with four"),
		"The blades and sizes are the same in the story and its chart")
	suite._assert(fact["body"].contains("modelled with four") and fact["summary"].contains("model has four"), "The story says that this model's four blades are probably wrong")


func capture(tool: SceneTree, main: Node, _space: Node3D, time: String) -> void:
	await preload("res://tests/m3/grand_staircase.gd").capture_stories(tool, main, main.ship_root, time, STORIES)
