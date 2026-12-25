extends SceneTree

## Automated headless verification suite.
## Run everything:  godot --headless --script res://tests/run.gd
## Run one part:    godot --headless --script res://tests/run.gd -- --part=walk
## Run one set:     godot --headless --script res://tests/run.gd -- --part=m3 --only=boiler_room
## Parts and worktrees use separate save files, so tests/run_parallel.sh can run the parts
## side by side, and two worktrees can run at once.
## Put --fixed-fps 60 before --script, as run_parallel.sh does, to run faster than real time.
## Walks and timers then follow game time, but loading does not, so wait for anything that
## loads with _until(), never for a number of frames. Sound does not either: a file in
## tests/m3/ that measures it needs "const REAL_TIME := true", and fails with a fixed step.

const PARTS := ["core", "systems", "walk", "travel", "rooms", "m2c", "m3", "journeys"]
## "journeys" walks the whole ship and makes over 200 trips. Each piece can run by itself.
const JOURNEYS := ["journey_doors", "journey_rooms", "journey_failures", "journey_reopening", "journey_visits"]

var _script_errors := ScriptErrors.new()
var _failures: Array[String] = []
var _passed: int = 0
## The one file in tests/m3/ to run, or empty for all of them.
var _only := ""


## Counts script errors, which would otherwise end a check early without failing it.
class ScriptErrors extends Logger:
	var seen: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			_lock.lock()
			seen.append("Script error: %s (%s:%d)" % [rationale if rationale else code, file, line])
			_lock.unlock()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failures.append(msg)
		printerr("  [FAIL] %s" % msg)


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("\n=== RMS Titanic 3D Explorer — Automated Verification ===")
	var parts: Array = PARTS.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			parts = [arg.trim_prefix("--part=")]
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	if parts.size() == 1 and parts[0] not in PARTS + JOURNEYS:
		printerr("Unknown test part '%s'. Use one of %s" % [parts[0], PARTS + JOURNEYS])
		quit(2)
		return
	if _only and (parts != ["m3"] or _only not in _m3_files()):
		printerr("--only needs --part=m3 and one of the files in tests/m3/: %s" % [_m3_files()])
		quit(2)
		return
	if "journeys" in parts:
		parts.append_array(JOURNEYS)
	OS.add_logger(_script_errors)
	var tag := "all" if parts.size() > 1 else str(parts[0]) + _only
	# The path that GameState gives a script run already differs in every worktree.
	var route_save: String = root.get_node("GameState").save_path.trim_suffix(".json") + "_test_%s.json" % tag
	root.get_node("GameState").save_path = route_save
	if "core" in parts:
		_test_exportable_lists()
		_test_alignment_report_and_colliders()
		_test_data_integrity()
		_test_save_persistence_and_recovery()
	if "systems" in parts:
		await _in_main(_test_systems)
	if "walk" in parts:
		await _in_main(_test_walk)
	if "travel" in parts:
		await _in_main(_test_travel_and_ui)
		await _in_main(_test_safe_transfers)
		await _in_main(_test_room_spaces)
	if "rooms" in parts:
		await _in_main(_test_rooms)
	if "m2c" in parts:
		await _in_main(_test_m2c)
	if "m3" in parts:
		await _test_m3()
	if "journey_doors" in parts:
		await _in_main(_test_doors_on_foot)
	if "journey_rooms" in parts:
		await _in_main(_test_room_to_room)
	if "journey_failures" in parts:
		await _in_main(_test_failures_in_new_rooms)
	if "journey_reopening" in parts:
		await _test_reopening()
	if "journey_visits" in parts:
		await _in_main(_test_repeated_visits)
	for path in [route_save, route_save + ".bak", route_save + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	OS.remove_logger(_script_errors)
	_failures.append_array(_script_errors.seen)
	print("\n=== Summary: %d passed, %d failed ===" % [_passed, _failures.size()])
	if _failures.is_empty():
		print("ALL HEADLESS CHECKS PASSED.")
		quit(0)
	else:
		printerr("VERIFICATION FAILED:")
		for f in _failures:
			printerr("  - %s" % f)
		quit(1)


func _test_alignment_report_and_colliders() -> void:
	print("\n[1/4] Asset Alignment & Deck Collider Verification")
	var rpath := "res://assets/models/exterior/exterior_alignment_report.json"
	_assert(FileAccess.file_exists(rpath), "Alignment report exists")
	if not FileAccess.file_exists(rpath):
		return
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(rpath))
	_assert(report is Dictionary, "Alignment report is valid JSON")
	if not (report is Dictionary):
		return
	var hull_len := float(report.get("hull_length_m", 0.0))
	var hull_beam := float(report.get("hull_beam_m", 0.0))
	_assert(absf(hull_len - 269.1) <= 0.5, "Hull length %.3fm within 269.1 ± 0.5m" % hull_len)
	_assert(absf(hull_beam - 28.2) <= 0.5, "Hull beam %.3fm within 28.2 ± 0.5m" % hull_beam)

	var nodes: Array = report.get("nodes", [])
	_assert(nodes.size() >= 8, "Exterior contains expected semantic nodes (%d)" % nodes.size())
	var has_wreck := false
	for n in nodes:
		if "wreck" in str(n).to_lower():
			has_wreck = true
	_assert(not has_wreck, "No overlapping stern-wreck node present")

	var collider_script := load("res://scripts/world/deck_collider_builder.gd")
	var deck_checks := [
		["boat_deck_top_y_by_z", "sample_boat_deck_y", "Boat Deck"],
		["a_deck_top_y_by_z", "sample_a_deck_y", "A-Deck Promenade"],
		["forecastle_top_y_by_z", "sample_forecastle_y", "Forecastle"],
		["fwd_well_top_y_by_z", "sample_fwd_well_y", "Forward Well Deck"],
		["aft_well_top_y_by_z", "sample_aft_well_y", "Aft Well Deck"],
		["poop_deck_top_y_by_z", "sample_poop_deck_y", "Poop Deck"],
	]
	for check in deck_checks:
		var samples: Dictionary = report.get(check[0], {})
		_assert(samples.size() >= 4, "%s surface height samples present (%d)" % [check[2], samples.size()])
		var max_err := 0.0
		for z_str in samples.keys():
			var z_val := float(z_str)
			var expected_y := float(samples[z_str])
			var collider_y: float = collider_script.call(check[1], z_val)
			max_err = maxf(max_err, absf(collider_y - expected_y))
		_assert(max_err <= 0.05, "Walkable %s collider matches visible deck within 5 cm (max err = %.4fm)" % [check[2], max_err])


func _test_data_integrity() -> void:
	print("\n[2/4] Data, Sources, Media & Routes Integrity")
	var db := root.get_node_or_null("FactDatabase")
	_assert(db != null, "FactDatabase autoload loaded")
	if db == null:
		return
	var errs: Array = db.validate_all()
	_assert(errs.is_empty(), "FactDatabase.validate_all() returned 0 errors (got %d: %s)" % [errs.size(), str(errs)])
	_assert(db.get_all_facts().size() >= 3, "At least 3 sourced facts present for M1")
	_assert(db.has_fact("bridge_engine_telegraphs"), "Bridge Engine Order Telegraphs fact present")
	_assert(db.has_fact("welin_davits_lifeboats"), "Welin Davits fact present")
	_assert(db.has_fact("marconi_ice_warnings"), "Marconi Ice Warnings fact present")
	_assert(not db.get_route("follow_a_message").is_empty(), "Optional 'Follow a Message' route present")
	for zid in ["bow", "crows_nest", "bridge", "boat_deck", "marconi_room", "grand_staircase", "cafe_parisien", "promenade", "stern"]:
		var loc: Dictionary = db.get_location(zid)
		_assert(not loc.is_empty(), "M2A location '%s' present in locations.json" % zid)
		var conns: Variant = loc.get("connections", [])
		_assert(conns is Array and not (conns as Array).is_empty(), "Location '%s' documents map connections/deck changes" % zid)


func _test_save_persistence_and_recovery() -> void:
	print("\n[3/4] Persistence, Deduplication, Backup & Corrupt Save Recovery")
	var gs := root.get_node_or_null("GameState")
	_assert(gs != null, "GameState autoload loaded")
	if gs == null:
		return

	var orig_path: String = gs.save_path
	var test_path := orig_path.trim_suffix(".json") + "_recovery.json"
	var test_bak := test_path + ".bak"
	_assert(orig_path.contains(ProjectSettings.globalize_path("res://").md5_text().left(8)) and not orig_path.begins_with(gs.DEFAULT_SAVE_PATH),
		"Tests save to this folder's own file, not the player's")
	gs.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_bak))

	gs.reset_progress()
	gs.set_setting("reduced_motion", true, false)
	gs.set_setting("mouse_sensitivity", 0.0033, false)
	_assert(gs.mark_fact_discovered("bridge_engine_telegraphs"), "First discovery logged")
	_assert(not gs.mark_fact_discovered("bridge_engine_telegraphs"), "Duplicate discovery rejected")
	_assert(gs.mark_fact_discovered("welin_davits_lifeboats"), "Second discovery logged")
	_assert(gs.mark_fact_discovered("marconi_ice_warnings"), "Third discovery logged")
	_assert(gs.get_discovery_count() == 3, "Unique discovery count is 3")
	_assert(gs.save_state(), "Atomic save succeeded")

	# Simulate relaunch
	gs.discovered_facts.clear()
	_assert(gs.load_state(), "Save reloaded cleanly")
	_assert(gs.get_discovery_count() == 3, "All 3 discoveries persisted across relaunch")
	_assert(bool(gs.get_setting("reduced_motion", false)), "Reduced motion preference persisted")

	# Second save creates .bak; then corrupt primary and verify backup recovery
	gs.save_state()
	_assert(FileAccess.file_exists(test_bak), "Backup .bak file created on overwrite")
	var cf := FileAccess.open(test_path, FileAccess.WRITE)
	cf.store_string("{corrupt_json!!!")
	cf.close()
	gs.discovered_facts.clear()
	_assert(gs.load_state(), "Corrupt primary save recovered from .bak")
	_assert(gs.get_discovery_count() == 3, "All 3 discoveries restored from backup")

	# Legacy v0 + retired ID migration test
	var lf := FileAccess.open(test_path, FileAccess.WRITE)
	lf.store_string('{"version":0,"facts":["bridge_engine_telegraphs","retired_old_fact","bridge_engine_telegraphs"]}')
	lf.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_bak))
	_assert(gs.load_state(), "Legacy v0 save migrated cleanly")
	_assert(gs.get_discovery_count() == 1, "Retired and duplicate IDs filtered cleanly on load")

	# Corrupt with no backup -> graceful clean default
	var nf := FileAccess.open(test_path, FileAccess.WRITE)
	nf.store_string("NOT JSON")
	nf.close()
	_assert(not gs.load_state(), "Unrecoverable corrupt save returns false without crashing")
	_assert(gs.get_discovery_count() == 0, "Corrupt save resets discovery list cleanly")

	# Reset progress preserves preferences
	gs.set_setting("mouse_sensitivity", 0.0042, false)
	gs.mark_fact_discovered("welin_davits_lifeboats")
	gs.reset_progress()
	_assert(gs.get_discovery_count() == 0, "reset_progress clears discoveries")
	_assert(absf(float(gs.get_setting("mouse_sensitivity", 0.0)) - 0.0042) < 0.0001, "reset_progress preserves user preferences")

	# Clean up test files & restore default save path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_bak))
	gs.save_path = orig_path
	gs.load_state()


func _in_main(test: Callable) -> void:
	## Give each part a fresh main scene and known starting settings.
	var state := root.get_node("GameState")
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, false)
	var main_packed := ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_assert(main_packed != null, "scenes/main.tscn loaded as PackedScene")
	if main_packed == null:
		return
	var main_inst := main_packed.instantiate()
	root.add_child(main_inst)
	await process_frame
	await physics_frame
	await test.call(main_inst)
	if is_instance_valid(main_inst): # A part may have closed the game and opened it again.
		main_inst.queue_free()
	for player_node in root.get_node("AudioManager").get_children():
		if player_node is AudioStreamPlayer:
			player_node.stop()
	# Allow the audio mixer to release active WAV playbacks before shutdown.
	await create_timer(0.2).timeout


