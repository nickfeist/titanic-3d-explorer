extends RefCounted

## Milestone 4, part 05: the ship in the water. Bow wave, wash along the plates, wake and spray.

const LOCATION := "stern"
const VIEWS := [
	{"name": "stem", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
	{"name": "bow_wave", "from": Vector3(21, 6, -148), "to": Vector3(6, 0.5, -124), "fov": 50.0},
	{"name": "boat_deck_side", "from": Vector3(15.2, 19.8, -40), "to": Vector3(18.5, 0, -80), "fov": 65.0},
	{"name": "promenade_down", "from": Vector3(14.6, 16.4, -8), "to": Vector3(16.0, 0, -5), "fov": 65.0},
	{"name": "poop_rail", "from": Vector3(1.5, 18.1, 133.2), "to": Vector3(3, 0, 165), "fov": 70.0},
	{"name": "wake_high", "orbit": [40.0, 32.0, 330.0]},
	{"name": "wake_low", "orbit": [12.0, 3.0, 260.0]},
	["crows_nest_aft", Vector3(0.9, 28.47, -88.9), 200, -12],
	{"name": "beam", "orbit": [90.0, 9.0, 170.0]},
]


func check(_suite: SceneTree, _main: Node, _space: Node3D) -> void:
	pass
