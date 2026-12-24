extends RefCounted

## Milestone 4, part 03: the night sky of 14 April 1912.

const LOCATION := "bow"
const VIEWS := [
	["funnel_up", Vector3(6.8, 17.86, 71.0), 14, 40],
	["over_bow", Vector3(2.1, 15.22, -122.0), 8, 12],
	["north", Vector3(8.1, 18.08, -62.5), -94, 32],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 12, 3],
	{"name": "orbit_low", "orbit": [132.0, 3.0, 205.0]},
	["stern", Vector3(3.2, 16.52, 123.97), 190, 8],
	{"name": "title_bow", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
]
