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
@onready var ship_menu: ShipMenu = $UILayer/ShipMenu
@onready var title_screen: TitleScreen = $UILayer/TitleScreen

## The bridge telegraph's panel. The other activities' panels are made when they start.
var telegraph_overlay: PanelContainer
var exterior_effects: ExteriorEffects
## The names of places, and the veil between them.
var passage: Passage

const DEFAULT_REACH := 3.0

var _active_interaction: MiniInteraction = null
var _active_hotspot: Node = null
var _dossier_hotspot: Node = null
## Where a visitor who starts with a save goes on Continue. Empty: where they stand.
var _resume_zone := ""
var _is_entering := false
## Panels to go back to with Esc, the last one first: {"panel": Control, "reopen": Callable}.
var _trail: Array[Dictionary] = []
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
	var saved_place := GameState.last_safe_waypoint
	GameState.set_zone("boat_deck")

	var focus_outline := PanelFocus.new()
	focus_outline.name = "PanelFocus"
	$UILayer.add_child(focus_outline)
	$UILayer.move_child(focus_outline, $UILayer/FadeRect.get_index())
	var telegraph := _find_interaction("engine_telegraph")
	if telegraph != null:
		telegraph_overlay = _overlay_for(telegraph)
		telegraph_overlay.name = "TelegraphOverlay"

	passage = Passage.new()
	$UILayer.add_child(passage)
	passage.set_up(self, $UILayer/FadeRect)
	_connect_signals()

	if TitleScreen.wanted(self):
		_resume_zone = saved_place if TitleScreen.has_save() else ""
		_keep_saved_place()
		open_title(TitleScreen.Step.HOME, true)
	else:
		input_router.capture_mouse_for_walk()


# --- The title screen and the way into the ship ---

func open_title(step: TitleScreen.Step = TitleScreen.Step.HOME, opening := false) -> void:
	_close_all_panels()
	title_screen.place_id = _resume_zone
	input_router.push_panel(title_screen)
	title_screen.open(camera_rig, step, opening)


## A new visitor's first choice: a guided walk, or to go where they like.
func _show_welcome() -> void:
	open_title(TitleScreen.Step.BEGIN)


## The visitor stands on the Boat Deck behind the title, but that is not where they left off.
func _keep_saved_place(_zone := "") -> void:
	if _resume_zone != "":
		GameState.last_safe_waypoint = _resume_zone


## From the title into the visitor's own eyes. On deck one picture dissolves into the other.
## A room is a different scene, so the change happens behind black.
func _enter_ship(route_id: String) -> void:
	if _is_entering or not title_screen.is_open:
		return
	_is_entering = true
	var is_new := not TitleScreen.has_save()
	var zone := _resume_zone
	var is_room: bool = interior_manager.is_indoors or FactDatabase.get_location(zone).get("zone_type", "") == "interior"
	if is_room:
		await title_screen.darken()
	_resume_zone = ""
	if interior_manager.is_indoors:
		await interior_manager.exit_exterior_orbit_preview(true)
	elif zone not in ["", GameState.current_zone_id]:
		await interior_manager.travel_to_location(zone, false, true)
	_play_place_sound(true)
	GameState.has_completed_welcome = true
	if route_id != "":
		WalkList.start(route_id, hud.guide)
		if is_new and route_id == "follow_a_message":
			hud.notify("Follow a Message begins. Walk forward to the bridge.")
	GameState.save_state()
	title_screen.close()
	input_router.clear_panels()
	input_router.capture_mouse_for_walk()
	_is_entering = false


func _start_new_game(route_id: String) -> void:
	var begin := func() -> bool:
		GameState.start_new_game()
		return true
	await _change_game(begin, {}, route_id)
	if route_id == "follow_a_message":
		hud.notify("Follow a Message begins. Walk forward to the bridge.")


func _load_game(slot: int) -> void:
	var spot: Variant = GameState.read_slot(slot).get("spot", {})
	await _change_game(GameState.load_from_slot.bind(slot), spot if spot is Dictionary else {})


## Another game takes the place of this one, behind black. From the title or the ship's menu.
## `change` puts the new progress in place, and returns false if it could not.
func _change_game(change: Callable, spot: Dictionary, route_id := "") -> void:
	if _is_entering:
		return
	_is_entering = true
	await title_screen.darken()
	if camera_rig.get_mode_name() == "orbit":
		await camera_rig.exit_orbit(true)
	await interior_manager.exit_exterior_orbit_preview(true)
	_resume_zone = ""
	_place_sound = ""
	if change.call():
		await interior_manager.travel_to_location(GameState.last_safe_waypoint, false, true)
		interior_manager.return_to_spot(spot)
		GameState.has_completed_welcome = true
		if route_id != "":
			WalkList.start(route_id, hud.guide)
		GameState.save_state()
	else:
		hud.notify("That saved game could not be read.")
	_close_all_panels()
	title_screen.lighten()
	input_router.capture_mouse_for_walk()
	_is_entering = false


