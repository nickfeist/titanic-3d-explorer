extends RefCounted

## Looks at the worst faults found by tools/blender/find_clipping.py, and checks its report.
## After a repair, the same views show whether the fault is gone. See docs/milestone-4/CLIPPING.md.

const LOCATION := "boat_deck"
const REPORT := "res://docs/milestone-4/clipping.json"
const VIEWS := [
	{"name": "01_funnel4_pipes", "from": Vector3(2.6, 21.6, 53.6), "to": Vector3(0.0, 20.6, 50.4)},
	{"name": "02_funnel4_bench", "from": Vector3(7.2, 19.3, 48.2), "to": Vector3(4.7, 18.1, 46.5)},
	{"name": "03_skylight_bench", "from": Vector3(7.9, 19.3, 21.2), "to": Vector3(5.5, 18.1, 19.5)},
	{"name": "04_buoy_bow", "from": Vector3(7.6, 15.0, -94.9), "to": Vector3(8.45, 14.2, -96.45)},
	{"name": "05_buoy_stern", "from": Vector3(8.2, 17.9, 126.4), "to": Vector3(6.9, 17.2, 124.88)},
	{"name": "06_buoy_window", "from": Vector3(11.2, 16.9, -56.9), "to": Vector3(9.55, 16.6, -58.0)},
	{"name": "07_boat_cover", "from": Vector3(15.6, 20.9, 56.6), "to": Vector3(13.2, 19.4, 59.0)},
	{"name": "08_boat_rail", "from": Vector3(14.6, 20.3, -66.6), "to": Vector3(12.1, 19.0, -68.6)},
	{"name": "09_davit_boat", "from": Vector3(10.6, 19.9, -65.4), "to": Vector3(12.0, 19.1, -67.0)},
	{"name": "10_davit_rail", "from": Vector3(12.2, 18.9, 44.8), "to": Vector3(13.95, 18.0, 46.4)},
	{"name": "11_davit_deck", "from": Vector3(16.2, 18.2, 53.2), "to": Vector3(14.0, 17.6, 54.9)},
	{"name": "12_chair_vent", "from": Vector3(5.4, 19.4, 0.6), "to": Vector3(7.6, 18.2, 2.3)},
	{"name": "13_vent_vent", "from": Vector3(6.4, 19.5, -14.2), "to": Vector3(8.4, 18.6, -16.1)},
	{"name": "14_fitting_rail_bow", "from": Vector3(1.8, 16.8, -120.2), "to": Vector3(3.7, 15.6, -122.0)},
	{"name": "15_fitting_deck_bow", "from": Vector3(1.0, 16.6, -123.4), "to": Vector3(3.0, 15.3, -125.0)},
	{"name": "16_funnel1_pipe", "from": Vector3(3.2, 22.6, -66.0), "to": Vector3(0.6, 20.9, -63.4)},
	{"name": "17_falls_bridge", "from": Vector3(12.3, 20.2, -72.2), "to": Vector3(10.2, 20.7, -74.0)},
	{"name": "18_vent_wall", "from": Vector3(7.0, 19.3, 36.4), "to": Vector3(9.05, 17.9, 38.4)},
	{"name": "19_lamp_rail", "from": Vector3(12.4, 19.2, 72.6), "to": Vector3(13.76, 18.6, 74.0)},
	{"name": "20_crane_iron", "from": Vector3(5.0, 15.8, -85.2), "to": Vector3(2.8, 15.0, -87.4)},
	{"name": "21_boat_float", "from": Vector3(9.8, 20.2, -67.6), "to": Vector3(11.6, 19.4, -69.0)},
	{"name": "22_skylight", "from": Vector3(6.6, 21.4, 25.2), "to": Vector3(0.0, 18.7, 20.0)},
	{"name": "23_terrace_joint", "from": Vector3(3.4, 16.5, 76.4), "to": Vector3(2.1, 14.94, 74.2)},
	{"name": "24_nest_boards", "from": Vector3(1.2, 30.2, -88.4), "to": Vector3(0.1, 28.45, -89.8)},
	{"name": "25_crane", "from": Vector3(8.2, 13.4, -91.0), "to": Vector3(5.2, 13.6, -94.0)},
	{"name": "26_chairs", "from": Vector3(6.0, 19.4, 60.4), "to": Vector3(7.9, 18.1, 62.6)},
	{"name": "27_exhaust_float", "from": Vector3(2.4, 21.6, -17.4), "to": Vector3(0.4, 20.5, -20.0)},
	{"name": "28_a_deck_bench", "from": Vector3(11.4, 15.9, -46.4), "to": Vector3(9.85, 15.2, -48.0)},
]


func check(suite: SceneTree, _main: Node, _space: Node3D) -> void:
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(REPORT))
	var counts: Dictionary = report.get("counts", {}) if report is Dictionary else {}
	var listed := {"cut": 0, "float": 0, "twin": 0, "flicker": 0}
	for fault: Dictionary in (report["faults"] if counts else []):
		listed[fault["sort"]] += 1
	var same := not counts.is_empty()
	for sort: String in listed:
		same = same and int(counts.get(sort, -1)) == listed[sort]
	suite._assert(same and int(counts.get("total", 0)) == report["faults"].size(),
		"The clipping report is present and its counts match its list %s" % [counts])
