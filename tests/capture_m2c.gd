extends SceneTree

## Milestone 2C visual review: every space by day and night, from the VIEWS list in
## its own file in tests/m2c/, plus the three deck doors and the deck map.
## Run with: godot --script res://tests/capture_m2c.gd
## One group only: add "-- --only=<space_id>", "deck" or "panels".
## Another folder: add "--out=res://build/visual-review/f05".

const DECK := [
	["second_class_close", Vector3(4.4, 17.80, 66.0), 90, 2],
	["third_class_close", Vector3(3.6, 9.97, 100.9), 180, 4],
	["boiler_room_close", Vector3(3.6, 10.70, -94.6), 0, 6],
	["swimming_bath_close", Vector3(0.0, 17.80, -39.9), 0, 2],
	["swimming_bath_door", Vector3(1.6, 17.80, -37.6), 26, -2],
	["second_class_door", Vector3(6.4, 17.80, 66.0), 90, -4],
	["second_class_return", Vector3(4.4, 17.80, 66.0), -90, -4],
	["third_class_door", Vector3(3.3, 9.99, 98.0), 183, -4],
	["boiler_room_door", Vector3(3.3, 10.63, -92.4), -4, -4],
]

var main: Node
var state: Node
var out := "res://build/visual-review/m2c"
var only := ""
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review needs a rendered viewport")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var spaces: Dictionary = {}
	for file in DirAccess.get_files_at("res://tests/m2c"):
		if file.ends_with(".gd"):
			var consts: Dictionary = load("res://tests/m2c/" + file).get_script_constant_map()
			if consts.has("VIEWS"):
				spaces[file.get_basename()] = consts
	if only not in ["", "deck", "panels"] and not spaces.has(only):
		push_error("Unknown view group '%s'. Use deck, panels or one of %s" % [only, spaces.keys()])
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save-%s.json" % only)
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", true, false)
	state.set_setting("marker_mode", "subtle", false)
	state.set_night(false, false)

	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.get_node("UILayer").hide()
	main.player.set_physics_process(false)

	if only in ["", "deck"]:
		await _views("deck", DECK, Transform3D.IDENTITY)
	for id: String in spaces:
		if only not in ["", id]:
			continue
		var spec: Dictionary = spaces[id]
		var imgr: Node = main.interior_manager
		var there: bool = await imgr.travel_to_location(spec["LOCATION"], false, true)
		if there and spec["ARRIVAL"] != &"":
			there = await imgr.travel_within_interior(spec["ARRIVAL"], "", "", true)
		if not there:
			failed = true
			push_error("Could not reach " + id)
			continue
		await _views(id, spec["VIEWS"], imgr.active_space.global_transform)
	if only in ["", "panels"]:
		await _panels()

	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


func _panels() -> void:
	state.set_night(false, false)
	main.get_node("UILayer").show()
	main.deck_map.open_map(18.0, "second_class")
	await _settle(12)
	await _capture("deck_map")
	main.deck_map.close_map()


func _views(group: String, poses: Array, origin: Transform3D) -> void:
	for night in [false, true]:
		state.set_night(night, false)
		for pose in poses:
			main.player.global_position = origin * (pose[1] as Vector3)
			main.player.set_look_angles(deg_to_rad(pose[2]), deg_to_rad(pose[3]))
			await _settle(24)
			await _capture("%s_%s_%s" % [group, pose[0], "night" if night else "day"])


func _settle(frames: int) -> void:
	for _i in frames:
		await process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null:
		failed = true
		push_error("Unable to read viewport for " + label)
		return
	frame.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	if frame.save_jpg(out.path_join(label + ".jpg"), 0.90) != OK:
		failed = true
		push_error("Unable to save " + label)
	else:
		print("[capture_m2c] Saved ", label)