## From the ship's menu. The visitor stays where they are, and Continue goes back there.
func _go_to_title() -> void:
	if _is_entering:
		return
	_is_entering = true
	GameState.save_state()
	await title_screen.darken()
	if camera_rig.get_mode_name() == "orbit":
		await camera_rig.exit_orbit(true)
	if interior_manager.is_indoors:
		await interior_manager.enter_exterior_orbit_preview(true)
	_play_place_sound(false)
	ship_menu.step_aside()
	open_title()
	title_screen.lighten()
	_is_entering = false


## On the title, the sound is that of the open sea, wherever the visitor stands.
func _play_place_sound(here: bool) -> void:
	if not here:
		_place_sound = AudioManager._current_room_profile
		AudioManager.set_environment_profile("exterior")
	elif _place_sound != "":
		AudioManager.set_environment_profile(_place_sound)
		_place_sound = ""

var _place_sound := ""


func _quit() -> void:
	GameState.save_state()
	get_tree().quit()


func _connect_signals() -> void:
	player.target_changed.connect(hud.update_target_prompt)
	camera_rig.mode_changed.connect(hud.set_camera_mode_display)

	input_router.interact_requested.connect(_on_interact_requested)
	input_router.toggle_map_requested.connect(_on_toggle_map)
	input_router.toggle_log_requested.connect(_on_toggle_log)
	input_router.toggle_pause_requested.connect(_on_toggle_pause)
	input_router.close_top_panel_requested.connect(_on_close_top_panel)
	input_router.exit_interaction_requested.connect(_on_exit_interaction)
	input_router.time_of_day_changed.connect(func() -> void: hud.notify("Night, 14 April 1912" if GameState.is_night else "Afternoon, 14 April 1912", "time"))

	GameState.zone_changed.connect(_keep_saved_place)
	title_screen.entered.connect(_enter_ship)
	title_screen.new_game_requested.connect(_start_new_game)
	title_screen.load_requested.connect(_load_game)
	title_screen.settings_requested.connect(_open_settings)
	title_screen.quit_requested.connect(_quit)

	ship_menu.closed.connect(func() -> void: input_router.pop_panel(ship_menu))
	ship_menu.chart_requested.connect(_open_map_panel)
	ship_menu.log_requested.connect(_open_log_panel)
	ship_menu.settings_requested.connect(_open_settings)
	ship_menu.walk_requested.connect(func(id: String) -> void: WalkList.start(id, hud.guide))
	ship_menu.save_requested.connect(func(slot: int) -> void:
		ship_menu.show_saved(slot, GameState.save_to_slot(slot, interior_manager.current_spot())))
	ship_menu.load_requested.connect(_load_game)
	ship_menu.safe_spot_requested.connect(_on_return_safe_spot)
	ship_menu.title_requested.connect(_go_to_title)
	ship_menu.quit_requested.connect(_quit)
	hud.post_discovery_open_log.connect(_open_log_panel)

	dossier_panel.closed.connect(func() -> void:
		camera_rig.exit_inspect_focus()
		_leave_panel(dossier_panel)
	)
	dossier_panel.open_log_requested.connect(_open_log_panel)
	dossier_panel.try_interaction_requested.connect(_start_interaction_by_id)

	captains_log.closed.connect(_leave_panel.bind(captains_log))
	captains_log.open_fact_requested.connect(func(fid: String) -> void:
		_remember(captains_log, _open_log_panel)
		_open_dossier_for_fact(fid, null))
	captains_log.guide_requested.connect(func(fid: String) -> void:
		input_router.pop_panel(ship_menu)
		hud.guide.to_story(fid))
	captains_log.locate_zone_requested.connect(func(zid: String) -> void:
		_remember(captains_log, _open_log_panel)
		_open_map_panel(zid))

	deck_map.closed.connect(_leave_panel.bind(deck_map))
	deck_map.travel_requested.connect(_on_map_travel_requested)

	pause_menu.closed.connect(_leave_panel.bind(pause_menu))

	# No activity outlives the place it belongs to.
	interior_manager.transfer_started.connect(func(_zone: String) -> void: _on_exit_interaction())
	camera_rig.mode_changed.connect(func(mode: String) -> void:
		if mode == "orbit":
			_on_exit_interaction()
	)

	interior_manager.transfer_failed.connect(func(msg: String) -> void:
		hud.notify(msg)
	)


func _on_interact_requested() -> void:
	var target: Node = player.get_selected_target()
	if target == null:
		return
	if target.is_in_group("door_portal"):
		if bool(target.get("is_room_passage")):
			passage.name_next(str(target.get("prompt_title")))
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
		hud.notify("Walk up to it to try it.")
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
	_dossier_hotspot = hotspot
	dossier_panel.open_fact(fact_id, ship_menu in input_router._panel_stack)
	input_router.push_panel(dossier_panel)


func _open_log_panel() -> void:
	_go_on_to(captains_log)
	captains_log.open_log(ship_menu in input_router._panel_stack)
	input_router.push_panel(captains_log)
	_focus_panel(captains_log, captains_log.first_control)