func _test_systems(main_inst: Node) -> void:
	print("\n[systems] Scene, Telegraph, Door Portal, Indoor Orbit & Lighting")
	# Check exterior meshes & materials non-empty
	var ext_slot := main_inst.get_node("ShipRoot/ExteriorVisualSlot")
	var mesh_count := _count_nonempty_meshes(ext_slot)
	_assert(mesh_count >= 8, "ExteriorVisualSlot instantiated %d non-empty meshes" % mesh_count)

	# Inspect the imported surfaces as seen in-game, including Blender suffixes.
	var deck_count := 0
	var joinery_count := 0
	var wrong_materials: Array[String] = []
	for instance in ext_slot.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh == null:
			continue
		for i in instance.mesh.get_surface_count():
			var source: Material = instance.mesh.surface_get_material(i)
			if source == null:
				continue
			var id := source.resource_name.to_lower().get_slice(".", 0)
			var active: Material = instance.get_active_material(i)
			if id == "deck_planks":
				deck_count += 1
				if not (active is ShaderMaterial and active.shader == preload("res://assets/materials/deck.gdshader")):
					wrong_materials.append(id)
			elif "teak" in id or "mahogany" in id or id in ["boat_wood", "boat_trim"]:
				joinery_count += 1
				if not (active is StandardMaterial3D and active.albedo_texture == preload("res://assets/textures/dark_wood_diff_2k.jpg")):
					wrong_materials.append(id)
	_assert(deck_count >= 2 and joinery_count >= 6, "Imported deck and trim surfaces found")
	_assert(wrong_materials.is_empty(), "Only deck plates use caulked planks (mismatches %s)" % [wrong_materials])
	var atmosphere := main_inst.get_node("AtmosphereController")
	var light_rig := main_inst.get_node("ShipRoot/NightLightingRig")
	_assert(main_inst.find_child("FunnelSmoke", true, false).WORKING.size() == 3, "Smoke on three working funnels")
	_assert(ext_slot.has_node("ShipDetail"), "Batched railings and deck fittings loaded")
	for part in ["EntranceDoor", "CompassCard", "BoatGear_BoatCanvas", "BulkheadLamp"]:
		_assert(_count_nonempty_meshes(ext_slot.find_child(part, true, false)) > 0, part + " has geometry")
	var canvas := ext_slot.find_child("BoatGear_BoatCanvas", true, false) as MeshInstance3D
	if canvas:
		var fabric := canvas.get_active_material(0) as ShaderMaterial
		var weave: Texture2D = fabric.get_shader_parameter("relief") if fabric != null else null
		_assert(weave != null and weave.get_width() == 2048, "Canvas uses the 2K weave")

	# Check telegraph prop & pivots
	var tele := main_inst.find_child("BridgeEngineTelegraph", true, false)
	_assert(tele != null, "BridgeEngineTelegraph instantiated on Open Bridge")
	_assert(tele.find_child("OrderLever", true, false) != null, "Telegraph OrderLever pivot present")
	_assert(tele.find_child("ReplyPointer", true, false) != null, "Telegraph ReplyPointer pivot present")
	_assert(_count_nonempty_meshes(tele.find_child("DialAndPedestal", true, false)) > 0, "Engraved dial loaded")

	# Check strictly one active camera
	var cam_rig := main_inst.get_node("CameraRig")
	_assert(cam_rig.get_active_camera_count() == 1, "Exactly 1 active Camera3D at start")
	for landmark in ["WelinDavitsHotspot", "BridgeTelegraphHotspot"]:
		var marker := main_inst.find_child(landmark, true, false)
		_assert(cam_rig._is_pose_unobstructed(marker.get_camera_pose_position(),
			marker.get_focus_target_position(), 1), landmark + " inspection sightline clear")

	# Test Engine Order Telegraph interaction
	tele.start_interaction()
	var right := InputEventKey.new()
	right.keycode = KEY_RIGHT
	right.pressed = true
	tele.handle_interaction_input(right)
	_assert(tele.get_current_order_label() == "HALF AHEAD", "Right moves the lever right on the starboard dial")
	tele.set_order_index(0) # FULL ASTERN
	_assert(tele.get_current_order_label() == "FULL ASTERN", "Telegraph updated order to FULL ASTERN")
	_assert(tele.get_reply_order_label() == "FULL AHEAD", "Reply needle waits for acknowledgement")
	await create_timer(1.6).timeout
	for pivot in ["OrderLever", "ReplyPointer"]:
		var needle := tele.find_child(pivot, true, false) as Node3D
		_assert(absf(needle.rotation_degrees.x + 72.0) < 1.0, pivot + " reaches FULL ASTERN")
	tele.end_interaction(false)

	# Test Boat Deck -> Marconi Room door transfer
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var sun := main_inst.get_node("SunLight") as DirectionalLight3D
	var am := root.get_node("AudioManager")

	# Cross the doorway mid-stride, before the walking camera has settled.
	var walk_cam := player.get_node("Head/PlayerCamera") as Camera3D
	var start_pos := player.global_position
	Input.action_press("move_forward")
	for i in 6:
		await physics_frame
	Input.action_release("move_forward")
	_assert(player.global_position.distance_to(start_pos) > 0.2, "Player moving before doorway transfer")
	var entered: bool = await imgr.travel_to_location("marconi_room", false, true)
	_assert(walk_cam.global_position.is_equal_approx(player.global_position + Vector3.UP * 1.6), "Door transfer clears camera motion immediately")
	await process_frame
	_assert(entered, "Entered Marconi Wireless Room via InteriorManager")
	_assert(imgr.is_indoors and imgr.active_interior_id == "marconi_room", "InteriorManager reports active marconi_room")
	_assert(player.collision_mask == 2, "Player switched to Interior Physics Layer 2")
	_assert(sun.light_cull_mask == 2, "DirectionalLight switched to Interior Render Layer 2")
	_assert(am.get_environment_profile() == "marconi_room", "AudioManager switched to marconi_room indoor muffling")

	var marconi_meshes := _count_nonempty_meshes(imgr.active_interior_instance)
	var room: Node = imgr.active_interior_instance
	_assert(_count_nonempty_meshes(room.find_child("ExitDoor", true, false)) > 0, "Matching inside door loaded")
	var panes := room.find_children("SashGlass*", "MeshInstance3D", true, false)
	_assert(panes.size() == 4, "Marconi sash has four panes")
	for pane in panes:
		_assert(pane.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and pane.layers == 2,
			"Glazing passes sunlight on the interior layer")
	_assert(atmosphere._room_shell.size() == 2, "Two shared baked materials cover the floor and painted shell")
	_assert(marconi_meshes >= 10, "Marconi Room instantiated %d non-empty meshes" % marconi_meshes)
	var marconi_hs: Node = imgr.active_interior_instance.find_child("MarconiIceHotspot", true, false)
	_assert(marconi_hs != null and str(marconi_hs.get("anchor_id")) == "marconi_ice_desk", "Marconi Ice Warning anchor present indoors")

	var local_sea := imgr.active_interior_instance.get_node("LocalOceanHorizon") as MeshInstance3D
	_assert(not local_sea.material_override.get_shader_parameter("wake_enabled"), "No ship wake beneath the room's window")
	var state := root.get_node("GameState")
	state.set_setting("reduced_motion", true, false)
	state.set_night(true, false)
	for shell in atmosphere._room_shell:
		_assert(shell.get_shader_parameter("transfer") == preload("res://assets/textures/marconi_bounce.png")
			and shell.get_shader_parameter("night_mix") == 1.0, "Night indirect lighting active")
	_assert(local_sea.material_override.get_shader_parameter("night_mix") == 1.0, "Night reaches the interior sea")
	_assert(atmosphere._sky_mat.get_shader_parameter("night_mix") == 1.0, "Sky follows the same night transition")
	state.set_night(false, false)
	for shell in atmosphere._room_shell:
		_assert(shell.get_shader_parameter("night_mix") == 0.0, "Window bounce restored by day")
	_assert(local_sea.material_override.get_shader_parameter("night_mix") == 0.0, "Daylight restored indoors")

	# Test Orbit from Indoors and safe return to same room & pose
	var saved_indoor_pos: Vector3 = player.global_position
	await cam_rig.enter_orbit(true)
	await process_frame
	_assert(cam_rig.get_mode_name() == "orbit", "Entered exterior Orbit view from inside Marconi Room")
	_assert(cam_rig.get_active_camera_count() == 1, "Exactly 1 active Camera3D in Orbit mode")
	_assert(main_inst.get_node("ShipRoot").visible, "ShipRoot visible during indoor->orbit preview")
	_assert(sun.light_cull_mask == 1, "DirectionalLight restored to Exterior Layer 1 in Orbit")

	await cam_rig.exit_orbit(true)
	await process_frame
	_assert(cam_rig.get_mode_name() == "first_person", "Returned from Orbit to First Person")
	_assert(imgr.is_indoors and main_inst.get_node("InteriorRoot").visible, "Marconi Room restored after Orbit")
	_assert(sun.light_cull_mask == 2, "DirectionalLight restored to Interior Layer 2")
	_assert(player.global_position.distance_to(saved_indoor_pos) < 0.02, "Player pose preserved after indoor->orbit round-trip")

	# Test Exit Marconi Room back to Boat Deck
	var exited: bool = await imgr.exit_current_interior(false, true)
	await process_frame
	_assert(exited, "Exited Marconi Room back to Boat Deck")
	_assert(not imgr.is_indoors, "Interior unloaded cleanly on exit")
	_assert(player.collision_mask == 1 and sun.light_cull_mask == 1, "Exterior Physics & Render Layers restored")

	# Test invalid destination failure recovery
	var bad_ok: bool = await imgr.travel_to_location("invalid_nonexistent_room", false, true)
	_assert(not bad_ok, "Invalid destination safely rejected without breaking state")

	# Verify exterior anchors & child markers
	var bridge_hs: Node = main_inst.find_child("BridgeTelegraphHotspot", true, false)
	var davit_hs: Node = main_inst.find_child("WelinDavitsHotspot", true, false)
	_assert(bridge_hs != null and bridge_hs.get_node_or_null("ApproachMarker") != null and bridge_hs.get_node_or_null("FocusTarget") != null and bridge_hs.get_node_or_null("CameraPose") != null, "Bridge hotspot has ApproachMarker, FocusTarget, CameraPose")
	_assert(davit_hs != null and davit_hs.get_node_or_null("ApproachMarker") != null and davit_hs.get_node_or_null("FocusTarget") != null and davit_hs.get_node_or_null("CameraPose") != null, "Welin Davits hotspot has ApproachMarker, FocusTarget, CameraPose")

	# Test Day/Night toggle
	var gs := root.get_node("GameState")
	gs.set_night(true, false)
	await process_frame
	_assert(gs.is_night, "Night mode (April 14, 1912) activated cleanly")
	_assert(light_rig.get_node("BridgeLamp").visible, "Deck lights switch on at night")
	gs.set_night(false, false)
	_assert(not light_rig.get_node("BridgeLamp").visible, "Deck lights switch off by day")
	_assert(atmosphere._probes.size() == 3, "Room reflection probe released after exit")
	_assert(atmosphere._room_shell.is_empty(), "Room lighting materials released after exit")


