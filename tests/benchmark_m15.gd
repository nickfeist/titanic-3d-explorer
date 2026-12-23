extends Node

## Test-only entry point in the staged release export. Keep all input, timing,
## readback and save isolation out of the visitor's build.
var main: Node
var state: Node
var player: CharacterBody3D
var viewport: RID
var failed := false


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func _run() -> void:
	_setup()
	for night in [false,true]:
		state.set_night(night, false)
		await main.interior_manager.travel_to_exterior_point("boat_deck",Vector3(7.8,17.92,-51.8),0,false,true)
		await get_tree().create_timer(2.0).timeout
		if not night:
			await _sample("Deck fixed", 2.0)
		Input.action_press("move_forward")
		if night:
			Input.action_press("sprint")
		await get_tree().create_timer(.16).timeout
		await _sample("Night brisk" if night else "Day walk", 7.0, "walk")
		Input.action_release("move_forward")
		Input.action_release("sprint")
		_check(player.position.z < -73.0, "Blocked on the way to the bridge")
		await get_tree().create_timer(.3).timeout

	# Use the real target selection, inspection camera and delayed engine reply.
	await _approach(Vector3(5.55,18.47,-73.8), 50, -17, "BridgeTelegraphHotspot")
	main.input_router.interact_requested.emit()
	await get_tree().create_timer(.62).timeout
	_check(get_viewport().get_camera_3d().name == "InspectCamera", "Inspection camera blocked")
	var tele := main.find_child("BridgeEngineTelegraph",true,false)
	tele.step_order(-3)
	await get_tree().create_timer(1.55).timeout
	_check(tele.get_reply_order_label() == "STOP", "No STOP confirmation")
	tele.end_interaction(false)
	await _approach(Vector3(4.55,17.92,-51.83), 84, -15, "MarconiEntranceDoor")
	state.set_setting("reduced_motion", true, false)
	var start := Time.get_ticks_usec()
	main.input_router.interact_requested.emit()
	# The room loads off the main thread first, so allow it a moment.
	var worst := 0.0
	var last := start
	while not main.interior_manager.is_indoors and last-start < 5e6:
		await get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec()-last)*.001)
		last = Time.get_ticks_usec()
	print("First entry (no fade) %.2f ms, longest frame %.2f ms" % [(last-start)*.001, worst])
	if not main.interior_manager.is_indoors:
		push_error("Entrance did not open")
		get_tree().quit(1)
		return
	player.set_look_angles(deg_to_rad(-20),deg_to_rad(-10))
	for night in [true,false]:
		state.set_night(night, false)
		await get_tree().create_timer(1.2).timeout
		await _sample("Room night fixed" if night else "Room day fixed",2.0)
		await _sample("Room night turn" if night else "Room day turn",4.0,"turn")
	var pose := player.global_transform
	await main.camera_rig.enter_orbit(true)
	state.set_night(true,false)
	await get_tree().create_timer(1.6).timeout
	await _sample("Night orbit fixed",2.0)
	await _sample("Night orbit 360",6.0,"orbit")
	await main.camera_rig.exit_orbit(true)
	_check(player.global_transform.is_equal_approx(pose) and main.interior_manager.is_indoors,
		"Indoor pose lost on orbit return")
	await _approach(Vector3(.22,.05,.34),174,-15,"MarconiExitDoor")
	main.input_router.interact_requested.emit()
	await get_tree().process_frame
	_check(not main.interior_manager.is_indoors and player.collision_mask == 1, "Exit failed")
	await _finish("M1.5")


func _setup() -> void:
	state = get_node("/root/GameState")
	state.save_path = "user://benchmark.json"
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", false, false)
	state.set_setting("head_bob", true, false)
	state.set_night(false, false)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.input_router.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = main.player
	viewport = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	print(OS.get_processor_name(), " / ", RenderingServer.get_video_adapter_name(),
		" / ", Engine.get_version_info().string, " release=", OS.has_feature("release"),
		" viewport=", get_window().size, " MSAA=", get_viewport().msaa_3d,
		" scale=",get_viewport().scaling_3d_scale)
	_check(OS.has_feature("release") and RenderingServer.get_current_rendering_method() == "forward_plus",
		"Expected a Forward+ release build")
	_check(get_window().size == Vector2i(1920,1080) and get_viewport().msaa_3d == Viewport.MSAA_8X
		and is_equal_approx(get_viewport().scaling_3d_scale,1.0), "Expected 1080p at 8x MSAA")
	var env: Environment = main.get_node("WorldEnvironment").environment
	_check(env.ssao_enabled and env.ssr_enabled and env.ssil_enabled
		and ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size") == 4096,
		"Expected SSAO, SSR, SSIL and 4K directional shadows")


func _finish(label: String) -> void:
	main.queue_free()
	for audio in get_node("/root/AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await get_tree().create_timer(.25).timeout
	print(label, " release benchmark ", "FAILED" if failed else "PASSED")
	get_tree().quit(1 if failed else 0)


func _approach(pos: Vector3, yaw: float, pitch: float, target: String) -> void:
	player.position = pos
	player.velocity = Vector3.ZERO
	player.set_look_angles(deg_to_rad(yaw),deg_to_rad(pitch))
	await get_tree().create_timer(.4).timeout
	_check(player.get_selected_target() == main.find_child(target,true,false), "Cannot aim at "+target)


func _sample(label: String, duration: float, motion := "") -> void:
	var times: Array[float] = []
	var cpu := 0.0
	var gpu := 0.0
	var calls := 0.0
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	var start := last
	while last-start < duration*1e6:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var dt := (now-last)*.001
		last = now
		times.append(dt)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		match motion:
			"walk":
				if player.position.z < -73.0:
					break
			"orbit":
				main.orbit_rig.orbit_by(0.36*dt/duration,0.)
			"turn":
				player.set_look_angles(TAU*(now-start)/(duration*1e6)-deg_to_rad(20),deg_to_rad(-10))
	times.sort()
	var count := times.size()
	var fps := count*1e6/(last-start)
	var p95 := times[ceili(count*.95)-1]
	print("%s | %d | %.1f FPS | p95 %.2f ms | CPU %.2f | GPU %.2f | %d calls | %.1f MiB rendering" % [
		label,count,fps,p95,cpu/count,gpu/count,roundi(calls/count),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0])
	_check(p95 <= 16.7 and fps >= 60, label + " exceeded frame budget")
