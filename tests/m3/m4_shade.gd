extends RefCounted

## The baked light around the ship: shade under cover, and light sent back by teak and paint.

const LOCATION := "bow"
const VIEWS := [
	["00_promenade", Vector3(11.8, 14.80, -8.0), 172, -3],
	["01_promenade_ceiling", Vector3(11.2, 14.80, 22.0), 20, 24],
	{"name": "02_under_boat", "from": Vector3(9.8, 18.5, 34.0), "to": Vector3(12.6, 17.9, 39.0), "fov": 60.0},
	["03_well_corner", Vector3(5.2, 10.3, -86.0), 215, 2],
	["04_docking_bridge", Vector3(2.5, 13.35, 118.0), 190, 8],
	["05_person_shade", Vector3(11.6, 14.79, -3.6), 324, -4],
	["06_person_sun", Vector3(9.4, 17.68, 28.2), 197, 1],
	{"name": "07_boat_deck_above", "from": Vector3(20.0, 34.0, -30.0), "to": Vector3(8.0, 18.0, -52.0), "fov": 55.0},
	{"name": "08_orbit", "orbit": [48.0, 12.0, 205.0]},
]