func _test_walk(main_inst: Node) -> void:
	print("\n[walk] Ground contact & stairs in both directions")
	# Verify ground contact & capsule clearance across full M2A bow-to-stern walking route & stairs
	var player_check := main_inst.get_node("Player") as CharacterBody3D
	var waypoints := [
		["Bow Prow", Vector3(0.0, 15.65, -129.0)],
		["Forecastle", Vector3(2.1, 15.24, -122.0)],
		["Forecastle Stair", Vector3(7.4, 12.20, -94.2)],
		["Forward Well Deck", Vector3(7.4, 10.62, -90.5)],
		["Foremast Access Platform", Vector3(1.66, 11.48, -90.5)],
		["Crow's Nest Floor", Vector3(0.0, 28.52, -90.52)],
		["Fwd Well Switchback Lower", Vector3(9.42, 11.39, -84.2)],
		["Fwd Well Switchback Landing", Vector3(8.6, 12.32, -86.15)],
		["Fwd Well Switchback Upper", Vector3(7.75, 14.16, -83.0)],
		["Forward A-Deck Brow", Vector3(5.0, 15.72, -79.2)],
		["A-Deck Enclosed Promenade", Vector3(10.8, 15.35, -66.0)],
		["A-Deck Open Promenade", Vector3(11.8, 14.84, 10.0)],
		["Aft A-Deck Terrace", Vector3(6.8, 15.10, 81.5)],
		["Aft Boat Deck Stair", Vector3(6.8, 16.52, 78.0)],
		["Boat Deck Start", Vector3(8.1, 18.12, -62.5)],
		["Boat Deck Forward", Vector3(7.9, 18.30, -70.0)],
		["Open Bridge Telegraph", Vector3(4.6, 18.48, -74.5)],
		["Boat Deck Marconi", Vector3(4.2, 17.92, -52.0)],
		["Boat Deck Midship", Vector3(8.5, 17.74, 0.0)],
		["Boat Deck Aft", Vector3(6.8, 17.92, 72.0)],
		["Aft Well Switchback Upper", Vector3(9.0, 13.75, 89.0)],
		["Aft Well Switchback Landing", Vector3(10.1, 11.76, 92.25)],
		["Aft Well Switchback Lower", Vector3(11.3, 10.95, 90.4)],
		["Aft Well Deck", Vector3(9.6, 9.86, 95.0)],
		["Poop Deck Stair", Vector3(9.6, 11.40, 100.3)],
		["Poop Deck", Vector3(4.5, 13.18, 113.5)],
		["Docking Bridge Stair", Vector3(5.2, 15.00, 121.0)],
		["Docking Bridge", Vector3(0.0, 16.58, 123.97)],
		["Stern Tip", Vector3(0.0, 13.98, 132.5)],
	]
	for entry in waypoints:
		var wp_name: String = entry[0]
		var wp: Vector3 = entry[1]
		player_check.global_position = wp
		player_check.velocity = Vector3.ZERO
		for _i in range(6):
			await physics_frame
		_assert(player_check.is_on_floor(), "Player stands cleanly on floor at %s %s (y=%.2f)" % [wp_name, str(wp), player_check.global_position.y])

	# Verify physical walking up and down a stair run in both directions (Aft Boat Deck <-> Aft A-Deck)
	player_check.global_position = Vector3(6.8, 17.90, 75.0)
	player_check.set_look_angles(deg_to_rad(180.0), 0.0) # Facing +Z (aft, down the stair)
	player_check.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	for _i in range(90):
		await physics_frame
	Input.action_release("move_forward")
	_assert(player_check.global_position.z > 79.5 and player_check.global_position.y < 15.6,
		"Player walked physically down Aft Boat Deck stairs to A-Deck (z=%.2f, y=%.2f)" % [player_check.global_position.z, player_check.global_position.y])

	player_check.set_look_angles(0.0, 0.0) # Facing -Z (forward, up the stair back to Boat Deck)
	Input.action_press("move_forward")
	for _i in range(160):
		await physics_frame
	Input.action_release("move_forward")
	_assert(player_check.global_position.z < 75.6 and player_check.global_position.y > 17.7,
		"Player walked physically up Aft Boat Deck stairs back to Boat Deck (z=%.2f, y=%.2f)" % [player_check.global_position.z, player_check.global_position.y])

	# Also verify Forecastle <-> Forward Well Deck stairs in both directions
	player_check.global_position = Vector3(7.4, 13.70, -97.2)
	player_check.set_look_angles(deg_to_rad(180.0), 0.0)
	player_check.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	for _i in range(100):
		await physics_frame
	Input.action_release("move_forward")
	_assert(player_check.global_position.z > -92.0 and player_check.global_position.y < 11.2,
		"Player walked physically down Forecastle stairs to Forward Well Deck (z=%.2f, y=%.2f)" % [player_check.global_position.z, player_check.global_position.y])

	player_check.set_look_angles(0.0, 0.0)
	Input.action_press("move_forward")
	for _i in range(150):
		await physics_frame
	Input.action_release("move_forward")
	_assert(player_check.global_position.z < -96.2 and player_check.global_position.y > 13.5,
		"Player walked physically up Forecastle stairs back to Bow (z=%.2f, y=%.2f)" % [player_check.global_position.z, player_check.global_position.y])


func _test_exportable_lists() -> void:
	## Godot 4.8 drops a scene's values from exported builds when a packed array is
	## declared as `@export var x: PackedVector3Array = []`. Rooms then have no floor.
	## Editor runs never show it, so look for the pattern. Use `:= PackedVector3Array()`.
	var pattern := RegEx.create_from_string("(?m)^@export.*:\\s*Packed\\w+Array\\s*=\\s*\\[")
	var bad: Array[String] = []
	var folders: Array[String] = ["res://scripts"]
	var seen := 0
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				seen += 1
				if pattern.search(FileAccess.get_file_as_string(folder.path_join(file))) != null:
					bad.append(file)
	_assert(seen > 20 and bad.is_empty(), "Exported packed arrays survive a release build %s" % [bad])


func _test_travel_and_ui(main_inst: Node) -> void:
	print("\n[travel] Shortcuts, fast travel & panels")
	var imgr := main_inst.get_node("InteriorManager")
	var am := root.get_node("AudioManager")
	var player_check := main_inst.get_node("Player") as CharacterBody3D
	# Verify exterior shortcut portals & Foremast Ladder ascent/descent
	for pname in [
		"ForemastClimbPortal", "CrowsNestDescentPortal",
		"ADeckScreenPortal_Stbd_Out", "ADeckScreenPortal_Stbd_In",
		"ADeckScreenPortal_Port_Out", "ADeckScreenPortal_Port_In",
		"BoatToADeckShortcut_Stbd", "ADeckToBoatShortcut_Stbd"
	]:
		var pnode: Node = main_inst.find_child(pname, true, false)
		_assert(pnode != null and pnode.is_in_group("door_portal") and bool(pnode.get("is_exterior_shortcut")),
			"Exterior shortcut portal '%s' present and configured" % pname)

	var climb_p: Node = main_inst.find_child("ForemastClimbPortal", true, false)
	var descend_p: Node = main_inst.find_child("CrowsNestDescentPortal", true, false)
	var climbed: bool = await imgr.travel_to_exterior_point(
		str(climb_p.get("destination_zone")), climb_p.get("target_position"), float(climb_p.get("target_yaw_deg")),
		false, true, str(climb_p.get("shortcut_sfx"))
	)
	for _i in range(6):
		await physics_frame
	_assert(climbed and player_check.global_position.y > 27.4 and player_check.is_on_floor(),
		"Foremast Ladder ascended cleanly to Crow's Nest (y=%.2f)" % player_check.global_position.y)
	_assert(am.get_environment_profile() == "crows_nest_exposed", "Crow's Nest acoustic profile active")

	var descended: bool = await imgr.travel_to_exterior_point(
		str(descend_p.get("destination_zone")), descend_p.get("target_position"), float(descend_p.get("target_yaw_deg")),
		false, true, str(descend_p.get("shortcut_sfx"))
	)
	for _i in range(6):
		await physics_frame
	_assert(descended and player_check.global_position.y < 11.2 and player_check.is_on_floor(),
		"Foremast Ladder descended cleanly to Forward Well Deck (y=%.2f)" % player_check.global_position.y)

	# Verify Deck Map fast-travel round-trip across ALL 6 exterior waypoints
	for zid in ["bow", "crows_nest", "bridge", "promenade", "stern", "boat_deck"]:
		var ok_trip: bool = await imgr.travel_to_location(zid, false, true)
		for _i in range(6):
			await physics_frame
		_assert(ok_trip and root.get_node("GameState").current_zone_id == zid and player_check.is_on_floor(),
			"Map fast-travel arrived safely on floor at '%s' (y=%.2f)" % [zid, player_check.global_position.y])

	# Verify UI panel stack open/dismiss cycle
	var irouter := main_inst.get_node("InputRouter")
	var dossier := main_inst.get_node("UILayer/FactDossierPanel")
	var clog := main_inst.get_node("UILayer/CaptainsLog")
	var dmap := main_inst.get_node("UILayer/DeckMapOverlay")
	dossier.open_fact("welin_davits_lifeboats")
	irouter.push_panel(dossier)
	_assert(irouter.has_open_panel() and dossier.visible, "Dossier panel opens and owns input stack")
	dossier.close_dossier()
	_assert(not irouter.has_open_panel() and not dossier.visible, "Dossier panel closes cleanly")
	clog.open_log()
	irouter.push_panel(clog)
	_assert(irouter.has_open_panel() and clog.visible, "Captain's Log opens cleanly")
	clog.close_log()
	dmap.open_map(0.0, "marconi_room")
	irouter.push_panel(dmap)
	_assert(irouter.has_open_panel() and dmap.visible, "Deck Map opens cleanly")
	dmap.close_map()
	_assert(not irouter.has_open_panel(), "Panel stack empty after closing all overlays")


func _test_safe_transfers(main_inst: Node) -> void:
	print("\n[travel] Recovery from blocked, missing and broken destinations")
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var db := root.get_node("FactDatabase")
	state.set_setting("reduced_motion", true, false)

	# Every authored arrival point must be usable, give or take a few centimetres.
	var moved: Array[String] = []
	for loc: Dictionary in db.get_all_locations():
		var spawn: Vector3 = db.vec3_from_array(loc["spawn_position"])
		if not await imgr.travel_to_location(loc["id"], false, true) or player.global_position.distance_to(spawn) > 0.15:
			moved.append(loc["id"])
		if imgr.is_indoors:
			var back: Vector3 = db.vec3_from_array(loc["exit_return_position"])
			if not await imgr.exit_current_interior(false, true) or player.global_position.distance_to(back) > 0.15:
				moved.append(loc["id"] + " exit")
	for portal in main_inst.get_node("ShipRoot").find_children("*", "Node3D", true, false):
		if portal.is_in_group("door_portal") and portal.get("is_exterior_shortcut"):
			var target: Vector3 = portal.get("target_position")
			if not await imgr.travel_to_exterior_point(portal.get("destination_zone"), target, 0.0, false, true) or player.global_position.distance_to(target) > 0.15:
				moved.append(portal.name)
	_assert(moved.is_empty(), "Every authored arrival point is clear %s" % [moved])

	# An obstacle on the arrival point, outdoors.
	var deck: Vector3 = db.vec3_from_array(db.get_location("boat_deck")["spawn_position"])
	var crate := _obstacle(main_inst, deck + Vector3(0, 1, 0), Vector3(0.6, 2, 0.6), 1)
	await _physics(2)
	_assert(await imgr.travel_to_location("boat_deck", false, true), "Map travel recovers from a blocked deck arrival")
	var off := player.global_position.distance_to(deck)
	_assert(off > 0.39 and off < 1.21, "Recovery lands close by (%.2f m)" % off)
	await _physics(6)
	_assert(player.is_on_floor(), "Recovered visitor stands on the deck")
	db.get_location("boat_deck")["fallback_spawns"] = [[8.1, 18.0, -60.0]]
	await imgr.travel_to_location("boat_deck", false, true)
	_assert(player.global_position.is_equal_approx(Vector3(8.1, 18.0, -60.0)), "Listed fallback is tried before the ring")
	db.get_location("boat_deck").erase("fallback_spawns")
	crate.free()

	# A crate against a partition: both sides have floor, but only one is right.
	var stand := Vector3(0, 100, 0)
	_obstacle(main_inst, stand + Vector3(0, -0.1, 0), Vector3(10, 0.2, 10), 1)
	var partition := _obstacle(main_inst, stand + Vector3(0, 1.5, -0.45), Vector3(10, 3, 0.1), 1)
	crate = _obstacle(main_inst, stand + Vector3(0, 1, 0), Vector3(0.7, 2, 0.7), 1)
	await _physics(2)
	var sides_ok := true
	for yaw in range(0, 360, 45):
		var ok: bool = await imgr.travel_to_exterior_point("boat_deck", stand + Vector3(0, 0.02, 0), yaw, false, true)
		sides_ok = sides_ok and ok and player.global_position.z > -0.05 and player.global_position.distance_to(stand) > 0.3
	_assert(sides_ok, "Recovery never crosses a wall, whichever way the visitor faces")
	crate.free()
	for angle in [0.0, 22.5, 45.0]:
		partition.position = stand + Vector3(0, 1.5, 0)
		partition.rotation_degrees.y = angle
		await _physics(2)
		_assert(not await imgr.travel_to_exterior_point("boat_deck", stand + Vector3(0, 0.02, 0), 0.0, false, true),
			"An arrival point inside a wall at %.1f degrees is refused, not guessed" % angle)

	# Failures, first from the deck and then from inside a room.
	var broken: String = root.get_node("GameState").save_path.trim_suffix(".json") + "_broken_room.tscn"
	var file := FileAccess.open(broken, FileAccess.WRITE)
	file.store_string("[gd_scene format=3]\n[node name=")
	file.close()
	_add_place("f01_blocked", "res://tests/fixtures/f01_blocked_room.tscn")
	_add_place("f01_missing", "res://tests/fixtures/f01_no_such_room.tscn")
	_add_place("f01_broken", broken)
	_add_place("f01_not_a_room", "res://tests/fixtures/f01_not_a_room.tscn")
	var messages: Array[String] = []
	imgr.transfer_failed.connect(func(text: String) -> void: messages.append(text))
	for start in ["boat_deck", "cafe_parisien"]:
		_assert(await imgr.travel_to_location(start, false, true), "Starting from %s" % start)
		await _physics(8)
		for bad in ["f01_blocked", "f01_missing", "f01_broken", "f01_not_a_room", "f01_unknown"]:
			for instant in [true, false]:
				var before := _place_snapshot(main_inst)
				messages.clear()
				var ok: bool = await imgr.travel_to_location(bad, false, instant)
				_assert(not ok and messages.size() == 1, "%s from %s fails with one message%s" % [bad, start, "" if instant else " (threaded)"])
				var after := _place_snapshot(main_inst)
				_assert(before == after, "%s from %s puts everything back %s" % [bad, start, _differences(before, after)])
				_check_settled(main_inst, "%s from %s" % [bad, start])
		await _physics(6)
		_assert(player.is_on_floor(), "Still standing in %s after five failures" % start)

	# The way out of a room is blocked as well, then cleared.
	var lid := _obstacle(main_inst, Vector3(10.6, 15.8, 18.26), Vector3(6, 4, 6), 1)
	await _physics(2)
	var inside := _place_snapshot(main_inst)
	_assert(not await imgr.exit_current_interior(false, true) and inside == _place_snapshot(main_inst), "Blocked exit leaves the visitor in the room")
	lid.free()
	await _physics(2)
	_assert(await imgr.exit_current_interior(false, true) and not imgr.is_indoors, "Exit works once it is clear")
	_check_settled(main_inst, "Leaving after a blocked exit")

	# Pressing a door again and again during a fade must do nothing.
	state.set_setting("reduced_motion", false, false)
	var starts := [0]
	imgr.transfer_started.connect(func(_zone: String) -> void: starts[0] += 1)
	var door := main_inst.find_child("CafeParisienDoor", true, false)
	player._selected_target = door
	main_inst._on_interact_requested()
	_assert(imgr.is_transferring and player.controls_locked, "Door press starts a transfer and locks the controls")
	var refused := true
	while imgr.is_transferring:
		player._selected_target = door
		main_inst._on_interact_requested()
		refused = refused and not await imgr.travel_to_location("marconi_room", false, true)
		refused = refused and not await imgr.travel_to_exterior_point("bow", deck, 0.0, false, true)
		await process_frame
	_assert(refused and starts[0] == 1 and imgr.active_interior_id == "cafe_parisien", "Repeated door presses are ignored")
	_check_settled(main_inst, "After repeated presses")
	await imgr.exit_current_interior(false, true)
	_check_settled(main_inst, "Back on deck")

	for id in ["f01_blocked", "f01_missing", "f01_broken", "f01_not_a_room"]:
		db.locations_by_id.erase(id)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(broken))


