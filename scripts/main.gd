extends Node3D

## Root coordinator for RMS Titanic 3D Explorer (Milestone 1).
## Connects PlayerController, CameraRig, InteriorManager, AtmosphereController,
## InputRouter, interactive props, and all Edwardian UI overlays.

@onready var ship_root: Node3D = $ShipRoot
@onready var interior_root: Node3D = $InteriorRoot
@onready var player: CharacterBody3D = $Player
@onready var orbit_rig: Node3D = $OrbitRig
@onready var atmosphere: Node3D = $AtmosphereController
@onready var interior_manager: Node = $InteriorManager
@onready var camera_rig: Node = $CameraRig
@onready var input_router: Node = $InputRouter

@onready var hud: Control = $UILayer/HUD
@onready var telegraph_overlay: PanelContainer = $UILayer/TelegraphOverlay
@onready var dossier_panel: PanelContainer = $UILayer/FactDossierPanel
@onready var captains_log: PanelContainer = $UILayer/CaptainsLog
@onready var deck_map: PanelContainer = $UILayer/DeckMapOverlay
@onready var pause_menu: PanelContainer = $UILayer/PauseSettings

var _active_telegraph: Node = null


func _ready() -> void:
	# Apply high-res procedural PBR maps & crisp dial textures, then register Day/Night emitters
	MaterialEnhancer.enhance_exterior(ship_root)
	var ext_slot := ship_root.get_node_or_null("ExteriorVisualSlot")
	if ext_slot != null and atmosphere.has_method("register_exterior_root"):
		atmosphere.register_exterior_root(ext_slot)

	# Place explorer at Boat Deck starting position facing forward toward the Navigating Bridge
	var start_loc := FactDatabase.get_location("boat_deck")
	var spawn := FactDatabase.vec3_from_array(start_loc.get("spawn_position", [8.1, 18.08, -62.5]))
	var yaw_deg := float(start_loc.get("spawn_yaw_deg", 18.0))
	player.global_position = spawn
	if player.has_method("set_look_angles"):
		player.set_look_angles(deg_to_rad(yaw_deg), deg_to_rad(-2.0))
	GameState.set_zone("boat_deck")

	# Bind Engine Order Telegraph prop on the open Bridge
	_active_telegraph = ship_root.find_child("BridgeEngineTelegraph", true, false)
	if _active_telegraph != null:
		telegraph_overlay.bind_telegraph(_active_telegraph)
		_active_telegraph.interaction_closed.connect(_on_telegraph_closed)

	_connect_signals()

	# First-visit Welcome banner (skip automatically in headless tests)
	if DisplayServer.get_name() != "headless" and not GameState.has_completed_welcome:
		var wp: PanelContainer = hud.show_welcome()
		camera_rig.frame_welcome(wp)
		input_router.push_panel(wp)
	else:
		input_router.capture_mouse_for_walk()


func _connect_signals() -> void:
	player.target_changed.connect(hud.update_target_prompt)
	camera_rig.mode_changed.connect(hud.set_camera_mode_display)

	input_router.interact_requested.connect(_on_interact_requested)
	input_router.toggle_map_requested.connect(_on_toggle_map)
	input_router.toggle_log_requested.connect(_on_toggle_log)
	input_router.toggle_pause_requested.connect(_on_toggle_pause)
	input_router.close_top_panel_requested.connect(_on_close_top_panel)
	input_router.exit_interaction_requested.connect(_on_exit_interaction)

	hud.welcome_choice_made.connect(_on_welcome_choice)
	hud.post_discovery_open_log.connect(_open_log_panel)

	telegraph_overlay.read_dossier_requested.connect(func() -> void:
		if _active_telegraph != null:
			_active_telegraph.end_interaction(true)
	)
	telegraph_overlay.exit_requested.connect(_on_exit_interaction)

	dossier_panel.closed.connect(func() -> void:
		input_router.pop_panel(dossier_panel)
		camera_rig.exit_inspect_focus()
	)
	dossier_panel.open_log_requested.connect(_open_log_panel)
	dossier_panel.try_interaction_requested.connect(_start_interaction_by_id)

	captains_log.closed.connect(func() -> void: input_router.pop_panel(captains_log))
	captains_log.open_fact_requested.connect(func(fid: String) -> void: _open_dossier_for_fact(fid, null))
	captains_log.locate_zone_requested.connect(func(zid: String) -> void: _open_map_panel(zid))

	deck_map.closed.connect(func() -> void: input_router.pop_panel(deck_map))
	deck_map.travel_requested.connect(_on_map_travel_requested)
	deck_map.guide_route_requested.connect(func() -> void: GameState.start_route("follow_a_message"))

	pause_menu.closed.connect(func() -> void: input_router.pop_panel(pause_menu))
	pause_menu.return_safe_spot_requested.connect(_on_return_safe_spot)

	interior_manager.transfer_failed.connect(func(msg: String) -> void:
		GameState.post_caption(msg, 4.5)
	)


func _on_welcome_choice(start_guided: bool) -> void:
	GameState.has_completed_welcome = true
	if start_guided:
		GameState.start_route("follow_a_message")
		GameState.post_caption("Route started: Follow a Message — walk forward onto the Navigating Bridge.", 4.5)
	else:
		GameState.save_state()
	input_router.clear_panels()
	input_router.capture_mouse_for_walk()


