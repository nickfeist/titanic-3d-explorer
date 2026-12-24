extends "res://tests/benchmark_m3.gd"

## Milestone 4 in the release build, at HIGH: first sight of everything, the title, the 12
## hero views, every room, day to night, and two long walks along the decks.
##   python3 tests/export_benchmark.py --driver benchmark_m4.gd --cold
##   build/visual-review/Cold.app/Contents/MacOS/<binary> -- --only=first
## --only takes first, title, views, rooms, change or walk; without it, all are run.
## --cold gives the build a name of its own, so its first run has no stored shaders.
## --pictures=/full/path saves a picture of each hero view, day and night.
## Rows add the two worst frames. A first sight may take 50 ms, unless the screen is black.

const FIRST_LIMIT := 50.0

var _pictures := ""
var _seen: Array[float] = []
var _hidden := 0.0
var _tick_last := 0
var _tick_compiled := 0
var _route: Array[Vector3] = []


## Only the two lists used here: some others need tools that no build holds.
func _read_spaces(folder: String) -> Dictionary:
	var out := {}
	for id: String in ["m4_hero", "m4_rooms"]:
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(folder.path_join(id + ".gd")).replace("res://" + "tests/", "res://benchmark/")
		if script.reload() == OK:
			out[id] = script.get_script_constant_map()
	return out


func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--pictures="):
			_pictures = arg.trim_prefix("--pictures=")
	var views := _read_spaces(_find_folder())
	_check(views.has("m4_hero") and views.has("m4_rooms"), "No view lists")
	if only in ["", "first", "title"]:
		await _title(only != "title")
	else:
		_setup()
	main.interior_manager.transfer_failed.connect(func(message: String) -> void: _check(false, message))
	await get_tree().create_timer(1.0).timeout
	for step: String in ["first", "change", "views", "rooms", "walk"]:
		if only not in ["", step]:
			continue
		match step:
			"first": await _first_sights()
			"change": await _change()
			"views": await _space("m4_hero", views["m4_hero"])
			"rooms": await _rooms(views["m4_rooms"])
			"walk": await _walk()
	await _finish("M4")


# --- Single slow frames ---

func _tick() -> void:
	var now := Time.get_ticks_usec()
	var took := (now - _tick_last) * 0.001
	_tick_last = now
	if main.get_node("UILayer/FadeRect").color.a < 0.98:
		_seen.append(took)
	else:
		_hidden = maxf(_hidden, took)


func _begin() -> void:
	_seen.clear()
	_hidden = 0.0
	_tick_compiled = _pipelines()
	_tick_last = Time.get_ticks_usec()
	if not RenderingServer.frame_post_draw.is_connected(_tick):
		RenderingServer.frame_post_draw.connect(_tick)


func _end(label: String) -> void:
	RenderingServer.frame_post_draw.disconnect(_tick)
	_seen.sort()
	var worst: float = _seen[-1] if _seen else 0.0
	print("FIRST %s | worst seen %.1f ms | second %.1f | behind black %.1f | %d pipelines%s" % [label, worst,
		_seen[-2] if _seen.size() > 1 else 0.0, _hidden, _pipelines() - _tick_compiled, "" if worst < FIRST_LIMIT else " | OVER"])
	_check(worst < FIRST_LIMIT, label + ": a frame over 50 ms was seen")


## The title only opens over the current scene, so main has to be that, as for a visitor.
func _title(first: bool) -> void:
	state = get_node("/root/GameState")
	state.save_path = "user://benchmark.json"
	state.has_completed_welcome = true
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, false)
	viewport = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var start := Time.get_ticks_msec()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.tree_entered.connect(func() -> void: get_tree().current_scene = main)
	get_tree().root.add_child(main)
	player = main.player
	main.input_router.set_process_input(false)
	_check(main.title_screen.is_open, "The title did not open")
	_begin()
	await get_tree().process_frame
	await get_tree().process_frame
	if _pictures and main.title_screen._first_words.visible:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(_pictures.path_join("first_start.jpg"), 0.9)
	print("Loaded in %d ms" % (Time.get_ticks_msec() - start))
	# The title's own black is not the one that _tick knows, so its warm-up counts as seen.
	await get_tree().create_timer(1.5).timeout
	RenderingServer.frame_post_draw.disconnect(_tick)
	print("Title warm-up behind its black: longest frame %.1f ms, %d pipelines" % [_seen.max(), _pipelines() - _tick_compiled])
	_begin()
	await get_tree().create_timer(5.0).timeout
	_end("title")
	if not first or "--only=first" not in OS.get_cmdline_user_args():
		await _sample("title", 3.0)
		for at in 3:
			main.title_screen._clock = main.title_screen.HOLD - main.title_screen.CROSS  # Its own next change.
			await _sample("title cross-fade %d" % (at + 1), main.title_screen.CROSS)
			await get_tree().create_timer(1.0).timeout
	_begin()
	main.title_screen.close()
	main.input_router.clear_panels()
	await get_tree().create_timer(2.5).timeout
	_end("title to ship")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_check(OS.has_feature("release") and get_window().size == Vector2i(1920, 1080)
		and get_viewport().msaa_3d == Viewport.MSAA_8X, "Expected a 1080p release build at HIGH")


