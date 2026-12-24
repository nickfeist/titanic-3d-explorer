extends "res://tests/benchmark_m15.gd"

## Milestone 2C spaces at the shipping settings: first entry, then a full turn from
## every VIEWS position in tests/m2c/<space_id>.gd, by day and night.
## Build it, then run it from the repository, for all spaces or one:
##   python3 tests/export_benchmark.py --driver benchmark_m2c.gd
##   build/visual-review/Benchmark.app/Contents/MacOS/<binary> -- --only=<space_id>
## Add --entries to time only the doors.
## The view lists are read from the repository, not the build, so changing a view needs
## no new export. If they are not found, add --spaces=/full/path/to/tests/m2c.


func _run() -> void:
	var only := ""
	var folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--spaces="):
			folder = arg.trim_prefix("--spaces=")
	var spaces := _read_spaces(folder if folder else _find_folder())
	_check(not failed, "Some spaces could not be read, so this run is incomplete")
	if spaces.is_empty() or (only and not spaces.has(only)):
		push_error("No space '%s'. Found %s" % [only, spaces.keys()])
		get_tree().quit(2)
		return
	_setup()
	main.interior_manager.transfer_failed.connect(func(message: String) -> void: _check(false, message))
	await get_tree().create_timer(1.0).timeout
	for id: String in spaces:
		if only in ["", id]:
			await _space(id, spaces[id])
	await _finish(_label())


func _label() -> String:
	return "M2C"


func _pipelines() -> int:
	var count := 0
	for kind in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		count += int(Performance.get_monitor(kind))
	return count


func _find_folder() -> String:
	for start in [OS.get_executable_path().get_base_dir(), OS.get_environment("PWD")]:
		var at: String = start
		while at.length() > 1:
			if DirAccess.dir_exists_absolute(at.path_join("tests/m2c")):
				return at.path_join("tests/m2c")
			at = at.get_base_dir()
	return ""


func _read_spaces(folder: String) -> Dictionary:
	print("Views from ", folder)
	var out := {}
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd"):
			continue
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(folder.path_join(file)).replace("res://" + "tests/", "res://benchmark/")
		if script.reload() != OK:
			push_error("Could not read " + file)
			failed = true
			continue
		var consts := script.get_script_constant_map()
		if consts.has("VIEWS"):
			out[file.get_basename()] = consts
	return out


func _space(id: String, spec: Dictionary) -> void:
	var imgr: Node = main.interior_manager
	for attempt in ["First", "Second"]:
		var worst := 0.0
		var covered := 0.0
		var compiled := _pipelines()
		var last := Time.get_ticks_usec()
		var start := last
		imgr.travel_to_location(spec["LOCATION"], true, false)
		while imgr.is_transferring:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			if (now - last) * 0.001 > worst:
				worst = (now - last) * 0.001
				covered = imgr._fade_rect.color.a
			last = now
		print("%s entry to %s: %.0f ms including fades, longest frame %.1f ms with the screen %.0f%% covered, %d pipelines compiled" % [
			attempt, spec["LOCATION"], (last - start) * 0.001, worst, covered * 100.0, _pipelines() - compiled])
		if attempt == "First":
			await imgr.exit_current_interior(false, true)
			await get_tree().create_timer(0.5).timeout
	if "--entries" in OS.get_cmdline_user_args():
		await imgr.exit_current_interior(false, true)
		return
	if spec["ARRIVAL"] != &"":
		await imgr.travel_within_interior(spec["ARRIVAL"], "", "", true)
	_check(imgr.active_space != null and spec["SPACE"] in ["", imgr.active_space.name], "Could not reach " + id)
	if imgr.active_space == null:
		return
	player.set_physics_process(false)
	for night in [false, true]:
		state.set_night(night, false)
		await get_tree().create_timer(1.6).timeout
		for view in spec["VIEWS"]:
			player.global_position = imgr.active_space.to_global(view[1])
			player.set_look_angles(0.0, deg_to_rad(view[3]))
			await get_tree().create_timer(0.4).timeout
			await _sample("%s %s %s turn" % [id, view[0], "night" if night else "day"], 3.0, "turn")
	player.set_physics_process(true)
	await imgr.exit_current_interior(false, true)
	state.set_night(false, false)