func _open_map_panel(highlight_zone: String = "") -> void:
	_go_on_to(deck_map)
	_aim_before = _aim()
	var heading := float(player.get_heading_degrees()) if player.has_method("get_heading_degrees") else 0.0
	deck_map.open_map(heading, highlight_zone, ship_menu in input_router._panel_stack)
	input_router.push_panel(deck_map)
	_focus_panel(deck_map, _travel_button.bind(highlight_zone))


## The drawing has the keyboard when the chart opens, with `zone_id` chosen. Enter travels there.
func _travel_button(_zone_id: String) -> Control:
	return deck_map.first_control()


func _on_toggle_map() -> void:
	if title_screen.is_open:
		return
	if deck_map.visible:
		deck_map.close_map()
	else:
		_open_map_panel()


func _on_toggle_log() -> void:
	if title_screen.is_open:
		return
	if captains_log.visible:
		captains_log.close_log()
	else:
		_open_log_panel()


## Opens the ship's menu.
func _on_toggle_pause() -> void:
	if ship_menu.visible:
		ship_menu.close()
	else:
		_close_all_panels()
		ship_menu.open()
		input_router.push_panel(ship_menu)


## Over the ship's menu or the title screen, whichever is showing.
func _open_settings() -> void:
	var beneath: Control = input_router.get_top_panel()
	if beneath != null and beneath in [ship_menu, title_screen]:
		beneath.step_aside()
	else:
		beneath = null
		_close_all_panels()
	pause_menu.open_menu(beneath != null)
	input_router.push_panel(pause_menu)


# --- One step back ---
# The router's stack holds what is open. The ship's menu and the title stay in it, hidden,
# while the chart, the Log or Settings is over them. `_trail` remembers the panels passed
# through on the way from one to another, such as the Log on the way to a story.

func _on_close_top_panel() -> void:
	var top: Control = input_router.get_top_panel()
	if top == title_screen:
		title_screen.step_back()
	elif top == ship_menu:
		if not ship_menu.step_back():
			ship_menu.close()
	elif top == pause_menu:
		pause_menu.close_menu()
	elif top != null:
		var back: Dictionary = _trail.pop_back() if not _trail.is_empty() else {}
		_close_walking_panels()
		if not back.is_empty():
			var kept := _trail.duplicate()
			(back["reopen"] as Callable).call()
			_trail = kept


## Closes what is open to make room for `panel`, and remembers the way back.
func _go_on_to(panel: Control) -> void:
	if dossier_panel.visible and panel != dossier_panel:
		_remember(dossier_panel, _open_dossier_for_fact.bind(dossier_panel._current_fact_id, _dossier_hotspot))
	elif captains_log.visible and panel != captains_log:
		_remember(captains_log, _open_log_panel)
	elif deck_map.visible and panel != deck_map:
		_remember(deck_map, _open_map_panel)
	for i in _trail.size():
		if _trail[i]["panel"] == panel:
			_trail.resize(i)
			break
	var hub_beneath: bool = ship_menu in input_router._panel_stack
	if hub_beneath and ship_menu.visible:
		ship_menu.step_aside()
	_close_all_panels()
	if hub_beneath:
		input_router.push_panel(ship_menu)


func _remember(panel: Control, reopen: Callable) -> void:
	_trail.append({"panel": panel, "reopen": reopen})


## After a panel has closed. If nothing has opened in its place by the end of the frame, the
## page beneath comes back.
func _leave_panel(panel: Control) -> void:
	input_router.pop_panel(panel)
	# Whoever chose where to go on the chart wants to walk there now.
	if panel == deck_map and _aim() != _aim_before:
		input_router.pop_panel(ship_menu)
	_uncover.call_deferred()


func _uncover() -> void:
	var top: Control = input_router.get_top_panel()
	if top == ship_menu or top == title_screen or top == null:
		_trail.clear()
	if top == ship_menu and not ship_menu.visible:
		ship_menu.open(true)
	elif top == title_screen and not title_screen._page.visible and title_screen.step == TitleScreen.Step.HOME:
		title_screen.return_to("settings")


## What the visitor is being guided to.
func _aim() -> Array:
	return [GameState.active_route_id, hud.guide.chosen_kind, hud.guide.chosen_id]

var _aim_before := []


func _close_walking_panels() -> void:
	_on_exit_interaction()
	if dossier_panel.visible:
		dossier_panel.close_dossier()
	if captains_log.visible:
		captains_log.close_log()
	if deck_map.visible:
		deck_map.close_map()


func _close_all_panels() -> void:
	_close_walking_panels()
	if pause_menu.visible:
		pause_menu.close_menu()
	ship_menu.close()
	title_screen.close()
	input_router.clear_panels()
	KitMotion.fade(hud, 1.0)


func _on_map_travel_requested(zone_id: String) -> void:
	input_router.pop_panel(ship_menu)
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
