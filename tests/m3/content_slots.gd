extends RefCounted

## Checks for the shared content sets, slots and saves that every story feature relies on.


func check(suite: SceneTree, _main: Node, _space: Node3D) -> void:
	_check_relaunch(suite)


## Start a second game on a save that is already on disk, as a returning player does.
## It has its own data folder, so no real save is read or written.
func _check_relaunch(suite: SceneTree) -> void:
	var home := OS.get_temp_dir().path_join("titanic_launch_%d" % OS.get_process_id())
	var was := OS.get_environment("HOME")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	var first := _launch()
	var path := str(first.get("path", ""))
	var isolated := path.begins_with(home)
	suite._assert(isolated and first["facts"] == [], "A first launch in an empty folder starts with no discoveries")
	if isolated:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"version": 1, "discovered_facts": ["third_class_piano", "retired_fact", "marconi_ice_warnings"],
			"active_route_id": "follow_a_message", "active_route_stop": 1, "last_safe_waypoint": "stern", "is_night": true}))
		file.close()
		var again := _launch()
		suite._assert(again.get("facts") == ["third_class_piano", "marconi_ice_warnings"], "Discoveries survive a relaunch %s" % [again])
		suite._assert(again.get("route") == "follow_a_message" and again.get("stop") == 1.0 and again.get("waypoint") == "stern" and again.get("night") == true,
			"The route, last place and night survive a relaunch")
	OS.set_environment("HOME", was)
	OS.execute("rm", ["-r", home])


func _launch() -> Dictionary:
	var output := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/fixtures/f02_launch_probe.gd"], output)
	for line: String in str(output[0]).split("\n"):
		if line.begins_with("LAUNCH "):
			return JSON.parse_string(line.trim_prefix("LAUNCH "))
	return {}