func _first_sights() -> void:
	var imgr: Node = main.interior_manager
	for night in [false, true]:
		var time := "night" if night else "day"
		if night:
			_begin()
			state.set_night(true, false)
			await get_tree().create_timer(2.0).timeout
			_end("day to night")
		for place: Dictionary in get_node("/root/FactDatabase").get_all_locations():
			_begin()
			await imgr.travel_to_location(place["id"])
			await get_tree().create_timer(0.5).timeout
			_end("%s %s, arrival" % [place["id"], time])
			_begin()
			for turn in 72:
				player.set_look_angles(player.rotation.y + deg_to_rad(5.0), 0.0)
				await get_tree().process_frame
			_end("%s %s, turn" % [place["id"], time])
	await imgr.travel_to_location("bow", false, true)
	state.set_night(false, false)
	await get_tree().create_timer(2.0).timeout


# --- Steady speed ---

func _change() -> void:
	await main.interior_manager.travel_to_location("bow", false, true)
	await get_tree().create_timer(1.0).timeout
	for night in [true, false]:
		state.set_night(night, false)
		await _sample("change to " + ("night" if night else "day"), 2.0)


func _rooms(spec: Dictionary) -> void:
	var imgr: Node = main.interior_manager
	var stops: Array = []
	for view: Array in spec["VIEWS"]:
		stops.append([spec["LOCATION"], &""] + view)
	for stop: Array in stops + spec["TOUR"]:
		player.set_physics_process(true)
		await imgr.travel_to_location(stop[0], false, true)
		if stop[1]:
			await imgr.travel_within_interior(stop[1], "", "", true)
		player.set_physics_process(false)
		player.global_position = imgr.active_space.to_global(stop[3])
		for night in [false, true]:
			state.set_night(night, false)
			await get_tree().create_timer(1.6).timeout
			await _sample("room %s %s turn" % [stop[2], "night" if night else "day"], 3.0, "turn")
	player.set_physics_process(true)
	await imgr.exit_current_interior(false, true)
	state.set_night(false, false)


## The shortest ways in data/walkways.json at a brisk walk: the prow to the screen doors aft
## of the well deck, then the Bridge to the stern rail.
func _walk() -> void:
	var guide: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/walkways.json"))
	var nodes: Dictionary = guide["nodes"]
	var next := {}
	for walk: Array in guide["walks"]:
		next.get_or_add(walk[0], []).append(walk[1])
		next.get_or_add(walk[1], []).append(walk[0])
	for night in [false, true]:
		state.set_night(night, false)
		for from: String in ["prow_s", "bridge_s"]:
			var came := {from: ""}
			var queue: Array = [from]
			var id := from
			while not queue.is_empty():
				var at: String = queue.pop_front()
				if nodes[at]["at"][2] > nodes[id]["at"][2]:
					id = at
				for to: String in next[at]:
					if not came.has(to):
						came[to] = at
						queue.append(to)
			var label := "walk %s to %s %s" % [from, id, "night" if night else "day"]
			_route.clear()
			while id:
				var at: Array = nodes[id]["at"]
				_route.push_front(Vector3(at[0], at[1], at[2]))
				id = came[id]
			await main.interior_manager.travel_to_exterior_point("bow", _route[0] + Vector3.UP * 0.05, 180.0, false, true)
			await get_tree().create_timer(1.6).timeout
			Input.action_press("move_forward")
			Input.action_press("sprint")
			await _sample(label, 200.0, "route")
			Input.action_release("move_forward")
			Input.action_release("sprint")
			_check(_route.is_empty(), "%s: stopped at %s, %d stops left" % [label, player.global_position, _route.size()])


## As before, with the two worst frames, and the walk.
func _sample(label: String, duration: float, motion := "") -> void:
	if _pictures and label.begins_with("m4_hero"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(_pictures.path_join(label.replace(" ", "_") + ".jpg"), 0.9)
	var times: Array[float] = []
	var cpu := 0.0
	var gpu := 0.0
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	var last := start
	var yaw := player.rotation.y
	while last - start < duration * 1e6:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var took := (now - last) * 0.001
		last = now
		times.append(took)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		if motion == "orbit":
			main.orbit_rig.orbit_by(0.36 * took / duration, 0.0)
		elif motion == "turn":
			player.set_look_angles(yaw + TAU * (now - start) / (duration * 1e6), deg_to_rad(-5))
		elif motion == "route":
			while not _route.is_empty() and Vector2(_route[0].x - player.global_position.x, _route[0].z - player.global_position.z).length() < 0.3:
				_route.pop_front()
			if _route.is_empty():
				break
			var way := _route[0] - player.global_position
			player.set_look_angles(atan2(-way.x, -way.z), 0.0)
	times.sort()
	var count := times.size()
	var fps := count * 1e6 / (last - start)
	var p95 := times[ceili(count * 0.95) - 1]
	var good := p95 <= 16.7 and fps >= 60.0
	print("%s | %d s | %.0f FPS | p95 %.2f | worst %.1f, %.1f | CPU %.2f | GPU %.2f | video %.0f MB%s" % [label, roundi((last - start) * 1e-6), fps, p95,
		times[-1], times[-2], cpu / count, gpu / count, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, "" if good else " | OVER"])
	_check(good, label + " exceeded frame budget")
