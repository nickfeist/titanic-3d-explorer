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
@onready var dossier_panel: PanelContainer = $UILayer/FactDossierPanel
@onready var captains_log: PanelContainer = $UILayer/CaptainsLog
@onready var deck_map: PanelContainer = $UILayer/DeckMapOverlay
@onready var pause_menu: PanelContainer = $UILayer/PauseSettings

## The bridge telegraph's panel. The other activities' panels are made when they start.
var telegraph_overlay: PanelContainer
var exterior_effects: ExteriorEffects

const DEFAULT_REACH := 3.0

var _active_interaction: MiniInteraction = null
var _active_hotspot: Node = null
## Activity -> its InteractionOverlay.
var _overlays: Dictionary = {}


func _ready() -> void:
	# Apply high-res procedural PBR maps & crisp dial textures, then register Day/Night emitters
	MaterialEnhancer.enhance_exterior(ship_root)
	var ext_slot := ship_root.get_node_or_null("ExteriorVisualSlot")
	if ext_slot != null and atmosphere.has_method("register_exterior_root"):
		atmosphere.register_exterior_root(ext_slot)
	exterior_effects = ExteriorEffects.new()
	exterior_effects.name = "ExteriorEffects"
	ship_root.add_child(exterior_effects)

	# Place explorer at Boat Deck starting position facing forward toward the Navigating Bridge
	var start_loc := FactDatabase.get_location("boat_deck")
	var spawn := FactDatabase.vec3_from_array(start_loc.get("spawn_position", [8.1, 18.08, -62.5]))
	var yaw_deg := float(start_loc.get("spawn_yaw_deg", 18.0))
	player.global_position = spawn
	if player.has_method("set_look_angles"):
		player.set_look_angles(deg_to_rad(yaw_deg), deg_to_rad(-2.0))
	GameState.set_zone("boat_deck")

	var focus_outline := PanelFocus.new()
	focus_outline.name = "PanelFocus"
	$UILayer.add_child(focus_outline)
	$UILayer.move_child(focus_outline, $UILayer/FadeRect.get_index())
	var telegraph := _find_interaction("engine_telegraph")
	if telegraph != null:
		telegraph_overlay = _overlay_for(telegraph)
		telegraph_overlay.name = "TelegraphOverlay"

	_connect_signals()

	# First-visit Welcome banner (skip automatically in headless tests)
	if DisplayServer.get_name() != "headless" and not GameState.has_completed_welcome:
		_show_welcome()
	else:
		input_router.capture_mouse_for_walk()


func _show_welcome() -> void:
	var wp: PanelContainer = hud.show_welcome()
	camera_rig.frame_welcome(wp)
	input_router.push_panel(wp)
	_focus_panel(wp, PanelFocus.first_in.bind(wp))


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

	dossier_panel.closed.connect(func() -> void:
		camera_rig.exit_inspect_focus()
		input_router.pop_panel(dossier_panel)
	)
	dossier_panel.open_log_requested.connect(_open_log_panel)
	dossier_panel.try_interaction_requested.connect(_start_interaction_by_id)

	captains_log.closed.connect(func() -> void: input_router.pop_panel(captains_log))
	captains_log.open_fact_requested.connect(func(fid: String) -> void: _open_dossier_for_fact(fid, null))
	captains_log.locate_zone_requested.connect(func(zid: String) -> void: _open_map_panel(zid))

	deck_map.closed.connect(func() -> void: input_router.pop_panel(deck_map))
	deck_map.travel_requested.connect(_on_map_travel_requested)

	pause_menu.closed.connect(func() -> void: input_router.pop_panel(pause_menu))
	pause_menu.return_safe_spot_requested.connect(_on_return_safe_spot)

	# No activity outlives the place it belongs to.
	interior_manager.transfer_started.connect(func(_zone: String) -> void: _on_exit_interaction())
	camera_rig.mode_changed.connect(func(mode: String) -> void:
		if mode == "orbit":
			_on_exit_interaction()
	)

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
		if _find_interaction(iid) != null:
			_start_interaction_by_id(iid, target)
		else:
			_open_dossier_for_fact(fid, target)


## True if the activity's prop is here and the visitor is close enough to use it.
func can_start_interaction(interaction_id: String) -> bool:
	var activity := _find_interaction(interaction_id)
	if activity == null or not activity.is_visible_in_tree() or interior_manager.is_transferring or camera_rig.get_mode_name() == "orbit":
		return false
	var hotspot := _find_hotspot_by_fact(activity.fact_id)
	var at: Vector3 = hotspot.get_approach_position() if hotspot != null else activity.global_position
	var reach: float = hotspot.get_interaction_radius() if hotspot != null else DEFAULT_REACH
	return player.head.global_position.distance_to(at) <= reach


func _start_interaction_by_id(interaction_id: String, hotspot: Node = null) -> void:
	var activity := _find_interaction(interaction_id)
	# A marker in hand has already been aimed at. The dossier can be read from anywhere.
	if activity == null or hotspot == null and not can_start_interaction(interaction_id):
		GameState.post_caption("Walk up to the exhibit to try it.", 3.5)
		return
	_on_exit_interaction()
	_active_interaction = activity
	_active_hotspot = hotspot if hotspot != null else _find_hotspot_by_fact(activity.fact_id)
	if _active_hotspot != null and _active_hotspot.has_method("set_suppressed"):
		_active_hotspot.set_suppressed(true)
	_frame_interaction(activity, _active_hotspot)
	var overlay := _overlay_for(activity)
	input_router.set_active_interaction(activity, overlay)
	activity.interaction_closed.connect(_on_interaction_closed.bind(activity), CONNECT_ONE_SHOT)
	overlay.open_overlay()
	_focus_panel(overlay, overlay.first_focus)
	activity.start_interaction()


