extends SceneTree

## Matched views of the live route. Pass -- --before to preserve the reference.
var main: Node
var state: Node
var out := "res://build/visual-review/m15"
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review needs a rendered viewport")
		quit(1)
		return
	if "--before" in OS.get_cmdline_user_args():
		out += "-before"
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save.json")
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", true, false)
	state.set_setting("marker_mode", "hidden", false)
	state.set_night(false, false)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.get_node("UILayer").hide()
	await _views([
		["deck", Vector3(8, 18.12, -62.5), 14, -2],
		["lifeboats", Vector3(7.5, 18.06, -59.0), -51, -3],
		["bridge", Vector3(5.55, 18.47, -73.8), 50, -17],
		["dial", Vector3(5.08, 18.47, -74.83), 85, -32],
		["compass", Vector3(6.23, 18.46, -74.4), 3, -36],
		["entrance", Vector3(4.55, 17.92, -51.83), 84, -15],
	])
	state.set_night(false, false)
	var start := Time.get_ticks_usec()
	await main.interior_manager.travel_to_location("marconi_room", true, true)
	await process_frame
	print("First room transfer incl. one process frame %.2f ms" % [(Time.get_ticks_usec()-start)/1000.0])
	await _views([
		["room", Vector3(0, 0.05, 1.55), -20, -10],
		["window", Vector3(1.1, 0.05, 0.53), -62, -5],
		["exit", Vector3(0.22, 0.05, 0.34), 174, -15],
	])
	await main.camera_rig.enter_orbit(true)
	await _settle()
	await _capture("orbit_night")
	await main.camera_rig.exit_orbit(true)
	await main.interior_manager.exit_current_interior(true, true)
	if "--motion" in OS.get_cmdline_user_args():
		await _walk_sequence()
	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


func _walk_sequence() -> void:
	# Image readbacks deliberately run outside the timing benchmark.
	for night in [false, true]:
		state.set_night(night, false)
		await main.interior_manager.travel_to_exterior_point("boat_deck", Vector3(7.8, 17.92, -51.8), 0, false, true)
		await _settle()
		Input.action_press("move_forward")
		for i in 40:
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			frame.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			if frame.save_jpg(out.path_join("walk_%s_%02d.jpg" % ["night" if night else "day", i]), .93) != OK:
				failed = true
		Input.action_release("move_forward")


func _views(poses: Array) -> void:
	for night in [false, true]:
		state.set_night(night, false)
		for pose in poses:
			main.player.global_position = pose[1]
			main.player.velocity = Vector3.ZERO
			main.player.set_look_angles(deg_to_rad(pose[2]), deg_to_rad(pose[3]))
			await _settle()
			await _capture(pose[0] + ("_night" if night else "_day"))
			if pose[0] in ["bridge", "lifeboats", "room"]:
				await _inspect(pose[0], "_night" if night else "_day")


func _inspect(label: String, suffix: String) -> void:
	var names := {"bridge":"BridgeTelegraphHotspot", "lifeboats":"WelinDavitsHotspot", "room":"MarconiIceHotspot"}
	var hs := main.find_child(names[label], true, false)
	state.set_setting("reduced_motion", false, false)
	if label == "bridge":
		main.get_node("UILayer").show()
		main.input_router.interact_requested.emit()
		main.find_child("BridgeEngineTelegraph", true, false).set_order_index(0)
	else:
		main.camera_rig.enter_inspect_focus(hs.get_camera_pose_position(), hs.get_focus_target_position(), hs.render_layer)
	await create_timer(.65).timeout
	if root.get_camera_3d().name != "InspectCamera":
		push_error("Failed to reach inspection pose for " + label)
		failed = true
	await _capture(label + "_inspection" + suffix)
	if label == "bridge":
		main.find_child("BridgeEngineTelegraph", true, false).end_interaction(false)
		main.find_child("BridgeEngineTelegraph", true, false).set_order_index(6)
		main.get_node("UILayer").hide()
	else:
		main.camera_rig.exit_inspect_focus()
	state.set_setting("reduced_motion", true, false)


func _settle() -> void:
	for i in 50:
		await process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_png(out.path_join(label + ".png")) != OK:
		failed = true
		push_error("Unable to save " + label)
	else:
		print(label, " ", frame.get_size(), " ", root.get_camera_3d().global_position)
