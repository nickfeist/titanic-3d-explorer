extends "res://tests/benchmark_m2c.gd"

## Milestone 3 places at the shipping settings: a full turn from every VIEWS position in
## tests/m3/, by day and night, on deck and in rooms.
##   python3 tests/export_benchmark.py --driver benchmark_m3.gd
##   build/visual-review/Benchmark.app/Contents/MacOS/<binary> -- --only=<file name in tests/m3/>
## With no installed export template, see --pack-only in export_benchmark.py.
## Take both locks, the GPU's first. Rooms are timed at the door too, as in benchmark_m2c.gd.
## The view lists are read from the repository, not the build. If they are not found, add
## --spaces=/full/path/to/tests/m3.


func _find_folder() -> String:
	var older := super()
	return older.get_base_dir().path_join("m3") if older else ""


func _label() -> String:
	return "M3"


func _space(id: String, spec: Dictionary) -> void:
	var place: Dictionary = get_node("/root/FactDatabase").get_location(spec["LOCATION"])
	if place.get("zone_type", "") == "interior":
		await super(id, {"ARRIVAL": &"", "SPACE": ""}.merged(spec, true))
		return
	_check(await main.interior_manager.travel_to_location(spec["LOCATION"], false, true), "Could not reach " + id)
	player.set_physics_process(false)
	for night in [false, true]:
		state.set_night(night, false)
		await get_tree().create_timer(1.6).timeout
		for view in spec["VIEWS"]:
			player.global_position = view[1]
			player.set_look_angles(0.0, deg_to_rad(view[3]))
			await get_tree().create_timer(0.4).timeout
			await _sample("%s %s %s turn" % [id, view[0], "night" if night else "day"], 3.0, "turn")
	player.set_physics_process(true)
	state.set_night(false, false)
