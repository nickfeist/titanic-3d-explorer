extends SceneTree

## The longest single frames when something is seen for the first time:
##   godot --script res://tests/time_hitches.gd            # add "-- --quality=0" for LOW
## One line for each step: worst frame, second worst, mean, worst frame that was not behind
## a black screen, and the draw pipelines compiled in the step. Each room is entered twice.

const ROOMS := ["grand_staircase", "cafe_parisien", "marconi_room", "second_class", "third_class", "boiler_room", "swimming_bath"]

var main: Node
var state: Node
var _last := 0
var _frames: Array[float] = []
var _seen: Array[float] = []
var _compiled := 0


func _initialize() -> void:
	call_deferred("_run")


func _count() -> int:
	var total := 0
	for source in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		total += int(Performance.get_monitor(source))
	return total


func _tick() -> void:
	var now := Time.get_ticks_usec()
	var took := (now - _last) * 0.001
	_last = now
	_frames.append(took)
	var fade: ColorRect = main.get_node_or_null("UILayer/FadeRect") if main else null
	if fade == null or fade.color.a < 0.98:
		_seen.append(took)


func _begin() -> void:
	_frames.clear()
	_seen.clear()
	_compiled = _count()
	_last = Time.get_ticks_usec()


func _end(step: String) -> void:
	var count := _frames.size()
	var total := 0.0
	for took in _frames:
		total += took
	_frames.sort()
	print("%s | %.1f | %.1f | %.1f | %.1f | %d" % [step, _frames[-1], _frames[-2] if count > 1 else 0.0, total / count, _seen.max() if _seen else 0.0, _count() - _compiled])


func _watch(step: String, seconds: float) -> void:
	_begin()
	await create_timer(seconds).timeout
	_end(step)


func _run() -> void:
	state = root.get_node("GameState")
	state.save_path = "user://hitches.json"
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			root.get_node("GraphicsQuality").set_level(int(arg.trim_prefix("--quality=")), false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.frame_post_draw.connect(_tick)
	print("step | worst ms | second | mean | worst seen | pipelines")
	_begin()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.tree_entered.connect(func() -> void: current_scene = main)  # So that the title opens, as for a visitor.
	root.add_child(main)
	main.input_router.set_process_input(false)
	for _i in 3:
		await process_frame
	_end("load")
	await _watch("title, first 6 s", 6.0)
	if main.title_screen.is_open:
		main.title_screen._start_dissolve(main.title_screen.CROSS)
		await _watch("title cross-fade", main.title_screen.CROSS)
		main.title_screen.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.input_router.clear_panels()
	await _watch("into the ship", 2.5)
	var rooms: Node = main.interior_manager
	_begin()
	await rooms.travel_to_location("bow")
	await create_timer(0.5).timeout
	_end("bow")
	_begin()
	for turn in 72:
		main.player.set_look_angles(deg_to_rad(turn * 5.0), 0.0)
		await process_frame
	_end("bow, turn round")
	state.set_night(true, false)
	await _watch("day to night", 2.0)
	_begin()
	for turn in 72:
		main.player.set_look_angles(deg_to_rad(turn * 5.0), 0.0)
		await process_frame
	_end("bow, turn at night")
	state.set_night(false, false)
	await _watch("night to day", 2.0)
	for go: String in ["first", "again"]:
		for id: String in ROOMS:
			if root.get_node("FactDatabase").get_location(id).is_empty():
				print("no place ", id)
				continue
			_begin()
			await rooms.travel_to_location(id)
			await create_timer(0.5).timeout
			_end("%s, %s" % [id, go])
			_begin()
			await rooms.exit_current_interior()
			await create_timer(0.3).timeout
			_end("  out")
	quit()