## An activity may hold its own CameraPose and FocusTarget. Otherwise its story's are used.
func _frame_interaction(activity: MiniInteraction, hotspot: Node) -> void:
	var layer := 2 if interior_manager.is_indoors else 1
	var pose := activity.get_node_or_null("CameraPose") as Node3D
	var focus := activity.get_node_or_null("FocusTarget") as Node3D
	if pose != null and focus != null:
		camera_rig.enter_inspect_focus(pose.global_position, focus.global_position, layer)
	elif hotspot != null:
		camera_rig.enter_inspect_focus(hotspot.get_camera_pose_position(), hotspot.get_focus_target_position(), layer)


func _on_interaction_closed(open_dossier: bool, activity: MiniInteraction) -> void:
	var hotspot := _active_hotspot
	_active_interaction = null
	_active_hotspot = null
	_overlays[activity].close_overlay()
	input_router.set_active_interaction(null)
	if is_instance_valid(hotspot) and hotspot.has_method("set_suppressed"):
		hotspot.set_suppressed(false)
	if open_dossier:
		_open_dossier_for_fact(activity.fact_id, hotspot)
	else:
		camera_rig.exit_inspect_focus()
	input_router.sync_controls()


func _on_exit_interaction() -> void:
	if _active_interaction != null:
		_active_interaction.end_interaction(false)


## Activities in the ship and in the current room. One in the place on view comes first.
func _find_interaction(interaction_id: String) -> MiniInteraction:
	var found: MiniInteraction = null
	if interaction_id.is_empty():
		return null
	for node in get_tree().get_nodes_in_group("mini_interaction"):
		var activity := node as MiniInteraction
		if activity != null and activity.get_interaction_id() == interaction_id:
			if activity.is_visible_in_tree():
				return activity
			found = activity
	return found


## An activity's panel is made the first time it is needed, and goes when its room does.
func _overlay_for(activity: MiniInteraction) -> InteractionOverlay:
	if not _overlays.has(activity):
		var overlay: InteractionOverlay = activity.overlay_script.new() if activity.overlay_script != null else InteractionOverlay.new()
		overlay.name = activity.interaction_id.to_pascal_case() + "Overlay"
		$UILayer.add_child(overlay)
		$UILayer.move_child(overlay, hud.get_index() + 1)
		overlay.setup(activity)
		_overlays[activity] = overlay
		activity.tree_exited.connect(func() -> void:
			_overlays.erase(activity)
			overlay.queue_free()
		, CONNECT_ONE_SHOT)
	return _overlays[activity]


## `first` finds the control that should have the keyboard. It is called once the
## panel's containers have been laid out, so that a list can scroll to it.
func _focus_panel(panel: Control, first: Callable) -> void:
	await get_tree().process_frame
	if is_instance_valid(panel) and panel.is_visible_in_tree() and not PanelFocus.is_in(panel):
		PanelFocus.give(panel, first.call())


func _open_dossier_for_fact(fact_id: String, hotspot: Node) -> void:
	_on_exit_interaction()
	if hotspot != null and hotspot.has_method("get_camera_pose_position"):
		var layer := 2 if bool(hotspot.get("interior_target")) else 1
		camera_rig.enter_inspect_focus(hotspot.get_camera_pose_position(), hotspot.get_focus_target_position(), layer)
	dossier_panel.open_fact(fact_id)
	input_router.push_panel(dossier_panel)


func _open_log_panel() -> void:
	_close_all_panels()
	captains_log.open_log()
	input_router.push_panel(captains_log)
	_focus_panel(captains_log, func() -> Control:
		var read := PanelFocus.buttons_named(captains_log, "Read Dossier")
		return read[0] if not read.is_empty() else PanelFocus.first_in(captains_log)
	)


func _open_map_panel(highlight_zone: String = "") -> void:
	_close_all_panels()
	var heading := float(player.get_heading_degrees()) if player.has_method("get_heading_degrees") else 0.0
	deck_map.open_map(heading, highlight_zone)
	input_router.push_panel(deck_map)
	_focus_panel(deck_map, _travel_button.bind(highlight_zone))


## The map lists one card for each location, in the database's order.
func _travel_button(zone_id: String) -> Control:
	var buttons := PanelFocus.buttons_named(deck_map, "Travel Here")
	var ids := FactDatabase.get_all_locations().map(func(loc: Dictionary) -> String: return str(loc.get("id", "")))
	var index := maxi(ids.find(zone_id), 0)
	return buttons[index] if index < buttons.size() else PanelFocus.first_in(deck_map)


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
		_focus_panel(pause_menu, PanelFocus.first_in.bind(pause_menu))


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
	_on_exit_interaction()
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
	_on_exit_interaction()
	if camera_rig.get_mode_name() == "orbit":
		await camera_rig.exit_orbit(true)
	await interior_manager.travel_to_location(zone_id, false)
	input_router.capture_mouse_for_walk()


func _on_return_safe_spot() -> void:
	_on_exit_interaction()
	if camera_rig.get_mode_name() == "orbit":
		await camera_rig.exit_orbit(true)
	await interior_manager.travel_to_location(GameState.last_safe_waypoint, false)
	input_router.capture_mouse_for_walk()


func _find_hotspot_by_fact(fact_id: String) -> Node:
	for n in get_tree().get_nodes_in_group("fact_hotspot"):
		if str(n.get("fact_id")) == fact_id:
			return n
	return null
