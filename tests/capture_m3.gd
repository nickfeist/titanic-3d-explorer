extends "res://tests/capture_m2c.gd"

## Milestone 3 visual review: every VIEWS entry in tests/m3/ by day and night.
## Run with: godot --script res://tests/capture_m3.gd
## One set or place only: add "-- --only=<file name in tests/m3/>".
## One time of day only: add "--time=day" or "--time=night".
## People at work or walking: add "--moving". Otherwise reduced motion keeps them standing.
## Another folder: add "--out=res://build/visual-review/f05".
##
## A view is [name, feet, yaw, pitch], or a dictionary for a camera that nobody carries:
##   {"name": "beam", "orbit": [yaw, pitch, distance]}
##   {"name": "davit", "from": Vector3(...), "to": Vector3(...), "fov": 50.0}    (fov may be left out)
##
## A file may also have a function that photographs its activity or story panel, called at
## each time of day with the interface shown and the visitor at the arrival point:
##   func capture(tool: SceneTree, main: Node, space: Node3D, time: String) -> void:
##       (open something, then) await tool._settle(24); await tool._capture("my_set_open_" + time)
## It must close whatever it opened.


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review needs a rendered viewport")
		quit(1)
		return
	out = "res://build/visual-review/m3"
	var times := ["day", "night"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--time="):
			times = [arg.trim_prefix("--time=")]
	var specs: Dictionary = {}
	for file in DirAccess.get_files_at("res://tests/m3"):
		if file.ends_with(".gd"):
			var script := load("res://tests/m3/" + file) as GDScript
			if script == null or not script.can_instantiate():
				failed = true
				push_error("Could not read " + file)
			elif script.get_script_constant_map().has("VIEWS"):
				specs[file.get_basename()] = script.new()
	if (only and not specs.has(only)) or times[0] not in ["day", "night"]:
		push_error("Use --time=day or night, and --only= with one of %s" % [specs.keys()])
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save-%s.json" % only)
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", "--moving" not in OS.get_cmdline_user_args(), false)
	state.set_setting("marker_mode", "subtle", false)
	state.set_night(false, false)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.get_node("UILayer").hide()
	# The ship's colliders take a moment to appear.
	for _i in 3:
		await physics_frame

	for id: String in specs:
		if only in ["", id]:
			await _place(id, specs[id], times)

	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


func _place(id: String, spec: Object, times: Array) -> void:
	var consts: Dictionary = spec.get_script().get_script_constant_map()
	var imgr: Node = main.interior_manager
	for time: String in times:
		state.set_night(time == "night", false)
		main.player.set_physics_process(true)
		var there: bool = await imgr.travel_to_location(consts["LOCATION"], false, true)
		if there and consts.get("ARRIVAL", &"") != &"":
			there = await imgr.travel_within_interior(consts["ARRIVAL"], "", "", true)
		if not there:
			failed = true
			push_error("Could not reach " + id)
			return
		await create_timer(2.0).timeout  # Let the change between day and night finish.
		var space: Node3D = imgr.active_space if imgr.is_indoors else null
		if spec.has_method("capture"):
			main.get_node("UILayer").show()
			await spec.capture(self, main, space, time)
			main.get_node("UILayer").hide()
		main.player.set_physics_process(false)
		var origin := space.global_transform if space else Transform3D.IDENTITY
		for view: Variant in consts["VIEWS"]:
			await _pose(view, origin)
			await _shoot(id, view["name"] if view is Dictionary else view[0], time)
		await _release_camera()
	if imgr.is_indoors:
		await imgr.exit_current_interior(false, true)


func _shoot(id: String, view: String, time: String) -> void:
	await _settle(24)
	await _capture("%s_%s_%s" % [id, view, time])


func _pose(view: Variant, origin: Transform3D) -> void:
	var rig: Node = main.camera_rig
	if view is Dictionary and view.has("orbit"):
		await rig.enter_orbit(true)
		main.orbit_rig.yaw_deg = view["orbit"][0]
		main.orbit_rig.pitch_deg = view["orbit"][1]
		main.orbit_rig.distance = view["orbit"][2]
		main.orbit_rig._update_transform()
		return
	await _release_camera()
	if view is Dictionary:
		var camera: Camera3D = rig._inspect_cam
		camera.cull_mask = main.player.camera.cull_mask
		camera.fov = view.get("fov", 50.0)
		camera.look_at_from_position(origin * (view["from"] as Vector3), origin * (view["to"] as Vector3))
		rig._set_single_camera(camera)
	else:
		main.player.global_position = origin * (view[1] as Vector3)
		main.player.set_look_angles(deg_to_rad(view[2]), deg_to_rad(view[3]))


## Back to the visitor's own eyes.
func _release_camera() -> void:
	var rig: Node = main.camera_rig
	await rig.exit_orbit(true)
	rig._inspect_cam.fov = 75.0
	rig._set_single_camera(rig._player_cam)