func _test_room_spaces(main_inst: Node) -> void:
	print("\n[travel] One room with two spaces and no sea")
	var imgr := main_inst.get_node("InteriorManager")
	var atmosphere := main_inst.get_node("AtmosphereController")
	var cam_rig := main_inst.get_node("CameraRig")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var sun := main_inst.get_node("SunLight") as DirectionalLight3D
	state.set_setting("reduced_motion", true, false)
	_add_place("f01_two_spaces", "res://tests/fixtures/f01_two_spaces.tscn")
	_assert(await imgr.travel_to_location("f01_two_spaces", false, true), "Entered a room without a sea")
	var room: Node3D = imgr.active_interior_instance
	var upper := room.get_node("Upper") as Node3D
	var lower := room.get_node("Lower") as Node3D
	var upper_paint: ShaderMaterial = upper.get_node("Floor").get_active_material(0)
	var lower_paint: ShaderMaterial = lower.get_node("Floor").get_active_material(0)
	_assert(imgr.active_space == upper and upper.visible and not lower.visible, "Arrived in the first space, the other hidden")
	_assert(upper_paint != lower_paint and upper_paint.get_shader_parameter("transfer") == upper.get_node("RoomLighting").transfer
		and lower_paint.get_shader_parameter("transfer") == lower.get_node("RoomLighting").transfer, "Each space keeps its own light map")
	_assert(atmosphere._probes.size() == 6, "Both spaces have their probes")
	_assert(_space_is_lit(atmosphere, sun, upper, 0.0) and sun.layers == 2 and is_equal_approx(sun.light_energy, 1.9), "Upper space lit by day with its own sun")
	state.set_night(true, false)
	_assert(_space_is_lit(atmosphere, sun, upper, 1.0) and is_equal_approx(upper.get_node("Lamp").light_energy, 1.0), "Upper space follows night")

	# Through the passage by its own door, in reduced motion.
	var captions: Array[String] = []
	var heard := func(text: String, _seconds: float) -> void: captions.append(text)
	state.caption_posted.connect(heard)
	player._selected_target = upper.get_node("ToLower")
	_assert(player._selected_target.get_prompt_data()["type"] == "passage", "Passage prompt has its own type")
	main_inst._on_interact_requested()
	_assert(not imgr.is_transferring and imgr.active_space == lower, "Reduced motion skips the fade between spaces")
	_assert(lower.visible and not upper.visible and imgr.active_interior_instance == room, "Only the lower space is shown, in the same room")
	_assert(captions == ["Down to the lower space"], "Passage shows its caption")
	_assert(player.global_position.is_equal_approx(Vector3(10, -5.95, 1)) and absf(player.rotation.y) < 0.001, "Placed on the marker, facing its -Z")
	_assert(_space_is_lit(atmosphere, sun, lower, 1.0) and sun.layers == 1, "Lower space has its own night light and no sun")
	state.set_night(false, false)
	_assert(_space_is_lit(atmosphere, sun, lower, 0.0), "Lower space has its own daylight")
	await _physics(8)
	_assert(player.is_on_floor() and player._sample_floor_surface() == "steel", "Convex hull floor holds the visitor and names its surface")

	# Orbit and return to the same space.
	var pose := player.global_transform
	await cam_rig.enter_orbit(true)
	await process_frame
	_assert(sun.light_cull_mask == 1 and is_equal_approx(sun.light_energy, 2.65), "Orbit from a space lights the ship")
	_assert(not await imgr.travel_within_interior(&"FromLower", "", "", true), "No passage while looking from outside")
	await cam_rig.exit_orbit(true)
	await process_frame
	_assert(imgr.active_space == lower and lower.is_visible_in_tree() and not upper.visible and player.global_transform.is_equal_approx(pose)
		and _space_is_lit(atmosphere, sun, lower, 0.0), "Orbit returns to the same space")

	# Back again with a fade and repeated presses, then walls and unknown markers.
	state.set_setting("reduced_motion", false, false)
	player._selected_target = lower.get_node("ToUpper")
	main_inst._on_interact_requested()
	_assert(imgr.is_transferring and player.controls_locked, "Passage locks the controls during its fade")
	var refused := true
	while imgr.is_transferring:
		refused = refused and not await imgr.travel_within_interior(&"LowerArrival", "", "", true)
		await process_frame
	_assert(refused and imgr.active_space == upper and upper.visible and not lower.visible, "Came back up, ignoring repeated presses")
	_assert(is_equal_approx(rad_to_deg(player.rotation.y), rad_to_deg((upper.get_node("FromLower") as Node3D).global_rotation.y)), "Turned to face the marker's way")
	_assert(_space_is_lit(atmosphere, sun, upper, 0.0) and sun.layers == 2, "Upper space lit again")
	_check_settled(main_inst, "After the passages", 6)

	var lid := _obstacle(lower, Vector3(0, 1, 0), Vector3(8, 4, 8), 2)
	await _physics(2)
	for marker: StringName in [&"LowerArrival", &"NoSuchMarker"]:
		var before := _place_snapshot(main_inst)
		_assert(not await imgr.travel_within_interior(marker, "", "", true) and before == _place_snapshot(main_inst)
			and imgr.active_space == upper, "Passage to a %s marker changes nothing" % ["blocked" if marker == &"LowerArrival" else "missing"])
	lid.free()

	# A failed trip elsewhere must bring back the space, not just the room.
	await imgr.travel_within_interior(&"LowerArrival", "", "", true)
	_add_place("f01_blocked", "res://tests/fixtures/f01_blocked_room.tscn")
	var held := _place_snapshot(main_inst)
	_assert(not await imgr.travel_to_location("f01_blocked", false, true) and held == _place_snapshot(main_inst)
		and imgr.active_space == lower and lower.is_visible_in_tree() and not upper.visible
		and _space_is_lit(atmosphere, sun, lower, 0.0), "Rolled back into the same space")

	_assert(await imgr.exit_current_interior(false, true), "Left the two-space room")
	await _physics(4)
	_assert(imgr.active_space == null and atmosphere._room == null and atmosphere._room_shell.is_empty() and not is_instance_valid(room), "Two-space room released")
	_assert(not await imgr.travel_within_interior(&"LowerArrival"), "No passages on deck")
	_check_settled(main_inst, "After the two-space room")
	state.caption_posted.disconnect(heard)
	for id in ["f01_two_spaces", "f01_blocked"]:
		root.get_node("FactDatabase").locations_by_id.erase(id)

	# Bad fallback lists are reported.
	var db := root.get_node("FactDatabase")
	for bad: Variant in ["here", [[1, 2]], [[1, 2, "x"]]]:
		db.get_location("bow")["fallback_spawns"] = bad
		_assert(db.validate_all().size() == 1, "Bad fallback_spawns %s reported" % [bad])
	db.get_location("bow")["fallback_spawns"] = [[1.0, 2, 3.0]]
	_assert(db.validate_all().is_empty() and db.get_fallback_spawns(db.get_location("bow")) == PackedVector3Array([Vector3(1, 2, 3)]), "Good fallback_spawns accepted")
	db.get_location("bow").erase("fallback_spawns")


func _space_is_lit(atmosphere: Node, sun: DirectionalLight3D, space: Node3D, t: float) -> bool:
	var lighting: RoomLighting = space.get_node("RoomLighting")
	for shell in lighting.shells:
		if shell.get_shader_parameter("night_mix") != t:
			return false
	return (atmosphere._room == lighting and atmosphere._room_shell == lighting.shells and lighting.shells.size() == 1
		and is_equal_approx(atmosphere._env.ambient_light_energy, lighting.ambient(t))
		and is_equal_approx(sun.light_energy, lerpf(lighting.sun_day, 0.0, t)) and sun.light_cull_mask == 2)


## Registers a test room. Its spawn is at the origin and it exits to the Boat Deck.
func _add_place(id: String, path: String) -> void:
	root.get_node("FactDatabase").locations_by_id[id] = {
		"id": id, "name": id, "zone_type": "interior", "scene_path": path, "spawn_position": [0.0, 0.05, 0.0],
		"exit_return_position": [8.1, 18.08, -62.5], "exit_return_zone": "boat_deck",
	}


