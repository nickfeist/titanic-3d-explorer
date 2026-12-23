extends SceneTree

## Milestone 2A visual review capture: matched Day & Night views of the full exterior
## (Bow/Forecastle, Forward Well Deck & Foremast, Crow's Nest, A-Deck Promenade enclosed & open,
## Aft Boat Deck & stairs, Aft Well Deck, Poop Deck & Docking Bridge, plus 4-angle full-ship Orbit).
## Run with: godot --script res://tests/capture_m2a.gd

var main: Node
var state: Node
var out := "res://build/visual-review/m2a"
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review needs a rendered viewport")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	state = root.get_node("GameState")
	state.save_path = out.path_join("review-save.json")
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", true, false)
	state.set_setting("marker_mode", "subtle", false)
	state.set_night(false, false)

	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.get_node("UILayer").hide()

	await _views([
		["bow_prow", Vector3(2.1, 15.22, -122.0), 12, -5],
		["forecastle_stairs", Vector3(6.2, 13.80, -98.5), 162, -16],
		["fwd_well_foremast", Vector3(6.8, 10.52, -91.5), 82, 8],
		["crows_nest_view", Vector3(0.0, 28.47, -90.52), 4, -8],
		["a_deck_enclosed", Vector3(11.6, 15.05, -55.0), 175, -4],
		["a_deck_open", Vector3(11.8, 14.80, -8.0), 172, -3],
		["boat_deck_aft_stairs", Vector3(6.8, 17.86, 71.0), 180, -15],
		["aft_terrace_well", Vector3(9.0, 15.12, 83.5), 176, -18],
		["poop_docking_bridge", Vector3(4.5, 13.15, 113.5), 172, -4],
		["docking_bridge_stern", Vector3(3.2, 16.52, 123.97), 180, -10],
	])

	# Full 360-degree orbit silhouette check (4 angles, day & night)
	await main.camera_rig.enter_orbit(true)
	for night in [false, true]:
		state.set_night(night, false)
		for spec in [
			["orbit_stbd_bow", 132.0, 11.0, 205.0],
			["orbit_stbd_stern", 48.0, 12.0, 205.0],
			["orbit_port_bow", 228.0, 11.0, 205.0],
			["orbit_beam_high", 90.0, 22.0, 225.0],
		]:
			main.orbit_rig.yaw_deg = spec[1]
			main.orbit_rig.pitch_deg = spec[2]
			main.orbit_rig.distance = spec[3]
			main.orbit_rig._update_transform()
			await _settle(20)
			await _capture(spec[0] + ("_night" if night else "_day"))
	await main.camera_rig.exit_orbit(true)

	# Capture Deck Map overlay showing all 7 zones & ship schematic
	state.set_night(false, false)
	main.get_node("UILayer").show()
	main.deck_map.open_map(18.0, "crows_nest")
	await _settle(12)
	await _capture("deck_map_m2a")
	main.deck_map.close_map()

	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


func _views(poses: Array) -> void:
	for night in [false, true]:
		state.set_night(night, false)
		for pose in poses:
			main.player.global_position = pose[1]
			main.player.velocity = Vector3.ZERO
			main.player.set_look_angles(deg_to_rad(pose[2]), deg_to_rad(pose[3]))
			await _settle(24)
			await _capture(pose[0] + ("_night" if night else "_day"))


func _settle(frames: int = 24) -> void:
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
		print("[capture_m2a] Saved ", label)
