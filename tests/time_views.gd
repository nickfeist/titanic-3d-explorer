extends "res://tests/capture_m3.gd"

## Times each view of a file in tests/m3/, standing still, with everything moving:
##   godot --script res://tests/time_views.gd -- --only=m4_hero
## Add "--time=day" or "--time=night" for one of them. One line for each view: mean and p95
## frame time, GPU time, draw calls. It runs from the editor build, so use it to compare
## before and after on the same machine. tests/benchmark_m3.gd times the release build.

const SECONDS := 2.0

var _started := false


func _shoot(_id: String, view: String, time: String) -> void:
	var screen := root.get_viewport_rid()
	if not _started:
		_started = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		state.set_setting("reduced_motion", false, false)
		RenderingServer.viewport_set_measure_render_time(screen, true)
		print("%s, window %s, quality %d" % [RenderingServer.get_video_adapter_name(), root.size, root.get_node("GraphicsQuality").level])
		print("view | time | mean ms | p95 ms | GPU ms | draw calls")
		await create_timer(2.0).timeout
	await create_timer(1.0).timeout
	var times: Array[float] = []
	var gpu := 0.0
	var calls := 0.0
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < SECONDS * 1e6:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) * 0.001)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(screen)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var count := times.size()
	times.sort()
	print("%s | %s | %.2f | %.2f | %.2f | %d" % [view, time, (last - start) * 0.001 / count, times[ceili(count * 0.95) - 1], gpu / count, roundi(calls / count)])