func _obstacle(parent: Node, at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = size
	body.add_child(col)
	body.position = at
	parent.add_child(body)
	return body


## Everything a failed transfer has to leave as it was.
func _place_snapshot(main_inst: Node) -> Dictionary:
	var imgr := main_inst.get_node("InteriorManager")
	var atmosphere := main_inst.get_node("AtmosphereController")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var sun := main_inst.get_node("SunLight") as DirectionalLight3D
	var rooms := main_inst.get_node("InteriorRoot")
	return {
		"room": imgr.active_interior_instance, "room id": imgr.active_interior_id, "indoors": imgr.is_indoors, "space": imgr.active_space,
		"in tree": rooms.get_children(), "rooms shown": rooms.visible, "ship shown": main_inst.get_node("ShipRoot").visible,
		"pose": player.global_transform, "pitch": player.head.rotation.x, "physics": [player.collision_layer, player.collision_mask, player.is_interior_mode],
		"camera": player.camera.cull_mask, "sun": [sun.light_cull_mask, sun.layers, sun.light_energy, sun.shadow_enabled],
		"ambient": atmosphere._env.ambient_light_energy, "lighting": atmosphere._room, "shells": atmosphere._room_shell.duplicate(),
		"probes": atmosphere._probes.duplicate(), "sea": atmosphere._room_horizon,
		"zone": root.get_node("GameState").current_zone_id, "safe spot": root.get_node("GameState").last_safe_waypoint,
		"sound": root.get_node("AudioManager").get_environment_profile(),
	}


func _differences(before: Dictionary, after: Dictionary) -> Array:
	return before.keys().filter(func(key: String) -> bool: return before[key] != after[key])


func _check_settled(main_inst: Node, label: String, probes: int = -1) -> void:
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player")
	var count: int = main_inst.get_node("AtmosphereController")._probes.size()
	var want := probes
	if want < 0:
		want = 3 + (imgr.active_interior_instance.get_node("RoomLighting").probe_centers.size() if imgr.is_indoors else 0)
	var problems: Array[String] = []
	if main_inst.get_node("InteriorRoot").get_child_count() != (1 if imgr.is_indoors else 0):
		problems.append("rooms")
	if main_inst.get_node("CameraRig").get_active_camera_count() != 1:
		problems.append("cameras")
	if player.controls_locked or imgr.is_transferring:
		problems.append("locked")
	if count != want:
		problems.append("%d probes" % count)
	if main_inst.get_node("UILayer/FadeRect").color.a != 0.0:
		problems.append("covered")
	_assert(problems.is_empty(), "%s: one room, one camera, controls and probes in order %s" % [label, problems])


func _test_rooms(main_inst: Node) -> void:
	print("\n[rooms] Grand Staircase & Café Parisien")
	var imgr := main_inst.get_node("InteriorManager")
	var atmosphere := main_inst.get_node("AtmosphereController")
	var cam_rig := main_inst.get_node("CameraRig")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var am := root.get_node("AudioManager")
	var db := root.get_node("FactDatabase")
	var sun := main_inst.get_node("SunLight") as DirectionalLight3D
	state.set_setting("reduced_motion", true, false)
	state.set_night(false, false)
	var outside_probes: int = atmosphere._probes.size()

	# [room, deck portal, exit portal, hotspot, return zone]
	var rooms := [
		["grand_staircase", "GrandStaircaseDoor", "StaircaseExitDoor", "StaircaseClockHotspot", "boat_deck"],
		["cafe_parisien", "CafeParisienDoor", "CafeExitDoor", "CafeHotspot", "promenade"],
	]
	for spec in rooms:
		var room_id: String = spec[0]
		var loc: Dictionary = db.get_location(room_id)
		var way_in: Node3D = main_inst.find_child("InteriorDoorPortals", true, false).get_node_or_null(spec[1])
		_assert(way_in != null and way_in.get("destination_zone") == room_id, "%s has a door on deck" % room_id)

		# Walk up to the outside door, then go through it.
		var back: Vector3 = db.vec3_from_array(loc["exit_return_position"])
		player.global_position = back
		await _physics(6)
		var facing := way_in.global_position - player.global_position
		await _walk(player, rad_to_deg(atan2(-facing.x, -facing.z)), 60)
		_assert(player.is_on_floor() and _flat_distance(player, way_in) < 1.0,
			"Door to %s can be walked up to (%.2f m)" % [room_id, _flat_distance(player, way_in)])
		_assert(await imgr.travel_to_location(way_in.get("destination_zone"), false, true), "Entered %s by its door" % room_id)
		await _physics(8)
		_assert(imgr.active_interior_id == room_id and player.is_on_floor() and player.collision_mask == 2, "Standing on the floor of %s" % room_id)
		_assert(am.get_environment_profile() == room_id, "%s has its own acoustics" % room_id)
		var room: Node3D = imgr.active_interior_instance
		var way_out: Node3D = room.find_child(spec[2], true, false)
		_assert(way_out != null and way_out.get("is_exit_door") and way_out.get("destination_zone") == spec[4], "%s exit leads to %s" % [room_id, spec[4]])
		facing = way_out.global_position - player.global_position
		await _walk(player, rad_to_deg(atan2(-facing.x, -facing.z)), 60)
		_assert(_flat_distance(player, way_out) < 1.0, "Exit of %s can be walked up to (%.2f m)" % [room_id, _flat_distance(player, way_out)])

		# The brass marker's focus must be visible from its camera pose.
		var hotspot: Node3D = room.find_child(spec[3], true, false)
		_assert(hotspot != null and db.has_fact(hotspot.get("fact_id")) and db.get_fact(hotspot.get("fact_id"))["anchor_id"] == hotspot.get("anchor_id"),
			"%s marker opens its own fact" % room_id)
		var ray := PhysicsRayQueryParameters3D.create(hotspot.get_node("CameraPose").global_position, hotspot.get_node("FocusTarget").global_position, 2)
		ray.hit_from_inside = true
		var hit := room.get_world_3d().direct_space_state.intersect_ray(ray)
		# Touching the thing itself counts as seeing it.
		_assert(hit.is_empty() or hit["position"].distance_to(ray.to) < 0.15, "%s marker has a clear line of sight" % room_id)

		await _check_room_lighting(room_id, room, atmosphere, cam_rig, state, sun)
		if room_id == "grand_staircase":
			_check_deck_view(room, main_inst.get_node("ShipRoot"))

		_assert(await imgr.exit_current_interior(false, true), "Left %s" % room_id)
		await _physics(8)
		_assert(state.current_zone_id == spec[4] and player.is_on_floor() and player.collision_mask == 1
			and player.global_position.distance_to(back) < 0.25, "Returned outside the same door on %s" % spec[4])
		_assert(sun.light_cull_mask == 1 and sun.layers == 1, "Sun returned to the exterior after %s" % room_id)
		_assert(atmosphere._probes.size() == outside_probes and atmosphere._room_shell.is_empty() and not is_instance_valid(room),
			"%s lights, probes and materials released" % room_id)

	# The map can jump straight from room to room.
	for zid in ["marconi_room", "grand_staircase", "cafe_parisien", "marconi_room", "cafe_parisien", "grand_staircase"]:
		var arrived: bool = await imgr.travel_to_location(zid, false, true)
		await _physics(8)
		_assert(arrived and imgr.active_interior_id == zid and player.is_on_floor()
			and main_inst.get_node("InteriorRoot").get_child_count() == 1, "Map travel straight to %s" % zid)

	# Every pin needs its own click area.
	var dmap := main_inst.get_node("UILayer/DeckMapOverlay")
	dmap.open_map(0.0, "grand_staircase")
	await process_frame
	await process_frame
	var pins: Dictionary = dmap._drawing._pin_rects
	_assert(pins.size() == db.get_all_locations().size(), "Map shows all %d places" % pins.size())
	var clashes: Array[String] = []
	for a in pins:
		for b in pins:
			if a < b and (pins[a] as Rect2).intersects(pins[b]):
				clashes.append("%s/%s" % [a, b])
	_assert(clashes.is_empty(), "Map click areas are separate %s" % [clashes])
	dmap.close_map()

	# Grand Staircase: A-Deck to Boat Deck and back, on both sides.
	for side in [1.0, -1.0]:
		var label := "starboard" if side > 0.0 else "port"
		player.global_position = Vector3(0.75 * side, 0.05, 2.5)
		await _physics(4)
		await _walk(player, 0.0, 100)
		_assert(absf(player.global_position.y - 1.864) < 0.08 and player.is_on_floor(), "Climbed to the clock landing, %s (y=%.2f)" % [label, player.global_position.y])
		player.global_position = Vector3(0.75 * side, 1.9, -3.25)
		await _walk(player, -90.0 * side, 70)
		_assert(absf(player.global_position.y - 2.88) < 0.08 and player.is_on_floor(), "Climbed to the Boat Deck, %s (y=%.2f)" % [label, player.global_position.y])
		player.global_position = Vector3(3.8 * side, 2.93, -3.25)
		await _walk(player, 90.0 * side, 55) # Farther, and the visitor climbs the opposite flight.
		_assert(absf(player.global_position.y - 1.864) < 0.08, "Came down to the clock landing, %s (x=%.2f, y=%.2f)" % [label, player.global_position.x, player.global_position.y])
		player.global_position = Vector3(0.75 * side, 1.9, -3.1)
		await _walk(player, 180.0, 100)
		_assert(player.global_position.y < 0.08 and player.is_on_floor(), "Came down to A-Deck, %s (y=%.2f)" % [label, player.global_position.y])
		player.global_position = Vector3(4.6 * side, 0.05, -3.25)
		await _walk(player, 90.0 * side, 90)
		_assert(absf(player.global_position.x) > 3.1 and absf(player.global_position.y) < 0.08,
			"Rope closes the %s flight to B-Deck (x=%.2f)" % [label, player.global_position.x])

	# Café: a way at least 0.9 m wide from the door to the far end.
	await imgr.travel_to_location("cafe_parisien", false, true)
	await _physics(4)
	var gap := _narrowest_way(imgr.active_interior_instance, -11.7, 11.2)
	_assert(gap >= 0.9, "Café aisle is at least 0.9 m wide throughout (narrowest %.2f m)" % gap)
	await imgr.exit_current_interior(false, true)


func _test_m2c(main_inst: Node) -> void:
	## Doors, passages and lighting of every 2C room, then each space's own file in
	## tests/m2c/. A file with no LOCATION only has its check() called, on deck.
	print("\n[m2c] Second class, third class and Boiler Room 6")
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var db := root.get_node("FactDatabase")
	state.set_setting("reduced_motion", true, false)
	var specs: Dictionary = {}
	for file in DirAccess.get_files_at("res://tests/m2c"):
		if file.ends_with(".gd"):
			specs[file.get_basename()] = load("res://tests/m2c/" + file).new()
	_assert(specs.has_all(["second_class_library", "second_class_stateroom", "third_class_general_room", "third_class_cabin", "boiler_room", "swimming_bath"]),
		"Every space has a test file")

	# One continuous tour from the Boat Deck: in by each deck door, through every
	# passage and back, and out again. [room, deck portal, zone outside]
	await imgr.travel_to_location("boat_deck", false, true)
	for spec in [["second_class", "SecondClassDoor", "boat_deck"], ["third_class", "ThirdClassDoor", "stern"], ["boiler_room", "BoilerRoomDoor", "bow"], ["swimming_bath", "SwimmingBathDoor", "boat_deck"]]:
		await _tour_room(main_inst, spec[0], spec[1], spec[2])
	state.set_night(true, false)
	for id in ["third_class", "second_class", "boiler_room", "third_class", "boiler_room", "swimming_bath", "second_class"]:
		var arrived: bool = await imgr.travel_to_location(id, false, true)
		await _physics(8)
		_assert(arrived and imgr.active_interior_id == id and player.is_on_floor()
			and player.global_position.distance_to(db.vec3_from_array(db.get_location(id)["spawn_position"])) < 0.12, "Map travel straight to %s by night" % id)
	await imgr.exit_current_interior(false, true)
	state.set_night(false, false)

	var sea_below := {}
	for id: String in specs:
		var spec: RefCounted = specs[id]
		var consts: Dictionary = spec.get_script().get_script_constant_map()
		print("  -- ", id)
		if not consts.has("LOCATION"):
			await spec.check(self, main_inst, null)
			continue
		_assert(await imgr.travel_to_location(consts["LOCATION"], false, true), "%s can be reached" % id)
		if consts["ARRIVAL"] != &"":
			_assert(await imgr.travel_within_interior(consts["ARRIVAL"], "", "", true), "%s has its arrival marker" % id)
		var space: Node3D = imgr.active_space
		_assert(space.name == consts["SPACE"] and space.scene_file_path == "res://scenes/interiors/spaces/%s.tscn" % id, "%s is its own scene" % id)
		await _physics(8)
		_assert(player.is_on_floor() and player._sample_floor_surface() == consts["SURFACE"], "%s floor sounds like %s" % [id, consts["SURFACE"]])
		if space.get_parent().has_node("LocalOceanHorizon"):
			sea_below[id] = player.head.global_position.y - space.get_parent().get_node("LocalOceanHorizon").global_position.y
		await _check_views_and_routes(main_inst, id, consts, space.global_transform, 2)
		await spec.check(self, main_inst, space)
		await imgr.exit_current_interior(false, true)
	_assert(sea_below["third_class_cabin"] < 0.35 * sea_below["third_class_general_room"] and sea_below["second_class_stateroom"] < 0.5 * sea_below["second_class_library"],
		"The sea is much closer from the cabins than from the rooms above %s" % [sea_below])
	_check_settled(main_inst, "After every 2C space")


## Review cameras must have room to stand, and the player must be able to walk every route.
func _check_views_and_routes(main_inst: Node, id: String, consts: Dictionary, origin: Transform3D, layer: int) -> void:
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	# Views given as dictionaries are orbit or free cameras, where nobody stands.
	var views: Array = consts.get("VIEWS", []).filter(func(view: Variant) -> bool: return view is Array)
	var blocked: Array = views.filter(func(view: Array) -> bool: return not imgr._can_stand(origin * (view[1] as Vector3), layer))
	_assert(views.size() > 0 and blocked.is_empty(), "%s review cameras stand clear %s" % [id, blocked])
	for route in consts.get("ROUTES", []):
		for back in [false, true]:
			var points: Array = route[1].duplicate()
			if back:
				points.reverse()
			player.global_position = origin * (points[0] as Vector3)
			await _physics(4)
			var stuck: Array = []
			for point: Vector3 in points.slice(1):
				if not await _walk_to(player, origin * point):
					stuck.append(origin.affine_inverse() * player.global_position)
					break
			_assert(stuck.is_empty(), "%s: walked %s%s %s" % [id, route[0], ", and back" if back else "", stuck])


func _m3_files() -> Array[String]:
	var out: Array[String] = []
	if DirAccess.dir_exists_absolute("res://tests/m3"):
		for file in DirAccess.get_files_at("res://tests/m3"):
			if file.ends_with(".gd"):
				out.append(file.get_basename())
	return out


## Every file in tests/m3/, in the format of tests/m2c/. Each starts in a fresh game with
## default settings, reduced motion on and no discoveries, so sets cannot affect each other.
## LOCATION may also be a place on deck: leave out SPACE and ARRIVAL, and give VIEWS and
## ROUTES in ship coordinates. A file with no LOCATION only has its check() called, on deck.
func _test_m3() -> void:
	print("\n[m3] Milestone 3 content sets")
	var state := root.get_node("GameState")
	for id in _m3_files():
		if _only not in ["", id]:
			continue
		print("  -- ", id)
		var script := load("res://tests/m3/%s.gd" % id) as GDScript
		var spec: Object = script.new() if script != null and script.can_instantiate() else null
		_assert(spec != null and spec.has_method("check"), "%s loads and has a check()" % id)
		if spec == null or not spec.has_method("check"):
			continue
		state.settings = state._default_settings()
		state.reset_progress()
		await _in_main(_test_m3_file.bind(id, spec))


func _test_m3_file(main_inst: Node, id: String, spec: Object) -> void:
	var imgr := main_inst.get_node("InteriorManager")
	var consts: Dictionary = spec.get_script().get_script_constant_map()
	if consts.get("REAL_TIME", false) and "--fixed-fps" in OS.get_cmdline_args():
		_assert(false, "%s measures real time, so run it without --fixed-fps" % id)
		return
	root.get_node("GameState").set_setting("reduced_motion", true, false)
	if not consts.has("LOCATION"):
		await spec.check(self, main_inst, null)
		return
	var there: bool = await imgr.travel_to_location(consts["LOCATION"], false, true)
	_assert(there, "%s can be reached" % id)
	if not there:
		return
	if consts.get("ARRIVAL", &"") != &"":
		_assert(await imgr.travel_within_interior(consts["ARRIVAL"], "", "", true), "%s has its arrival marker" % id)
	var space: Node3D = imgr.active_space if imgr.is_indoors else null
	if consts.has("SPACE"):
		_assert(space != null and space.name == consts["SPACE"], "%s is in %s" % [id, consts["SPACE"]])
	await _physics(8)
	await _check_views_and_routes(main_inst, id, consts, space.global_transform if space else Transform3D.IDENTITY, 2 if space else 1)
	await spec.check(self, main_inst, space)


func _tour_room(main_inst: Node, id: String, deck_door: String, outside: String) -> void:
	var imgr := main_inst.get_node("InteriorManager")
	var atmosphere := main_inst.get_node("AtmosphereController")
	var cam_rig := main_inst.get_node("CameraRig")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var db := root.get_node("FactDatabase")
	var sun := main_inst.get_node("SunLight") as DirectionalLight3D
	var loc: Dictionary = db.get_location(id)
	var back: Vector3 = db.vec3_from_array(loc["exit_return_position"])
	var way_in: Node3D = main_inst.get_node("ShipRoot/InteriorDoorPortals").get_node_or_null(deck_door)
	_assert(way_in != null and way_in.destination_zone == id and way_in.portal_id == loc["portal_pair_id"], "%s has a door on deck" % id)

	player.global_position = back
	await _physics(6)
	_assert(player.is_on_floor() and _flat_distance(player, way_in) < 2.0, "%s return point is on the deck by its door" % id)
	_assert(await _use_door(main_inst, way_in), "%s deck door can be reached and used" % id)
	await _physics(8)
	var spawn: Vector3 = db.vec3_from_array(loc["spawn_position"])
	_assert(imgr.active_interior_id == id and player.is_on_floor() and player.collision_mask == 2 and player.camera.cull_mask == 2
		and state.current_zone_id == id and root.get_node("AudioManager").get_environment_profile() == id, "Inside %s: zone, sound, layers and floor" % id)
	_assert(player.global_position.distance_to(spawn) < 0.12 and _faces(player, loc["spawn_yaw_deg"]), "%s arrival position and facing" % id)

	var room: Node3D = imgr.active_interior_instance
	var horizon := room.get_node_or_null("LocalOceanHorizon") as MeshInstance3D
	_assert((horizon == null) == (not loc.has("window_horizon_height")) and (horizon == null or is_equal_approx(horizon.position.y, -loc["window_horizon_height"])),
		"%s sea level matches its record" % id)
	await _check_space_light(main_inst, "%s, %s" % [id, imgr.active_space.name])

	# Every passage out of the first space, and the one that leads back.
	var first: Node3D = imgr.active_space
	var portals := room.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.is_in_group("door_portal"))
	var captions: Array[String] = []
	var heard := func(text: String, _seconds: float) -> void: captions.append(text)
	state.caption_posted.connect(heard)
	for passage: Node3D in portals.filter(func(n: Node) -> bool: return n.is_room_passage and first.is_ancestor_of(n)):
		for leg in 2:
			var from: Node3D = imgr.active_space
			var door := passage
			if leg == 1:
				door = portals.filter(func(n: Node) -> bool: return n.is_room_passage and from.is_ancestor_of(n))[0]
			var marker: Marker3D = room.find_child(door.target_marker, true, false)
			captions.clear()
			_assert(marker != null and await _use_door(main_inst, door), "%s: %s can be reached and used" % [id, door.name])
			await _physics(8)
			var to: Node3D = imgr.active_space
			_assert(to != from and to.is_ancestor_of(marker) and to.visible and not from.visible, "%s: from %s to %s" % [id, from.name, to.name])
			_assert(captions == [door.arrival_caption] and not door.arrival_caption.is_empty() and door.prompt_question == door.arrival_caption, "Caption: %s" % door.arrival_caption)
			_assert(player.global_position.distance_to(marker.global_position) < 0.12 and _faces(player, marker.global_rotation_degrees.y)
				and player.is_on_floor() and state.current_zone_id == id, "%s: standing at %s, facing its way" % [id, marker.name])
			if leg == 0:
				await _check_space_light(main_inst, "%s, %s" % [id, to.name])
				var pose := player.global_transform
				await cam_rig.enter_orbit(true)
				await process_frame
				var outside_ok: bool = sun.light_cull_mask == 1 and sun.layers == 1
				await cam_rig.exit_orbit(true)
				await process_frame
				_assert(outside_ok and imgr.active_space == to and player.global_transform.is_equal_approx(pose), "%s: orbit from %s and back" % [id, to.name])
		_assert(imgr.active_space == first, "%s: back where the passage began" % id)
	state.caption_posted.disconnect(heard)

	var exits := portals.filter(func(n: Node) -> bool: return n.is_exit_door)
	_assert(exits.size() == 1 and exits[0].destination_zone == outside and first.is_ancestor_of(exits[0]), "%s has one way out, to %s" % [id, outside])
	var titles := portals.filter(func(n: Node) -> bool: return "Marconi" in n.prompt_title or n.prompt_question.is_empty())
	_assert(titles.is_empty(), "%s doors have their own prompts" % id)
	_assert(await _use_door(main_inst, exits[0]), "%s exit can be reached and used" % id)
	await _physics(8)
	_assert(not imgr.is_indoors and state.current_zone_id == outside and player.is_on_floor() and player.collision_mask == 1
		and player.global_position.distance_to(back) < 0.12 and _faces(player, loc["exit_return_yaw_deg"]), "Left %s: position, facing, zone, layers and floor" % id)
	_assert(atmosphere._probes.size() == 3 and atmosphere._room == null and not is_instance_valid(room) and sun.layers == 1, "%s released" % id)


