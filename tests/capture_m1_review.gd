extends SceneTree

## Native macOS Forward+ visual review & performance profiler for Milestone 1.
## Captures 6 key views at 1920x1080 and measures real FPS, p95 frame time,
## draw calls, memory, and cold Marconi Room load latency.

const OUT_DIR := "/Users/nick/.gemini/antigravity/brain/d8ce73cf-08aa-4e49-8f57-84d0155b5cfd/m1_screenshots"
const REPORT_PATH := "res://docs/M1_PERF_BASELINE.md"


func _initialize() -> void:
	call_deferred("_run_capture")


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		DirAccess.make_dir_recursive_absolute(OUT_DIR)
		var full := OUT_DIR.path_join(filename)
		img.save_png(full)
		print("[capture] Saved %s (%dx%d)" % [filename, img.get_width(), img.get_height()])


func _sample_perf(frames: int) -> Dictionary:
	var dts: Array[float] = []
	var draw_calls: Array[float] = []
	var last_us := Time.get_ticks_usec()
	for _i in range(frames):
		await process_frame
		var now_us := Time.get_ticks_usec()
		dts.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	dts.sort()
	var p95_idx := clampi(int(floor(float(dts.size()) * 0.95)), 0, dts.size() - 1)
	var avg_ms := 0.0
	for v in dts:
		avg_ms += v
	avg_ms /= maxf(float(dts.size()), 1.0)
	var avg_dc := 0.0
	for dc in draw_calls:
		avg_dc += dc
	avg_dc /= maxf(float(draw_calls.size()), 1.0)
	return {
		"avg_ms": avg_ms,
		"p95_ms": dts[p95_idx],
		"fps": 1000.0 / maxf(avg_ms, 0.01),
		"draw_calls": int(round(avg_dc)),
		"mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0),
	}


func _run_capture() -> void:
	var main_packed := ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst := main_packed.instantiate()
	root.add_child(main_inst)
	for _i in range(15):
		await process_frame

	# Dismiss welcome card cleanly
	var hud := main_inst.get_node("UILayer/HUD")
	hud.hide_welcome()
	main_inst.get_node("InputRouter").clear_panels()
	for _i in range(10):
		await process_frame

	var player := main_inst.get_node("Player") as CharacterBody3D
	var cam_rig := main_inst.get_node("CameraRig")
	var imgr := main_inst.get_node("InteriorManager")
	var gs := root.get_node("GameState")

	# 1. Boat Deck Daylight view facing forward toward Bridge & Davits
	player.global_position = Vector3(8.0, 18.08, -62.5)
	player.set_look_angles(deg_to_rad(14.0), deg_to_rad(-2.0))
	for _i in range(12):
		await process_frame
	var perf_walk := await _sample_perf(45)
	await _save_shot("01_boat_deck_day.png")

	# 2. Open Bridge & Engine Order Telegraph interaction
	player.global_position = Vector3(5.6, 18.44, -74.0)
	player.set_look_angles(deg_to_rad(52.0), deg_to_rad(-12.0))
	var b_hs := main_inst.find_child("BridgeTelegraphHotspot", true, false)
	if b_hs != null:
		b_hs.set_suppressed(true)
	var tele := main_inst.find_child("BridgeEngineTelegraph", true, false)
	tele.start_interaction()
	tele.set_order_index(0)
	main_inst.get_node("UILayer/TelegraphOverlay").open_overlay()
	for _i in range(18):
		await process_frame
	await _save_shot("02_bridge_telegraph.png")
	main_inst.get_node("UILayer/TelegraphOverlay").close_overlay()
	tele.end_interaction(false)
	if b_hs != null:
		b_hs.set_suppressed(false)

	# 3. Marconi Wireless Room Interior (measure cold door-load delay!)
	var t0 := Time.get_ticks_usec()
	await imgr.travel_to_location("marconi_room", false, true)
	await process_frame
	var cold_door_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	player.set_look_angles(deg_to_rad(-20.0), deg_to_rad(-10.0))
	for _i in range(12):
		await process_frame
	var perf_marconi := await _sample_perf(45)
	await _save_shot("03_marconi_room.png")

	# 4. Exterior 360° Ship Orbit (Day) — triggered directly from indoors!
	await cam_rig.enter_orbit(true)
	main_inst.get_node("OrbitRig").yaw_deg = -44.0
	main_inst.get_node("OrbitRig").pitch_deg = 16.0
	main_inst.get_node("OrbitRig").distance = 175.0
	main_inst.get_node("OrbitRig")._update_transform()
	for _i in range(12):
		await process_frame
	await _save_shot("04_orbit_day.png")

	# 5. Exterior 360° Ship Orbit (April 14, 1912 Night!)
	gs.set_setting("reduced_motion", true, false)
	gs.set_night(true, false)
	for _i in range(12):
		await process_frame
	var perf_night_orbit := await _sample_perf(45)
	await _save_shot("05_orbit_night.png")

	# 6. Return to Boat Deck & open Edwardian Fact Dossier + Captain's Log
	gs.set_night(false, false)
	await cam_rig.exit_orbit(true)
	await imgr.exit_current_interior(false, true)
	main_inst.get_node("UILayer/FactDossierPanel").open_fact("welin_davits_lifeboats")
	for _i in range(8):
		await process_frame
	await _save_shot("06_dossier_panel.png")
	main_inst.get_node("UILayer/FactDossierPanel").close_dossier()

	# 7. Captain's Log UI audit (verify zero horizontal scrollbar & crisp enlarged typography)
	main_inst.get_node("UILayer/CaptainsLog").open_log()
	for _i in range(8):
		await process_frame
	await _save_shot("07_captains_log.png")
	main_inst.get_node("UILayer/CaptainsLog").close_log()

	# Write M1 Performance Baseline Report
	var md := """# Milestone 1 — Native macOS Performance Baseline

Captured on Apple Silicon (`%s`, `%s`), Godot `4.8.stable` Forward+ renderer at `1920 × 1080` internal resolution.

| Scenario | Avg FPS | Avg Frame Time | p95 Frame Time | Draw Calls | Static Mem |
| --- | ---: | ---: | ---: | ---: | ---: |
| Boat Deck Walkthrough (Day) | %.1f | %.2f ms | %.2f ms | %d | %.1f MiB |
| Marconi Wireless Room (Interior) | %.1f | %.2f ms | %.2f ms | %d | %.1f MiB |
| Exterior 360° Orbit (April 14 Night) | %.1f | %.2f ms | %.2f ms | %d | %.1f MiB |

- **Cold Marconi Room Door-Load Latency**: `%.2f ms`
- **Target Budget (Section 7 — Apple M6 Baseline)**: `≥60 FPS` (`p95 ≤ 16.7 ms`, targeting `90–120 FPS` with SSAO, SSIL, SSR, 4K shadows, and full-detail PBR meshes)
""" % [
		OS.get_processor_name(),
		RenderingServer.get_video_adapter_name(),
		perf_walk["fps"], perf_walk["avg_ms"], perf_walk["p95_ms"], perf_walk["draw_calls"], perf_walk["mem_mb"],
		perf_marconi["fps"], perf_marconi["avg_ms"], perf_marconi["p95_ms"], perf_marconi["draw_calls"], perf_marconi["mem_mb"],
		perf_night_orbit["fps"], perf_night_orbit["avg_ms"], perf_night_orbit["p95_ms"], perf_night_orbit["draw_calls"], perf_night_orbit["mem_mb"],
		cold_door_ms,
	]
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(md)
		f.close()
	print(md)
	quit(0)
