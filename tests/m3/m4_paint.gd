extends RefCounted

## Painted steel: the hull, the white upperworks and the funnels.

const LOCATION := "bow"
const VIEWS := [
	{"name": "hull_bow_close", "from": Vector3(17.0, 9.0, -117.0), "to": Vector3(5.5, 8.0, -106.0), "fov": 55.0},
	{"name": "hull_amidships", "orbit": [82.0, 5.0, 75.0]},
	{"name": "title_bow", "from": Vector3(26.0, 9.0, -170.0), "to": Vector3(0.0, 13.0, -110.0), "fov": 40.0},
	{"name": "stern_name", "from": Vector3(24.0, 9.0, 146.0), "to": Vector3(4.0, 9.5, 122.0), "fov": 50.0},
	{"name": "waterline", "from": Vector3(20.5, 3.2, -30.0), "to": Vector3(14.0, 2.4, -39.0), "fov": 55.0},
	{"name": "house_wall", "from": Vector3(6.8, 19.3, -22.0), "to": Vector3(5.4, 19.2, -23.0), "fov": 60.0},
	{"name": "funnel_close", "from": Vector3(6.0, 24.0, -20.0), "to": Vector3(2.0, 26.0, -24.0), "fov": 60.0},
	{"name": "funnel_whole", "from": Vector3(30.0, 30.0, -40.0), "to": Vector3(0.0, 32.0, -24.0), "fov": 48.0},
	{"name": "well_bulkhead", "from": Vector3(3.5, 11.8, -87.0), "to": Vector3(3.0, 12.2, -81.0), "fov": 65.0},
]

var suite: SceneTree
var main: Node


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
