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
		for view: Variant in spec["VIEWS"]:
			if view is Dictionary:
				await _camera_view(id, view, "night" if night else "day")
				continue
			player.global_position = view[1]
			player.set_look_angles(0.0, deg_to_rad(view[3]))
			await get_tree().create_timer(0.4).timeout
			await _sample("%s %s %s turn" % [id, view[0], "night" if night else "day"], 3.0, "turn")
	player.set_physics_process(true)
	state.set_night(false, false)


## Orbit views make a full circle. Free cameras stand still.
func _camera_view(id: String, view: Dictionary, time: String) -> void:
	var rig: Node = main.camera_rig
	var label := "%s %s %s" % [id, view["name"], time]
	if view.has("orbit"):
		await rig.enter_orbit(true)
		main.orbit_rig.yaw_deg = view["orbit"][0]
		main.orbit_rig.pitch_deg = view["orbit"][1]
		main.orbit_rig.distance = view["orbit"][2]
		main.orbit_rig._update_transform()
		await get_tree().create_timer(0.4).timeout
		await _sample(label + " orbit", 3.0, "orbit")
		await rig.exit_orbit(true)
		return
	var camera: Camera3D = rig._inspect_cam
	camera.cull_mask = 1
	camera.fov = view.get("fov", 50.0)
	camera.look_at_from_position(view["from"], view["to"])
	rig._set_single_camera(camera)
	await get_tree().create_timer(0.4).timeout
	await _sample(label + " fixed", 2.0)
	camera.fov = 75.0
	rig._set_single_camera(rig._player_cam)
