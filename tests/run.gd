extends SceneTree

## Milestone 1 automated headless verification suite.
## Run with: godot --headless --script res://tests/run.gd

var _failures: Array[String] = []
var _passed: int = 0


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
	print("\n=== RMS Titanic 3D Explorer — Milestone 1 Automated Verification ===")
	_test_alignment_report_and_colliders()
	_test_data_integrity()
	root.get_node("GameState").save_path = "user://test_route_save.json"
	_test_save_persistence_and_recovery()
	await _test_full_m1_route_and_systems()
	for path in ["user://test_route_save.json", "user://test_route_save.json.bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("\n=== Summary: %d passed, %d failed ===" % [_passed, _failures.size()])
	if _failures.is_empty():
		print("ALL MILESTONE 1 HEADLESS CHECKS PASSED.")
		quit(0)
	else:
		printerr("MILESTONE 1 VERIFICATION FAILED:")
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
	for zid in ["bow", "crows_nest", "bridge", "boat_deck", "marconi_room", "promenade", "stern"]:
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
	var test_path := "user://test_m1_save.json"
	var test_bak := test_path + ".bak"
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


func _test_full_m1_route_and_systems() -> void:
	print("\n[4/4] Scene Instantiation, Route, Telegraph, Door Portal & Indoor Orbit")
	var main_packed := ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_assert(main_packed != null, "scenes/main.tscn loaded as PackedScene")
	if main_packed == null:
		return

	var main_inst := main_packed.instantiate()
	root.add_child(main_inst)
	await process_frame
	await physics_frame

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
	_assert(light_rig.find_children("*", "MultiMeshInstance3D", true, false).size() == 3, "Smoke on three working funnels")
	_assert(ext_slot.has_node("ShipDetail"), "Batched railings and deck fittings loaded")
	for part in ["EntranceDoor", "CompassCard", "BoatGear_BoatCanvas", "BulkheadLamp"]:
		_assert(_count_nonempty_meshes(ext_slot.find_child(part, true, false)) > 0, part + " has geometry")
	var canvas := ext_slot.find_child("BoatGear_BoatCanvas", true, false) as MeshInstance3D
	if canvas:
		var fabric := canvas.get_active_material(0) as StandardMaterial3D
		_assert(fabric != null and fabric.normal_enabled and fabric.normal_texture.get_width() == 2048, "Canvas uses the 2K weave")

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

	# Verify ground contact & capsule clearance across full M2A bow-to-stern walking route & stairs
	var player_check := main_inst.get_node("Player") as CharacterBody3D
	var waypoints := [
		["Bow Prow", Vector3(0.0, 15.65, -129.0)],
		["Forecastle", Vector3(2.1, 15.24, -122.0)],
		["Forecastle Stair", Vector3(7.4, 12.20, -94.2)],
		["Forward Well Deck", Vector3(7.4, 10.62, -90.5)],
		["Foremast Access Platform", Vector3(1.66, 11.48, -90.5)],
		["Crow's Nest Floor", Vector3(0.0, 28.52, -90.52)],
		["Fwd Well Switchback Lower", Vector3(9.5, 11.65, -83.4)],
		["Fwd Well Switchback Landing", Vector3(8.6, 13.02, -85.85)],
		["Fwd Well Switchback Upper", Vector3(7.75, 14.40, -83.0)],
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
		["Aft Well Switchback Upper", Vector3(9.0, 13.85, 89.0)],
		["Aft Well Switchback Landing", Vector3(10.1, 12.46, 91.9)],
		["Aft Well Switchback Lower", Vector3(11.3, 11.12, 89.3)],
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

	main_inst.queue_free()
	for player_node in am.get_children():
		if player_node is AudioStreamPlayer:
			player_node.stop()
	# Allow the audio mixer to release active WAV playbacks before shutdown.
	await create_timer(0.2).timeout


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
