extends RefCounted

## Looks at the worst faults found by tools/blender/find_clipping.py, and checks its report.
## After a repair, the same views show whether the fault is gone. See docs/milestone-4/CLIPPING.md.

## The most faults of each sort the report may list. Lower them after a repair; never raise them.
const LIMITS := {"cut": 4, "float": 17, "twin": 0, "flicker": 68}
## Repaired in parts G2, G5 and G6. None may come back.
const REPAIRED: Array[String] = ["casing/funnel", "casing/funnel pipe", "funnel pipe", "lifebuoy",
	"lifebuoy/railing", "lifebuoy/window", "deckhouse/lifebuoy", "lifebuoy/superstructure", "bench/source bench", "bench", "bench/lifebuoy", "source bench", "deck chair",
	"deck fitting/railing", "deck chair/white fitting", "cowl vent/deck chair", "cowl vent/stay", "telegraph", "bollards", "fairlead", "cowl vent/mushroom vent",
	"mushroom vent/white fitting", "crane jib/crane jib", "joinery/mast", "bollards/source bench",
	"davit/railing", "lifeboat/railing", "promenade column/railing", "railing/stay", "railing", "bollards/railing", "lamp/railing", "joinery", "deck fitting", "lamp", "coiled hawser", "mushroom vent", "teak fitting",
	"davit/lifeboat", "lifeboat", "boat lashing", "boat falls/bridge", "bridge/davit", "boat falls/joinery", "deck/lifeboat", "boat cover/davit"]