const ENCLOSED := ["marconi_room", "grand_staircase", "cafe_parisien", "second_class", "third_class", "boiler_room", "swimming_bath"]
## The second space of a room, by the marker that leads to it.
const LOWER_SPACE := {"second_class": &"StateroomArrival", "third_class": &"CabinArrival"}


## The whole visit on foot, starting on the Boat Deck and using only the interact key's
## handler: every deck door, both passages, the stairs and the shortcut doors between.
func _test_doors_on_foot(main_inst: Node) -> void:
	print("\n[journeys] On foot from the Boat Deck")
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var portals := main_inst.get_node("ShipRoot/InteriorDoorPortals")
	state.set_setting("reduced_motion", true, false)
	await _physics(8)

	# To the Bridge and back is one walk, with no transfer.
	var transfers := [0]
	var count := func(_zone: String) -> void: transfers[0] += 1
	imgr.transfer_started.connect(count)
	_assert(state.current_zone_id == "boat_deck" and await _walk_along(player, [Vector2(8.1, -70), Vector2(7.9, -72.6), Vector2(4.8, -74)])
		and state.current_zone_id == "bridge", "Walked from the Boat Deck to the Bridge")
	_assert(await _walk_along(player, [Vector2(8.1, -70), Vector2(8.2, -52)]) and state.current_zone_id == "boat_deck" and transfers[0] == 0,
		"Walked back from the Bridge, with no transfer either way")
	imgr.transfer_started.disconnect(count)

	# First class, then aft along the port side to the second-class house.
	_assert(await _there_and_back(main_inst, "MarconiEntranceDoor", "marconi_room", "boat_deck"), "Marconi Room by its door and back")
	await _walk_along(player, [Vector2(6.5, -50.5), Vector2(6.5, -46)])
	_assert(await _there_and_back(main_inst, "GrandStaircaseDoor", "grand_staircase", "boat_deck"), "Grand Staircase by its door and back")
	_assert(await _walk_along(player, [Vector2(6.6, -40.85), Vector2(1.0, -40.4)]) and await _there_and_back(main_inst, "SwimmingBathDoor", "swimming_bath", "boat_deck"), "Swimming Bath by its door and back")
	_assert(await _walk_along(player, [Vector2(-7, -40.85), Vector2(-7, 61.8), Vector2(4.4, 61.8), Vector2(4.4, 65.5)]), "Walked aft to the second-class entrance")
	_assert(await _there_and_back(main_inst, "SecondClassDoor", "second_class", "boat_deck"), "Second class by its door, down to the stateroom, and back")

	# Down two flights to the aft well deck, on each side of the ship.
	for side: float in [1.0, -1.0]:
		var label := "starboard" if side > 0.0 else "port"
		var down := [Vector2(6.8 * side, 74.4), Vector2(6.8 * side, 81.5), Vector2(9 * side, 85.8), Vector2(9 * side, 92.25),
			Vector2(11.3 * side, 92.25), Vector2(11.3 * side, 87.8), Vector2(7.4 * side, 87.8), Vector2(7.4 * side, 95)]
		if side < 0.0:
			await _walk_along(player, [Vector2(6.8, 72.6), Vector2(-6.8, 72.6)])
		_assert(await _walk_along(player, down) and state.current_zone_id == "stern" and player.global_position.y < 9.9, "Walked down to the aft well deck, %s" % label)
		if side < 0.0:
			break
		_assert(await _walk_along(player, [Vector2(6, 97.5), Vector2(3.6, 99), Vector2(3.6, 101.0)]), "Walked to the third-class entrance")
		_assert(await _there_and_back(main_inst, "ThirdClassDoor", "third_class", "stern"), "Third class by its door, down to the cabin, and back")
		var up := down.duplicate()
		up.reverse()
		_assert(await _walk_along(player, [Vector2(3.6, 99), Vector2(6, 97.5)] + up) and player.global_position.y > 17.6, "Walked back up to the Boat Deck, %s" % label)

	# Forward along A-Deck: the café, the glass screen, the brow and the forward well deck.
	_assert(await _walk_along(player, [Vector2(-7.4, 87.8), Vector2(-11.3, 87.8), Vector2(-11.3, 92.25), Vector2(-9, 92.25), Vector2(-9, 85.8),
		Vector2(0, 84), Vector2(12.7, 80), Vector2(12.7, 20), Vector2(10.6, 18.26)]), "Walked up to A-Deck and forward to the café")
	_assert(await _there_and_back(main_inst, "CafeParisienDoor", "cafe_parisien", "promenade"), "Café by its door and back")
	_assert(await _walk_along(player, [Vector2(11.6, 10), Vector2(11.6, -60), Vector2(10.25, -75.8)]), "Walked forward along A-Deck")
	_assert(await _use_door(main_inst, portals.get_node("ADeckScreenPortal_Stbd_In")), "Through the glass screen to the brow")
	var ladder := [Vector2(7.75, -79.5), Vector2(7.75, -86.15), Vector2(9.42, -86.15), Vector2(9.42, -81.8), Vector2(7, -81.8), Vector2(6.4, -90), Vector2(4.4, -92), Vector2(3.6, -94.4)]
	_assert(await _walk_along(player, ladder) and state.current_zone_id == "bow", "Walked down to the forward well deck")
	_assert(await _there_and_back(main_inst, "BoilerRoomDoor", "boiler_room", "bow"), "Boiler Room by its door and back")
	ladder.reverse()
	_assert(await _walk_along(player, ladder) and player.global_position.y > 15.5, "Walked back up to the brow")
	_assert(await _walk_along(player, [Vector2(-7.75, -79.5), Vector2(-7.75, -86.15), Vector2(-9.42, -86.15), Vector2(-9.42, -81.8), Vector2(-7, -81.8), Vector2(-6.4, -90)]),
		"Walked down the port stairs too")
	# Each crane on the well decks stops a visitor where it is drawn, and nowhere else.
	var bumps: Array[String] = []
	for crane: Vector3 in [Vector3(5.2, 10.7, -94.03), Vector3(5.2, 10.3, -82.03), Vector3(5.2, 9.75, 88.47), Vector3(5.2, 10.0, 100.97)]:
		for side: float in [1.0, -1.0]:
			var from := Vector3(crane.x * side, crane.y, crane.z + 2.4 * signf((-88.6 if crane.z < 0.0 else 94.7) - crane.z))
			player.global_position = from
			await _physics(6)
			await _walk_to(player, Vector3(from.x, 0, crane.z), 0.1)
			var gap := absf(player.global_position.z - crane.z)
			if gap < 0.6 or gap > 1.0:
				bumps.append("%s: %.2f m" % [crane, gap])
	_assert(bumps.is_empty(), "All eight well-deck cranes are solid %s" % [bumps])
	_check_settled(main_inst, "After the whole visit on foot")


