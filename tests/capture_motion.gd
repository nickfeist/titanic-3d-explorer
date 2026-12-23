extends SceneTree

## Native frame pacing check. Run with godot --script res://tests/capture_motion.gd
## Count repeated camera positions on a clear, straight walk, independent of FPS.

var player: CharacterBody3D
var camera: Camera3D
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Motion capture requires a rendered viewport.")
		quit(1)
		return
	var state := root.get_node("GameState")
	state.save_path = state.save_path.trim_suffix(".json") + "_motion.json"
	state.has_completed_welcome = true
	state.set_setting("mouse_sensitivity", 0.0024, false)
	state.set_setting("reduced_motion", false, false)
	state.set_setting("head_bob", true, false)
	state.set_night(false, false)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	# Keep physical mouse movement from steering the benchmark off the walkway.
	main.get_node("InputRouter").set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = main.get_node("Player")
	camera = player.get_node("Head/PlayerCamera")
	var travel := main.get_node("InteriorManager")
	print("Viewport %s, physics %d Hz" % [root.size, Engine.physics_ticks_per_second])
	for night in [false, true]:
		state.set_night(night, false)
		await travel.travel_to_exterior_point("boat_deck", Vector3(7.8, 17.92, -51.8), 0.0, false, true)
		await create_timer(1.5).timeout
		await _walk(night)
		await create_timer(0.25).timeout
		if not camera.position.is_zero_approx() or not is_equal_approx(camera.get_parent().position.y, 1.6):
			push_error("Camera still displaced after stopping")
			failed = true
		await _turn()
	main.queue_free()
	for audio in root.get_node("AudioManager").get_children():
		if audio is AudioStreamPlayer:
			audio.stop()
	await create_timer(0.2).timeout
	quit(1 if failed else 0)


func _walk(brisk: bool) -> void:
	Input.action_press("move_forward")
	if brisk:
		Input.action_press("sprint")
	for i in 5:
		await physics_frame
	await RenderingServer.frame_post_draw
	var start := camera.get_camera_transform().origin.z
	var previous := start
	var last := Time.get_ticks_usec()
	var times: Array[float] = []
	var repeated := 0
	var largest_step := 0.0
	var deadline := last + 8000000
	while previous > -70.5 and last < deadline:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		var pos := camera.get_camera_transform().origin.z
		if absf(previous - pos) < 0.00001:
			repeated += 1
		largest_step = maxf(largest_step, previous - pos)
		previous = pos
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if times.is_empty() or previous > -70.5 or repeated > times.size() * 0.01:
		push_error("Walk blocked or more than 1% of frames repeated a camera position")
		failed = true
		if times.is_empty():
			return
	_report("Night brisk walk" if brisk else "Day walk", times)
	print("  %.2f m, %d repeated positions in %d frames, largest step %.2f cm" % [
		start - previous, repeated, times.size(), largest_step * 100.0])


func _turn() -> void:
	var times: Array[float] = []
	var sensitivity := float(root.get_node("GameState").get_setting("mouse_sensitivity"))
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	var angle := 0.0
	while angle < TAU:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		times.append(dt * 1000.0)
		last = now
		var turn := dt * PI
		angle += turn
		player.apply_mouse_look(Vector2(turn / sensitivity, 0))
	_report("360 degree turn", times)


func _report(label: String, times: Array[float]) -> void:
	times.sort()
	print("%s: %.1f FPS, p95 %.2f ms, p99 %.2f ms, worst %.2f ms" % [
		label, times.size() * 1000.0 / times.reduce(func(a, b): return a + b),
		times[int(times.size() * 0.95)], times[int(times.size() * 0.99)], times.back()])
