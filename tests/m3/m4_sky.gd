extends RefCounted

const LOCATION := "bow"
const VIEWS := [
	["over_bow", Vector3(2.1, 15.22, -122.0), 12, 10],
	["stern_sun", Vector3(3.2, 16.52, 123.97), 212, 14],
	["funnel_up", Vector3(6.8, 17.86, 71.0), 14, 52],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 300, 2],
	{"name": "orbit_stern", "orbit": [48.0, 4.0, 205.0]},
	{"name": "orbit_port_bow", "orbit": [228.0, 5.0, 225.0]},
	{"name": "title_bow", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
]


func check(_suite: SceneTree, _main: Node, _space: Node3D) -> void:
	pass
