extends RefCounted

## Checks and review cameras for the "promenade" content set. Positions are ship coordinates.
## Only this set's feature needs to edit this file.

const Story := preload("res://tests/m2c/story_markers.gd")
const Aim := preload("res://tests/m3/bridge.gd")
const LOCATION := "promenade"
const ID := "promenade_glass_screen"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["arrival", Vector3(11.8, 14.8, -14), 180, -4],
	["screen_end", Vector3(11.4, 14.8, -15.6), -18, -2],
	["inside_looking_aft", Vector3(11.4, 14.85, -24), 197, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["past the end of the screen", [Vector3(11.8, 14.8, -8), Vector3(11.8, 14.8, -14), Vector3(11.6, 14.85, -24), Vector3(11.6, 14.95, -36)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). `space` is null on deck.
## For each new story, call Story.check_story() and Story.check_marker().
func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	await Story.check_story(suite, main, ID)
	await Story.check_marker(suite, main, null, ID + "_marker", LOCATION, Vector3(11.9, 14.8, -16.8), ROUTES, ID)
	for stand: Vector3 in [Vector3(11.8, 14.8, -15), Vector3(10.6, 14.8, -18.5), Vector3(11.6, 14.85, -22.5)]:
		await Aim.check_aim(suite, main, ID + "_marker", stand)
	_check_text(suite)


## The motive stays unconfirmed, and the length is the same in the story and its drawing.
func _check_text(suite: SceneTree) -> void:
	var fact: Dictionary = suite.root.get_node("FactDatabase").get_fact(ID)
	var chart := FileAccess.get_file_as_string("res://assets/media/blueprints/a_deck_screen_side.svg")
	suite._assert(fact["body"].contains("192 feet") and chart.contains("192 ft"), "The screen is 192 feet long in the story and its drawing")
	suite._assert(fact["body"].contains("It is often said") and fact["body"].contains("could not confirm either"), "The story says that the reason for the screen is not confirmed")
	suite._assert(fact["body"].contains("only from outside"), "The story says where this model shows the windows")


func capture(tool: SceneTree, main: Node, _space: Node3D, time: String) -> void:
	await preload("res://tests/m3/grand_staircase.gd").capture_stories(tool, main, main.ship_root, time, [ID])
