extends RefCounted

## The ship's windows and portholes seen from outside.

const LOCATION := "bow"
const Windows := preload("res://scripts/world/finishes/windows.gd")
const Table := preload("res://tools/windows/build_window_table.gd")
const VIEWS := [
	{"name": "prom_1m", "from": Vector3(10.0, 16.35, 5.3), "to": Vector3(8.93, 16.2, 4.8), "fov": 60.0},
	{"name": "prom_1m_aft", "from": Vector3(10.0, 16.35, 6.3), "to": Vector3(8.93, 16.2, 4.8), "fov": 60.0},
	["prom_row", Vector3(10.6, 14.75, 24.0), 12, 1],
	{"name": "house", "from": Vector3(8.2, 19.6, -59.6), "to": Vector3(6.55, 19.3, -60.3), "fov": 60.0},
	{"name": "wheelhouse", "from": Vector3(1.6, 20.0, -78.6), "to": Vector3(0.6, 19.95, -75.5), "fov": 55.0},
	{"name": "portholes", "from": Vector3(16.3, 7.9, -69.0), "to": Vector3(12.4, 7.65, -67.7), "fov": 34.0},
	{"name": "bow_front", "from": Vector3(6.0, 15.6, -93.0), "to": Vector3(2.0, 15.6, -78.0), "fov": 60.0},
	{"name": "dome", "from": Vector3(6.4, 23.6, -51.0), "to": Vector3(0.0, 21.4, -45.6), "fov": 55.0},
	{"name": "side", "orbit": [78.0, 5.0, 95.0]},
]