## Walks through a list of (X, Z) points. Coming off a stair can take a moment to land.
func _walk_along(player: CharacterBody3D, points: Array) -> bool:
	for at: Vector2 in points:
		if not await _walk_to(player, Vector3(at.x, 0, at.y), 0.3):
			await _physics(10)
			if Vector2(player.global_position.x, player.global_position.z).distance_to(at) > 0.4 or not player.is_on_floor():
				printerr("  Stopped at %s on the way to %s" % [player.global_position, at])
				return false
	return true


## In by a deck door, through any passage and back, and out by the room's own exit.
func _there_and_back(main_inst: Node, deck_door: String, id: String, outside: String) -> bool:
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	if not await _use_door(main_inst, main_inst.get_node("ShipRoot/InteriorDoorPortals").get_node(deck_door)):
		return false
	await _physics(8)
	var ok: bool = imgr.active_interior_id == id and state.current_zone_id == id and player.is_on_floor()
	var doors := func(kind: String) -> Array:
		return imgr.active_space.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.is_in_group("door_portal") and n.get(kind))
	if LOWER_SPACE.has(id):
		var first: Node3D = imgr.active_space
		ok = ok and await _use_door(main_inst, doors.call("is_room_passage")[0]) and imgr.active_space != first
		await _physics(8)
		ok = ok and player.is_on_floor() and await _use_door(main_inst, doors.call("is_room_passage")[0]) and imgr.active_space == first
		await _physics(8)
	ok = ok and await _use_door(main_inst, doors.call("is_exit_door")[0])
	await _physics(8)
	var back: Vector3 = root.get_node("FactDatabase").vec3_from_array(root.get_node("FactDatabase").get_location(id)["exit_return_position"])
	return ok and not imgr.is_indoors and state.current_zone_id == outside and player.is_on_floor() and player.global_position.distance_to(back) < 0.15


## By map between every ordered pair of enclosed rooms: 42 trips in one unbroken chain.
func _test_room_to_room(main_inst: Node) -> void:
	print("\n[journeys] Every ordered pair of enclosed rooms")
	var imgr := main_inst.get_node("InteriorManager")
	var state := root.get_node("GameState")
	state.set_setting("reduced_motion", true, false)
	await imgr.travel_to_location(ENCLOSED[0], false, true)
	var done := {}
	for i in ENCLOSED.size():
		for j in range(i + 1, ENCLOSED.size()):
			for to: String in [ENCLOSED[j], ENCLOSED[i] if j < ENCLOSED.size() - 1 else ENCLOSED[(i + 1) % (ENCLOSED.size() - 1)]]:
				var from: String = imgr.active_interior_id
				if from == to:
					continue
				state.set_night(done.size() % 2 == 1, false)
				# Leave from the lower space on alternate trips.
				if LOWER_SPACE.has(from) and done.size() % 4 < 2:
					await imgr.travel_within_interior(LOWER_SPACE[from], "", "", true)
				var ok: bool = await imgr.travel_to_location(to, false, true)
				await _physics(6)
				var faults := _room_faults(main_inst, to)
				_assert(ok and not done.has([from, to]) and faults.is_empty(), "%s to %s %s" % [from, to, faults])
				done[[from, to]] = true
	_assert(done.size() == 42, "All 42 ordered trips made")
	await imgr.exit_current_interior(false, true)
	await _physics(4)
	_assert(_solids_on(main_inst, 2).is_empty() and imgr.active_space == null, "No room colliders left on deck")
	_check_settled(main_inst, "After 42 trips")


## Everything that must be true inside a room: one room, one camera, its own probes,
## and no collider that belongs to anything else.
func _room_faults(main_inst: Node, id: String) -> Array[String]:
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var room: Node3D = imgr.active_interior_instance
	var faults: Array[String] = []
	if imgr.active_interior_id != id or main_inst.get_node("InteriorRoot").get_children() != [room]:
		return ["rooms"]
	if main_inst.get_node("CameraRig").get_active_camera_count() != 1 or not player.camera.current or player.camera.cull_mask != 2:
		faults.append("camera")
	if not player.is_on_floor() or player.controls_locked or player.collision_mask != 2:
		faults.append("visitor")
	if root.get_node("AudioManager").get_environment_profile() != id or root.get_node("GameState").current_zone_id != id:
		faults.append("zone or sound")
	var want := 3
	for space in RoomLighting.spaces_in(room):
		want += (space.get_node("RoomLighting") as RoomLighting).probe_centers.size()
		if space.visible != (space == imgr.active_space):
			faults.append("space shown")
	var probes := main_inst.find_children("*", "ReflectionProbe", true, false)
	if probes.size() != want or main_inst.get_node("AtmosphereController")._probes.size() != want:
		faults.append("%d probes, not %d" % [probes.size(), want])
	var solids := _solids_on(main_inst, 2)
	if solids.is_empty() or solids.any(func(body: Node) -> bool: return not room.is_ancestor_of(body)):
		faults.append("colliders")
	return faults


## Bodies that the physics server itself finds on a layer, other than the player.
func _solids_on(main_inst: Node, layer: int) -> Array:
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = BoxShape3D.new()
	fit.shape.size = Vector3.ONE * 400.0
	fit.collision_mask = layer
	fit.exclude = [main_inst.get_node("Player").get_rid()]
	var out := {}
	for hit in main_inst.get_node("ShipRoot").get_world_3d().direct_space_state.intersect_shape(fit, 4096):
		out[hit["collider"]] = true
	return out.keys()


func _test_failures_in_new_rooms(main_inst: Node) -> void:
	print("\n[journeys] Failed and blocked travel around the new rooms")
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	var state := root.get_node("GameState")
	var db := root.get_node("FactDatabase")
	state.set_setting("reduced_motion", true, false)
	_add_place("f15_missing", "res://tests/fixtures/f01_no_such_room.tscn")
	_add_place("f15_blocked", "res://tests/fixtures/f01_blocked_room.tscn")
	_add_place("f15_not_a_room", "res://tests/fixtures/f01_not_a_room.tscn")
	for start in ["second_class", "second_class lower", "third_class", "third_class lower", "boiler_room", "swimming_bath"]:
		var id: String = start.get_slice(" ", 0)
		await imgr.travel_to_location(id, false, true)
		if start.ends_with("lower"):
			await imgr.travel_within_interior(LOWER_SPACE[id], "", "", true)
		await _physics(8)
		var before := _place_snapshot(main_inst)
		var kept := true
		for bad in ["f15_missing", "f15_blocked", "f15_not_a_room"]:
			for instant in [true, false]:
				kept = not await imgr.travel_to_location(bad, false, instant) and _place_snapshot(main_inst) == before and kept
		await _physics(8)
		_assert(kept and player.is_on_floor(), "Six failed trips from %s change nothing %s" % [start, _differences(before, _place_snapshot(main_inst))])

		# The passage and the way out, each blocked and then cleared.
		var target: Vector3
		if LOWER_SPACE.has(id) and not start.ends_with("lower"):
			target = (imgr.active_interior_instance.find_child(LOWER_SPACE[id], true, false) as Node3D).global_position
			var lid := _obstacle(main_inst, target + Vector3.UP, Vector3(8, 4, 8), 2)
			await _physics(2)
			_assert(not await imgr.travel_within_interior(LOWER_SPACE[id], "", "", true) and _place_snapshot(main_inst) == before, "Blocked passage from %s changes nothing" % id)
			lid.free()
		target = db.vec3_from_array(db.get_location(id)["exit_return_position"])
		var cover := _obstacle(main_inst, target + Vector3.UP, Vector3(6, 4, 6), 1)
		await _physics(2)
		_assert(not await imgr.exit_current_interior(false, true) and _place_snapshot(main_inst) == before, "Blocked way out of %s changes nothing" % start)
		cover.free()
		await _physics(2)
		_assert(await imgr.exit_current_interior(false, true) and not imgr.is_indoors, "Left %s once it was clear" % start)
		_check_settled(main_inst, "After failures in %s" % start)

	# Each new room's own arrival point, blocked by a crate and then completely.
	for from in ["boat_deck", "cafe_parisien"]:
		for id in LOWER_SPACE.keys() + ["boiler_room", "swimming_bath"]:
			await imgr.travel_to_location(from, false, true)
			await _physics(4)
			var spawn: Vector3 = db.vec3_from_array(db.get_location(id)["spawn_position"])
			var held := _place_snapshot(main_inst)
			# The café shares these coordinates, so give it no time to notice the obstacle.
			var wall := _obstacle(main_inst, spawn + Vector3.UP, Vector3(7, 4, 7), 2)
			var refused: bool = not await imgr.travel_to_location(id, false, true)
			_assert(refused and _differences(held, _place_snapshot(main_inst)).filter(func(key: String) -> bool: return key != "pose").is_empty(),
				"%s from %s is refused while its arrival point is blocked" % [id, from])
			wall.free()
			var crate := _obstacle(main_inst, spawn + Vector3.UP, Vector3(0.5, 2, 0.5), 2)
			var ok: bool = await imgr.travel_to_location(id, false, true)
			var off := player.global_position.distance_to(spawn)
			crate.free()
			await _physics(8)
			_assert(ok and off > 0.3 and off < 1.3 and player.is_on_floor(), "%s from %s: placed beside a crate (%.2f m)" % [id, from, off])

	# Without a fade, a room is freed before the next look for targets, at any point in
	# its 0.05 s cycle. Its door must not leave a prompt that no longer works.
	var stuck: Array[int] = []
	for phase in 4:
		await imgr.travel_to_location("boiler_room", false, true)
		var exit: Node3D = imgr.active_space.get_node("BoilerRoomExitDoor")
		await _walk_to(player, exit.global_position, 0.95)
		player.set_look_angles(0.0, 0.0)
		await _physics(8 + phase)
		var aimed: bool = player.get_selected_target() == exit
		main_inst._on_interact_requested()
		await _physics(8)
		main_inst._on_interact_requested()
		if not aimed or is_instance_valid(exit) or main_inst.get_node("UILayer/HUD")._prompt_panel.visible or typeof(player._selected_target) != TYPE_NIL:
			stuck.append(phase)
	_assert(stuck.is_empty(), "A door's prompt goes away with its room, whenever it is used %s" % [stuck])
	for id in ["f15_missing", "f15_blocked", "f15_not_a_room"]:
		db.locations_by_id.erase(id)