func _on_interact_requested() -> void:
	var target: Node = player.get_selected_target()
	if target == null:
		return
	if target.is_in_group("door_portal"):
		if bool(target.get("is_room_passage")):
			interior_manager.travel_within_interior(
				target.get("target_marker"),
				str(target.get("shortcut_sfx")),
				str(target.get("arrival_caption"))
			)
		elif bool(target.get("is_exterior_shortcut")):
			interior_manager.travel_to_exterior_point(
				str(target.get("destination_zone")),
				target.get("target_position"),
				float(target.get("target_yaw_deg")),
				true,
				false,
				str(target.get("shortcut_sfx")),
				str(target.get("arrival_caption"))
			)
		elif bool(target.get("is_exit_door")):
			interior_manager.exit_current_interior(true)
		else:
			interior_manager.travel_to_location(str(target.get("destination_zone")), true)
		return
	if target.is_in_group("fact_hotspot"):
		var fid := str(target.get("fact_id"))
		var fact := FactDatabase.get_fact(fid)
		var iid := str(fact.get("interaction_id", ""))
		if not iid.is_empty():
			_start_interaction_by_id(iid, target)
		else:
			_open_dossier_for_fact(fid, target)


func _start_interaction_by_id(interaction_id: String, hotspot: Node = null) -> void:
	if interaction_id == "engine_telegraph" and _active_telegraph != null:
		var hs := hotspot if hotspot != null else _find_hotspot_by_fact("bridge_engine_telegraphs")
		if hs != null:
			if hs.has_method("set_suppressed"):
				hs.set_suppressed(true)
			var layer := 2 if bool(hs.get("interior_target")) else 1
			camera_rig.enter_inspect_focus(hs.get_camera_pose_position(), hs.get_focus_target_position(), layer)
		input_router.set_active_interaction(_active_telegraph)
		_active_telegraph.start_interaction()
		telegraph_overlay.open_overlay()


func _on_telegraph_closed(open_dossier: bool) -> void:
	telegraph_overlay.close_overlay()
	input_router.set_active_interaction(null)
	var hs := _find_hotspot_by_fact("bridge_engine_telegraphs")
	if hs != null and hs.has_method("set_suppressed"):
		hs.set_suppressed(false)
	if open_dossier:
		_open_dossier_for_fact("bridge_engine_telegraphs", hs)
	else:
		camera_rig.exit_inspect_focus()


func _on_exit_interaction() -> void:
	if _active_telegraph != null and input_router.has_active_interaction():
		_active_telegraph.end_interaction(false)


func _open_dossier_for_fact(fact_id: String, hotspot: Node) -> void:
	if hotspot != null and hotspot.has_method("get_camera_pose_position"):
		var layer := 2 if bool(hotspot.get("interior_target")) else 1
		camera_rig.enter_inspect_focus(hotspot.get_camera_pose_position(), hotspot.get_focus_target_position(), layer)
	dossier_panel.open_fact(fact_id)
	input_router.push_panel(dossier_panel)


func _open_log_panel() -> void:
	_close_all_panels()
	captains_log.open_log()
	input_router.push_panel(captains_log)


func _open_map_panel(highlight_zone: String = "") -> void:
	_close_all_panels()
	var heading := float(player.get_heading_degrees()) if player.has_method("get_heading_degrees") else 0.0
	deck_map.open_map(heading, highlight_zone)
	input_router.push_panel(deck_map)


func _on_toggle_map() -> void:
	if deck_map.visible:
		deck_map.close_map()
	else:
		_open_map_panel()


func _on_toggle_log() -> void:
	if captains_log.visible:
		captains_log.close_log()
	else:
		_open_log_panel()


func _on_toggle_pause() -> void:
	if pause_menu.visible:
		pause_menu.close_menu()
	else:
		_close_all_panels()
		pause_menu.open_menu()
		input_router.push_panel(pause_menu)


func _on_close_top_panel() -> void:
	var top: Control = input_router.get_top_panel()
	if top == null:
		return
	if top == dossier_panel:
		dossier_panel.close_dossier()
	elif top == captains_log:
		captains_log.close_log()
	elif top == deck_map:
		deck_map.close_map()
	elif top == pause_menu:
		pause_menu.close_menu()
	else:
		# Welcome panel
		_on_welcome_choice(false)


func _close_all_panels() -> void:
	if dossier_panel.visible:
		dossier_panel.close_dossier()
	if captains_log.visible:
		captains_log.close_log()
	if deck_map.visible:
		deck_map.close_map()
	if pause_menu.visible:
		pause_menu.close_menu()
	hud.hide_welcome()
	input_router.clear_panels()


func _on_map_travel_requested(zone_id: String) -> void:
	if camera_rig.get_mode_name() == "orbit":
		await camera_rig.exit_orbit(true)
	await interior_manager.travel_to_location(zone_id, false)
	input_router.capture_mouse_for_walk()


func _on_return_safe_spot() -> void:
	if camera_rig.get_mode_name() == "orbit":
		await camera_rig.exit_orbit(true)
	await interior_manager.travel_to_location(GameState.last_safe_waypoint, false)
	input_router.capture_mouse_for_walk()


func _find_hotspot_by_fact(fact_id: String) -> Node:
	for n in get_tree().get_nodes_in_group("fact_hotspot"):
		if str(n.get("fact_id")) == fact_id:
			return n
	return null