const LOCATION := "boat_deck"
const REPORT := "res://docs/milestone-4/clipping.json"
## The first is at eye level, for the test that visitors can stand there. The rest are free cameras.
const VIEWS := [
	["00_cutter_from_deck", Vector3(8.1, 18.08, -62.5), 319, 0],
	{"name": "01_funnel4_pipes", "from": Vector3(2.6, 21.6, 53.6), "to": Vector3(0.0, 20.6, 50.4)},
	{"name": "02_funnel4_bench", "from": Vector3(7.2, 19.3, 48.2), "to": Vector3(4.7, 18.1, 46.5)},
	{"name": "03_skylight_bench", "from": Vector3(7.9, 19.3, 21.2), "to": Vector3(5.5, 18.1, 19.5)},
	{"name": "04_buoy_bow", "from": Vector3(7.6, 15.0, -94.9), "to": Vector3(8.45, 14.2, -96.45)},
	{"name": "05_buoy_stern", "from": Vector3(8.2, 17.9, 126.4), "to": Vector3(6.9, 17.2, 124.88)},
	{"name": "06_buoy_window", "from": Vector3(11.2, 16.9, -56.9), "to": Vector3(9.55, 16.6, -58.0)},
	{"name": "07_boat_cover", "from": Vector3(15.6, 20.9, 56.6), "to": Vector3(13.2, 19.4, 59.0)},
	{"name": "08_boat_rail", "from": Vector3(14.6, 20.3, -66.6), "to": Vector3(12.1, 19.0, -68.6)},
	{"name": "09_davit_boat", "from": Vector3(9.6, 21.6, -64.6), "to": Vector3(12.0, 19.3, -67.0)},
	{"name": "10_davit_rail", "from": Vector3(15.8, 19.4, 44.6), "to": Vector3(13.95, 18.1, 46.4)},
	{"name": "11_davit_deck", "from": Vector3(16.2, 18.2, 53.2), "to": Vector3(14.0, 17.6, 54.9)},
	{"name": "12_chair_vent", "from": Vector3(5.4, 19.4, 0.6), "to": Vector3(7.6, 18.2, 2.3)},
	{"name": "13_vent_vent", "from": Vector3(6.4, 19.5, -14.2), "to": Vector3(8.4, 18.6, -16.1)},
	{"name": "14_fitting_rail_bow", "from": Vector3(1.8, 16.8, -120.2), "to": Vector3(3.7, 15.6, -122.0)},
	{"name": "15_fitting_edge_bow", "from": Vector3(5.6, 16.4, -127.4), "to": Vector3(3.0, 15.3, -125.0)},
	{"name": "16_funnel4_front_pipes", "from": Vector3(3.0, 21.8, 39.4), "to": Vector3(0.6, 20.2, 42.5)},
	{"name": "17_falls_bridge", "from": Vector3(12.3, 20.2, -72.2), "to": Vector3(10.2, 20.7, -74.0)},
	{"name": "18_buoy_off_wall", "from": Vector3(10.4, 16.7, -22.4), "to": Vector3(9.2, 16.3, -24.0)},
	{"name": "19_lamp_rail", "from": Vector3(12.4, 19.2, 72.6), "to": Vector3(13.76, 18.6, 74.0)},
	{"name": "20_crane_jibs", "from": Vector3(0.4, 14.2, -83.4), "to": Vector3(3.2, 16.6, -88.0)},
	{"name": "21_boat_float", "from": Vector3(9.8, 20.2, -67.6), "to": Vector3(11.6, 19.4, -69.0)},
	{"name": "22_stern_bench_bollard", "from": Vector3(8.4, 14.4, 106.6), "to": Vector3(10.4, 13.1, 107.9)},
	{"name": "23_terrace_joint", "from": Vector3(3.4, 16.5, 76.4), "to": Vector3(2.1, 14.94, 74.2)},
	{"name": "24_nest_boards", "from": Vector3(1.2, 30.2, -88.4), "to": Vector3(0.1, 28.45, -89.8)},
	{"name": "25_nest_ladder_steps", "from": Vector3(5.4, 12.2, -88.6), "to": Vector3(3.1, 11.0, -90.5)},
	{"name": "26_chairs", "from": Vector3(6.0, 19.4, 60.4), "to": Vector3(7.9, 18.1, 62.6)},
	{"name": "27_exhaust_float", "from": Vector3(2.4, 21.6, -17.4), "to": Vector3(0.4, 20.5, -20.0)},
	{"name": "28_column_rail", "from": Vector3(12.4, 16.0, 54.4), "to": Vector3(13.93, 15.4, 55.77)},
	{"name": "29_forecastle_side", "from": Vector3(-6.4, 14.6, -92.2), "to": Vector3(-9.1, 13.4, -94.5)},
	{"name": "30_bridge_front", "from": Vector3(2.6, 20.0, -79.4), "to": Vector3(0.0, 18.5, -76.7)},
	{"name": "31_gym_wall", "from": Vector3(0.4, 19.6, -32.2), "to": Vector3(2.4, 19.1, -33.6)},
	{"name": "33_funnel4_above", "from": Vector3(9.0, 28.0, 56.5), "to": Vector3(0.0, 20.4, 46.4)},
	{"name": "34_funnel4_side", "from": Vector3(8.6, 19.5, 38.6), "to": Vector3(1.0, 20.6, 46.0)},
	{"name": "35_funnel4_port", "from": Vector3(-9.6, 19.4, 54.5), "to": Vector3(-1.0, 20.4, 46.4)},
	{"name": "36_funnel4_ladder", "from": Vector3(1.3, 21.3, 52.0), "to": Vector3(0.0, 20.4, 50.3)},
	{"name": "37_funnel4_flange", "from": Vector3(1.6, 21.3, 41.3), "to": Vector3(0.5, 20.4, 42.5)},
	{"name": "38_funnel2_front", "from": Vector3(-5.6, 19.3, -31.6), "to": Vector3(0.0, 20.2, -28.0)},
	{"name": "39_funnel2_above", "from": Vector3(8.0, 27.5, -33.5), "to": Vector3(0.0, 20.4, -25.5)},
	{"name": "40_funnel3_above", "from": Vector3(-9.0, 27.0, 19.5), "to": Vector3(0.0, 20.4, 11.0)},
	{"name": "41_funnel1_above", "from": Vector3(6.0, 25.0, -51.5), "to": Vector3(0.0, 21.0, -56.5)},
	{"name": "42_buoy_bow_rail", "from": Vector3(6.9, 15.2, -99.6), "to": Vector3(8.3, 14.35, -98.8)},
	{"name": "43_buoy_dock_rail", "from": Vector3(5.6, 17.9, 123.6), "to": Vector3(6.6, 17.1, 124.8)},
	{"name": "44_buoy_wall", "from": Vector3(10.6, 16.9, -56.0), "to": Vector3(9.55, 16.6, -57.1)},
	{"name": "45_capstans", "from": Vector3(1.8, 16.9, -115.4), "to": Vector3(4.0, 15.2, -118.2)},
	{"name": "46_capstan_aft", "from": Vector3(3.2, 16.2, -109.4), "to": Vector3(5.0, 14.9, -112.0)},
	{"name": "47_deck_pipe", "from": Vector3(1.2, 16.5, -124.2), "to": Vector3(2.4, 15.4, -125.7)},
	{"name": "48_crane_tip", "from": Vector3(0.0, 17.6, -86.0), "to": Vector3(1.6, 16.9, -87.8)},
	{"name": "49_cranes_aft", "from": Vector3(-7.4, 15.5, 90.5), "to": Vector3(0.5, 15.0, 96.0)},
	{"name": "50_nest_floor", "from": Vector3(0.75, 30.3, -89.2), "to": Vector3(-0.1, 28.45, -90.0)},
	{"name": "32_forecastle_lamp", "from": Vector3(5.6, 14.9, -105.0), "to": Vector3(6.8, 14.3, -106.0)},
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
	for sort: String in LIMITS:
		suite._assert(listed[sort] <= LIMITS[sort], "The ship has no more parts of the sort '%s' than after the repairs: %d of %d" % [sort, listed[sort], LIMITS[sort]])
	var back: Array[String] = []
	for fault: Dictionary in (report["faults"] if counts else []):
		var kinds := "/".join(PackedStringArray(fault["kinds"]))
		if kinds in REPAIRED and fault["sort"] != "flicker":
			back.append("%s %s at %s" % [fault["sort"], kinds, fault["place"]])
	suite._assert(back.is_empty(), "Nothing repaired has come back: funnels, life preservers, benches, capstans, chairs and cranes %s" % [back])