## In every space: look from outside, change the time of day there, save, close the
## game and open it again.
func _test_reopening() -> void:
	print("\n[journeys] Orbit, day and night, saving and reopening in every space")
	var state := root.get_node("GameState")
	var places := ["boat_deck", "bridge"]
	for id: String in ENCLOSED:
		places.append(id)
		if LOWER_SPACE.has(id):
			places.append(id + " lower")
	for place: String in places:
		var id := place.get_slice(" ", 0)
		state.reset_progress()
		state.set_night(false, false)
		await _in_main(func(main_inst: Node) -> void:
			var imgr := main_inst.get_node("InteriorManager")
			var cam_rig := main_inst.get_node("CameraRig")
			var player := main_inst.get_node("Player") as CharacterBody3D
			state.set_setting("reduced_motion", true, false)
			var there: bool = await imgr.travel_to_location(id, false, true)
			if place.ends_with("lower"):
				there = there and await imgr.travel_within_interior(LOWER_SPACE[id], "", "", true)
			await _physics(8)
			var pose := player.global_transform
			var space: Node3D = imgr.active_space
			await cam_rig.enter_orbit(true)
			await process_frame
			var outside: bool = cam_rig.get_active_camera_count() == 1 and main_inst.get_node("ShipRoot").visible and not main_inst.get_node("InteriorRoot").visible
			state.set_night(true, false)
			await cam_rig.exit_orbit(true)
			await process_frame
			var back: bool = cam_rig.get_active_camera_count() == 1 and player.global_transform.is_equal_approx(pose) and imgr.active_space == space
			if space != null and space.get_node("RoomLighting").fixed_blend < 0.0:
				back = back and main_inst.get_node("AtmosphereController")._room_shell.all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("night_mix") == 1.0)
			_assert(there and outside and back, "%s: orbit, nightfall outside, and back to the same spot" % place)
			state.mark_fact_discovered("third_class_piano"))
		# A new game reads only the file.
		state.discovered_facts.clear()
		state.is_night = false
		state.last_safe_waypoint = "boat_deck"
		var ok: bool = state.load_state() and state.is_night and state.last_safe_waypoint == id
		var main_inst := (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(main_inst)
		await _physics(8)
		var atmosphere := main_inst.get_node("AtmosphereController")
		# Every game opens on the Boat Deck, whatever the saved waypoint.
		ok = ok and state.is_fact_discovered("third_class_piano") and atmosphere._night_blend == 1.0
		ok = ok and main_inst.get_node("Player").is_on_floor() and state.current_zone_id == "boat_deck"
		ok = ok and await main_inst.interior_manager.travel_to_location(id, false, true)
		await _physics(8)
		_assert(ok and state.current_zone_id == id and main_inst.get_node("Player").is_on_floor(), "%s: saved, reopened at night on deck, and visited again" % place)
		main_inst.queue_free()
		await _physics(4)
	state.set_night(false, false)


## 20 visits to every enclosed room, with nothing left behind.
func _test_repeated_visits(main_inst: Node) -> void:
	print("\n[journeys] Twenty visits to every enclosed room")
	var imgr := main_inst.get_node("InteriorManager")
	root.get_node("GameState").set_setting("reduced_motion", true, false)
	for id: String in ENCLOSED:
		var nodes: Array[int] = []
		var memory: Array[float] = []
		var objects: Array[int] = []
		var people := 0
		for visit in 20:
			var ok: bool = await imgr.travel_to_location(id, false, true)
			if LOWER_SPACE.has(id):
				ok = ok and await imgr.travel_within_interior(LOWER_SPACE[id], "", "", true)
			people = get_nodes_in_group("person").filter(func(p: Node) -> bool: return p.get("render_layer") == 2 and p.is_inside_tree()).size()
			ok = ok and await imgr.exit_current_interior(false, true)
			if not ok:
				_assert(false, "Visit %d to %s" % [visit + 1, id])
				return
			for _i in 3:
				await process_frame
			nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) + Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
			objects.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
			memory.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		# The first visits fill caches. After that nothing may grow.
		_assert(people > 0, "%s: %d people are there on each visit" % [id, people])
		_assert(nodes[-1] == nodes[0] and objects[-1] <= objects[4] and memory[-1] - memory[4] < 1.0,
			"%s: %d nodes after each of 20 visits, %+d objects and %+.2f MB from visit 5 to 20" % [id, nodes[-1], objects[-1] - objects[4], memory[-1] - memory[4]])



## Walks up to a door, looks at it and presses the real interact key's handler.
func _use_door(main_inst: Node, door: Node3D) -> bool:
	var imgr := main_inst.get_node("InteriorManager")
	var player := main_inst.get_node("Player") as CharacterBody3D
	if not await _walk_to(player, door.global_position, 0.95):
		return false
	var aim: Vector3 = door.get_approach_position() - player.head.global_position
	player.set_look_angles(atan2(-aim.x, -aim.z), atan2(aim.y, Vector2(aim.x, aim.z).length()))
	await _physics(8)
	if player.get_selected_target() != door:
		return false
	var done := []
	imgr.transfer_finished.connect(func(_zone: String, ok: bool) -> void: done.append(ok), CONNECT_ONE_SHOT)
	main_inst._on_interact_requested()
	await _until(func() -> bool: return not done.is_empty())
	return done == [true]


## Walks in a straight line. Returns whether the player got within `reach` of the point.
func _walk_to(player: CharacterBody3D, point: Vector3, reach := 0.15) -> bool:
	var left := func() -> float: return Vector2(point.x - player.global_position.x, point.z - player.global_position.z).length()
	var frames := int(left.call() / 4.4 * 60.0 * 1.5) + 20
	player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	while left.call() > reach and frames > 0:
		var way := point - player.global_position
		player.set_look_angles(atan2(-way.x, -way.z), 0.0)
		await physics_frame
		frames -= 1
	Input.action_release("move_forward")
	player.velocity = Vector3.ZERO
	var arrived: bool = left.call() <= reach
	await _physics(2)
	return arrived and player.is_on_floor()


func _faces(player: Node3D, yaw_deg: float) -> bool:
	return absf(angle_difference(player.rotation.y, deg_to_rad(yaw_deg))) < 0.01


## The active space must be lit by its own node, by night and by day.
func _check_space_light(main_inst: Node, label: String) -> void:
	var space: Node3D = main_inst.get_node("InteriorManager").active_space
	var atmosphere := main_inst.get_node("AtmosphereController")
	var sun := main_inst.get_node("SunLight") as DirectionalLight3D
	var lighting: RoomLighting = space.get_node("RoomLighting")
	var ok := true
	for night in [true, false]:
		root.get_node("GameState").set_night(night, false)
		await process_frame
		ok = ok and atmosphere._room == lighting and is_equal_approx(atmosphere._env.ambient_light_energy, lighting.ambient(float(night)))
		ok = ok and sun.light_cull_mask == 2 and sun.layers == (2 if lighting.live_sun else 1)
		ok = ok and lighting._glowing.size() == lighting.glow.size()
		var look: float = lighting.fixed_blend if lighting.fixed_blend >= 0.0 else float(night)
		ok = ok and is_equal_approx(atmosphere._env.adjustment_contrast, lerpf(1.075, 1.016, look)) and is_equal_approx(atmosphere._env.glow_intensity, lerpf(0.4, 0.92, look))
	var own_probes: Array = atmosphere._probes.filter(func(p: Node) -> bool: return space.is_ancestor_of(p))
	_assert(ok and own_probes.size() == lighting.probe_centers.size() and own_probes.size() > 0, "%s: own lamps, sun, ambient light and probes" % label)


func _check_deck_view(room: Node3D, ship: Node3D) -> void:
	## The windows must show the ship's own deck, in place and in its own finishes.
	var view := room.get_node("DeckView") as DeckView
	_assert(view.borrow_finishes(ship).is_empty(), "Every material in the deck view exists on the ship")
	var planks := view.find_child("View_deck_planks", true, false) as MeshInstance3D
	var finish := planks.get_active_material(0) as ShaderMaterial
	_assert(finish != null and finish.shader.resource_path.ends_with("deck.gdshader") and planks.layers == 2,
		"Deck outside the staircase windows is planked and drawn indoors")
	var on_ship := ship.find_child("BoatDeck", true, false) as MeshInstance3D
	_assert(on_ship.get_active_material(0) == finish or on_ship.mesh.surface_get_material(0).resource_name != "deck_planks",
		"Deck view shares the ship's finish")
	var box := planks.global_transform * planks.get_aabb()
	_assert(absf(box.position.z - (-76.6 + 45.53)) < 0.5 and box.end.x > 13.0 and box.position.x < -13.0, "Deck view lines up with the ship")
	for mi: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		for face in mi.mesh.get_faces():
			var p := mi.global_transform * face
			if absf(p.x) < 5.35 and absf(p.z) < 3.9:
				_assert(false, "%s intrudes into the room at %s" % [mi.name, p])
				return
	_assert(true, "Nothing from the deck view intrudes into the room")


func _check_room_lighting(room_id: String, room: Node3D, atmosphere: Node, cam_rig: Node, state: Node, sun: DirectionalLight3D) -> void:
	var lighting: Node = room.get_node("RoomLighting")
	var sea: ShaderMaterial = (room.get_node("LocalOceanHorizon") as MeshInstance3D).material_override
	_assert(lighting.shells.size() > 0 and lighting._glowing.size() == lighting.glow.size(), "%s baked and glowing finishes found" % room_id)
	_assert(sun.light_cull_mask == 2 and sun.layers == 2, "Sun reaches into %s" % room_id)
	for night in [true, false]:
		state.set_night(night, false)
		_assert(_room_matches(lighting, sea, atmosphere, float(night)), "%s glass, lamps and sea follow %s" % [room_id, "night" if night else "day"])
	# Change the time of day while looking at the ship from outside.
	await cam_rig.enter_orbit(true)
	await process_frame
	_assert(sun.light_cull_mask == 1 and sun.layers == 1, "Orbit from %s lights the ship" % room_id)
	state.set_night(true, false)
	await cam_rig.exit_orbit(true)
	await process_frame
	_assert(sun.layers == 2 and _room_matches(lighting, sea, atmosphere, 1.0), "%s matches the time of day set in orbit" % room_id)
	state.set_night(false, false)


func _room_matches(lighting: Node, sea: ShaderMaterial, atmosphere: Node, t: float) -> bool:
	for shell in lighting.shells:
		if shell.get_shader_parameter("night_mix") != t:
			return false
	for entry in lighting._glowing:
		if not is_equal_approx(entry[0].emission_energy_multiplier, entry[1].y if t > 0.5 else entry[1].x):
			return false
	return sea.get_shader_parameter("night_mix") == t and atmosphere._sky_mat.get_shader_parameter("night_mix") == t


## Waits until `condition` is true, however long loading takes. Returns false after 30 seconds
## of real time.
func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await physics_frame
	return true


func _physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _walk(player: CharacterBody3D, yaw_deg: float, frames: int) -> void:
	player.velocity = Vector3.ZERO
	player.set_look_angles(deg_to_rad(yaw_deg), 0.0)
	Input.action_press("move_forward")
	await _physics(frames)
	Input.action_release("move_forward")
	await _physics(8)


func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


## Width of the tightest point on the best way along a room, from its collision boxes.
## Slices the room every 5 cm. Free gaps in neighbouring slices join if they overlap.
func _narrowest_way(room: Node3D, from_z: float, to_z: float) -> float:
	var solids: Array[Rect2] = []
	var data: PackedVector3Array = room.get_node("InteriorColliders").boxes
	for i in range(0, data.size(), 2):
		var c := data[i]
		var s := data[i + 1]
		if c.y + s.y * 0.5 > 0.1 and c.y - s.y * 0.5 < 1.7:
			solids.append(Rect2(c.x - s.x * 0.5, c.z - s.z * 0.5, s.x, s.z))
	var ways: Array = [] # Each is [left, right, narrowest so far]
	var z := from_z
	while z <= to_z:
		var gaps := [[-2.6, 2.6]] # Outer faces of the side walls, which the wall boxes then trim.
		for r in solids:
			if z < r.position.y or z > r.end.y:
				continue
			var cut := []
			for g in gaps:
				if r.end.x <= g[0] or r.position.x >= g[1]:
					cut.append(g)
					continue
				if r.position.x > g[0]:
					cut.append([g[0], r.position.x])
				if r.end.x < g[1]:
					cut.append([r.end.x, g[1]])
			gaps = cut
		var next := []
		for g in gaps:
			var best := 0.0
			if z == from_z:
				best = g[1] - g[0]
			for w in ways:
				# Moving on needs the shared width, not just each gap's own.
				best = maxf(best, minf(w[2], minf(g[1], w[1]) - maxf(g[0], w[0])))
			if best > 0.0:
				next.append([g[0], g[1], best])
		ways = next
		z += 0.05
	var out := 0.0
	for w in ways:
		out = maxf(out, w[2])
	return out


func _count_nonempty_meshes(node: Node) -> int:
	if node == null:
		return 0
	var count := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			count += 1
	for c in node.get_children():
		count += _count_nonempty_meshes(c)
	return count
