extends RefCounted

## Milestone 4, part 01: the sea. Pictures by day and night, and what a picture cannot show.

const LOCATION := "bow"
const VIEWS := [
	["bow_rail", Vector3(5.4, 14.25, -106.9), 312, -4],
	{"name": "side_down", "from": Vector3(15.2, 19.8, -40), "to": Vector3(19.5, 0, -80), "fov": 65.0},
	["stern_sun", Vector3(3.2, 16.52, 123.97), 212, -6],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 4, -8],
	{"name": "orbit_low", "orbit": [120.0, 2.0, 190.0]},
	{"name": "orbit_high", "orbit": [60.0, 42.0, 335.0]},
	{"name": "title_bow", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
]

var suite: SceneTree
var main: Node


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene

