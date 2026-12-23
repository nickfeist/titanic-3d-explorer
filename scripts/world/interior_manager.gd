extends Node

## Manages all exterior <-> interior door transfers, fast-travel map jumps,
## render/physics/sun layer isolation, and indoor -> exterior orbit handoff.

signal transfer_started(destination_zone: String)
signal transfer_finished(destination_zone: String, success: bool)
signal transfer_failed(message: String)
signal active_anchors_changed()

const FADE_DURATION := 0.35

@export var ship_root_path: NodePath
@export var interior_root_path: NodePath
@export var player_path: NodePath
@export var atmosphere_path: NodePath
@export var fade_rect_path: NodePath

var _ship_root: Node3D
var _interior_root: Node3D
var _player: Node3D
var _atmosphere: Node
var _fade_rect: ColorRect

var is_transferring: bool = false
var is_indoors: bool = false
var active_interior_id: String = ""
var active_interior_instance: Node3D = null
var _orbit_preview_active: bool = false


func _ready() -> void:
	_ship_root = get_node_or_null(ship_root_path) as Node3D
	_interior_root = get_node_or_null(interior_root_path) as Node3D
	_player = get_node_or_null(player_path) as Node3D
	_atmosphere = get_node_or_null(atmosphere_path)
	_fade_rect = get_node_or_null(fade_rect_path) as ColorRect
	if _fade_rect != null:
		_fade_rect.color = Color(0.03, 0.05, 0.09, 0.0)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func travel_to_location(zone_id: String, play_door_sfx: bool = false, instant: bool = false) -> bool:
	if is_transferring:
		return false
	var loc := FactDatabase.get_location(zone_id)
	if loc.is_empty():
		transfer_failed.emit("Unknown destination: %s" % zone_id)
		return false

	var is_dest_interior := str(loc.get("zone_type", "exterior")) == "interior"
	var packed_scene: PackedScene = null
	if is_dest_interior:
		var sp := str(loc.get("scene_path", ""))
		if sp.is_empty() or not ResourceLoader.exists(sp):
			transfer_failed.emit("Could not load interior scene for %s." % str(loc.get("name", zone_id)))
			return false
		is_transferring = true
		if _player != null and _player.has_method("set_controls_locked"):
			_player.set_controls_locked(true)
		packed_scene = await _load_room(sp, instant)
		is_transferring = false
		if packed_scene == null:
			if _player != null and _player.has_method("set_controls_locked"):
				_player.set_controls_locked(false)
			transfer_failed.emit("Failed to instantiate interior %s. Click to retry." % str(loc.get("name", zone_id)))
			return false

	is_transferring = true
	transfer_started.emit(zone_id)

	var prev_pos := _player.global_position if _player != null else Vector3.ZERO
	var prev_yaw := _player.rotation.y if _player != null else 0.0

	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(true)
	if play_door_sfx:
		AudioManager.play_sfx("door_wood", -4.0)

	var do_fade := not instant and not GameState.is_reduced_motion()
	if do_fade:
		await _fade_to(1.0, FADE_DURATION)

	var ok := false
	if is_dest_interior:
		ok = _activate_interior(zone_id, loc, packed_scene)
	else:
		ok = _activate_exterior(zone_id, loc)

	if not ok:
		# Clean recovery to previous state
		if _player != null:
			_player.global_position = prev_pos
			_player.rotation.y = prev_yaw
			if _player.has_method("set_controls_locked"):
				_player.set_controls_locked(false)
		if do_fade:
			await _fade_to(0.0, FADE_DURATION)
		is_transferring = false
		transfer_failed.emit("Transfer to %s failed; restored your previous position." % zone_id)
		transfer_finished.emit(zone_id, false)
		return false

	if do_fade:
		await _fade_to(0.0, FADE_DURATION)

	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(false)

	is_transferring = false
	active_anchors_changed.emit()
	transfer_finished.emit(zone_id, true)
	return true


func _load_room(path: String, instant: bool) -> PackedScene:
	## Load off the main thread before fading, so the picture never freezes on black.
	if instant or ResourceLoader.has_cached(path):
		return ResourceLoader.load(path) as PackedScene
	if ResourceLoader.load_threaded_request(path) != OK:
		return null
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	return ResourceLoader.load_threaded_get(path) as PackedScene


func exit_current_interior(play_door_sfx: bool = true, instant: bool = false) -> bool:
	if not is_indoors or active_interior_id.is_empty():
		return false
	var loc := FactDatabase.get_location(active_interior_id)
	var ret_pos := FactDatabase.vec3_from_array(loc.get("exit_return_position", [4.2, 17.88, -52.0]))
	var ret_yaw := float(loc.get("exit_return_yaw_deg", -90.0))
	var zone := str(loc.get("exit_return_zone", "boat_deck"))
	return await travel_to_exterior_point(zone, ret_pos, ret_yaw, play_door_sfx, instant)


func travel_to_exterior_point(zone_id: String, world_pos: Vector3, yaw_deg: float, play_door_sfx: bool = false, instant: bool = false, sfx_key: String = "door_wood", caption: String = "") -> bool:
	if is_transferring:
		return false
	is_transferring = true
	transfer_started.emit(zone_id)

	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(true)
	if play_door_sfx:
		AudioManager.play_sfx(sfx_key if not sfx_key.is_empty() else "door_wood", -4.0)

	var do_fade := not instant and not GameState.is_reduced_motion()
	if do_fade:
		await _fade_to(1.0, FADE_DURATION)

	_unload_interior()
	_set_exterior_active(true)
	_place_player(world_pos, yaw_deg, false)
	GameState.set_zone(zone_id)
	AudioManager.set_environment_profile(_exterior_audio_profile(zone_id))

	if do_fade:
		await _fade_to(0.0, FADE_DURATION)

	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(false)

	if not caption.is_empty():
		GameState.post_caption(caption, 3.8)

	is_transferring = false
	active_anchors_changed.emit()
	transfer_finished.emit(zone_id, true)
	return true


func _activate_interior(zone_id: String, loc: Dictionary, packed_scene: PackedScene) -> bool:
	var inst := packed_scene.instantiate() as Node3D
	if inst == null:
		return false
	_unload_interior()
	active_interior_instance = inst
	active_interior_id = zone_id
	is_indoors = true
	if _interior_root != null:
		_interior_root.add_child(inst)
	MaterialEnhancer.enhance_interior_or_prop(inst)
	for view in inst.find_children("*", "DeckView", true, false):
		if _ship_root != null:
			view.borrow_finishes(_ship_root)
	_apply_render_layer_recursive(inst, 2)
	_set_exterior_active(false)

	# Register any local window ocean horizon with atmosphere
	var local_ocean := inst.find_child("LocalOceanHorizon", true, false)
	if local_ocean != null and _atmosphere != null and _atmosphere.has_method("register_interior_horizon"):
		_atmosphere.register_interior_horizon(local_ocean)

	var spawn := FactDatabase.vec3_from_array(loc.get("spawn_position", [0.0, 0.05, 1.5]))
	var yaw := float(loc.get("spawn_yaw_deg", 0.0))
	_place_player(spawn, yaw, true)

	GameState.set_zone(zone_id)
	AudioManager.set_environment_profile(zone_id)
	return true


func _activate_exterior(zone_id: String, loc: Dictionary) -> bool:
	_unload_interior()
	_set_exterior_active(true)
	var spawn := FactDatabase.vec3_from_array(loc.get("spawn_position", [8.1, 18.08, -62.5]))
	var yaw := float(loc.get("spawn_yaw_deg", 18.0))
	_place_player(spawn, yaw, false)
	GameState.set_zone(zone_id)
	AudioManager.set_environment_profile(_exterior_audio_profile(zone_id))
	return true


func _exterior_audio_profile(zone_id: String) -> String:
	match zone_id:
		"bridge":
			return "bridge_sheltered"
		"crows_nest":
			return "crows_nest_exposed"
		_:
			return "exterior"


func _unload_interior() -> void:
	if active_interior_instance != null:
		var local_ocean := active_interior_instance.find_child("LocalOceanHorizon", true, false)
		if local_ocean != null and _atmosphere != null and _atmosphere.has_method("unregister_interior_horizon"):
			_atmosphere.unregister_interior_horizon(local_ocean)
		active_interior_instance.queue_free()
		active_interior_instance = null
	active_interior_id = ""
	is_indoors = false


func _set_exterior_active(active: bool) -> void:
	if _ship_root != null:
		_ship_root.visible = active
	if _interior_root != null:
		_interior_root.visible = not active
	if _atmosphere != null and _atmosphere.has_method("set_active_render_layer"):
		_atmosphere.set_active_render_layer(1 if active else 2)
	if _player != null and _player.has_method("set_active_render_layer"):
		_player.set_active_render_layer(1 if active else 2)


func _place_player(pos: Vector3, yaw_deg: float, indoor_mode: bool) -> void:
	if _player == null:
		return
	if _player.has_method("set_physics_layer_mode"):
		_player.set_physics_layer_mode(indoor_mode)
	_player.global_position = pos
	if _player.has_method("set_look_angles"):
		_player.set_look_angles(deg_to_rad(yaw_deg), 0.0)
	if _player is CharacterBody3D:
		(_player as CharacterBody3D).velocity = Vector3.ZERO


func enter_exterior_orbit_preview(instant: bool = false) -> void:
	## Shared render/sun-layer handoff when toggling exterior 360° orbit from inside a room.
	if not is_indoors or _orbit_preview_active:
		return
	_orbit_preview_active = true
	var do_fade := not instant and not GameState.is_reduced_motion()
	if do_fade:
		await _fade_to(1.0, 0.22)
	if _ship_root != null:
		_ship_root.visible = true
	if _interior_root != null:
		_interior_root.visible = false
	if _atmosphere != null and _atmosphere.has_method("set_active_render_layer"):
		_atmosphere.set_active_render_layer(1)
	if do_fade:
		await _fade_to(0.0, 0.22)


func exit_exterior_orbit_preview(instant: bool = false) -> void:
	if not _orbit_preview_active:
		return
	_orbit_preview_active = false
	if not is_indoors:
		return
	var do_fade := not instant and not GameState.is_reduced_motion()
	if do_fade:
		await _fade_to(1.0, 0.22)
	if _ship_root != null:
		_ship_root.visible = false
	if _interior_root != null:
		_interior_root.visible = true
	if _atmosphere != null and _atmosphere.has_method("set_active_render_layer"):
		_atmosphere.set_active_render_layer(2)
	if do_fade:
		await _fade_to(0.0, 0.22)


func _apply_render_layer_recursive(node: Node, layer_bit: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_bit
	if node is Light3D:
		(node as Light3D).light_cull_mask = layer_bit
	for child in node.get_children():
		_apply_render_layer_recursive(child, layer_bit)


func _fade_to(alpha: float, duration: float) -> void:
	if _fade_rect == null or duration <= 0.0:
		if _fade_rect != null:
			_fade_rect.color.a = alpha
		return
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", alpha, duration).set_trans(Tween.TRANS_SINE)
	await tw.finished
