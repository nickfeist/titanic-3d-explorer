extends Node

## Manages all exterior <-> interior door transfers, fast-travel map jumps,
## passages between the spaces of one room, render/physics/sun layer isolation,
## and indoor -> exterior orbit handoff.
##
## Every transfer is all or nothing. Nothing about the current place changes until
## the destination is loaded and has a clear spot for the player to stand.

signal transfer_started(destination_zone: String)
signal transfer_finished(destination_zone: String, success: bool)
signal transfer_failed(message: String)
signal active_anchors_changed()

const FADE_DURATION := 0.35
const SETTLE_EVEN := 6    ## So many quick frames in a row end the black after a journey.
const SETTLE_MOST := 24   ## It never waits for more frames than this.
const ARRIVAL_LIFT := 0.04
const ARRIVAL_DROP := 0.3
## Some authored points sit a few centimetres into a deck, ramp or rail. Settling by
## this much, sideways or up, still counts as arriving at the point itself.
const ARRIVAL_NUDGE := 0.1
const ARRIVAL_RINGS := [0.4, 0.8, 1.2]
## Ring positions need a clear line at both heights, so neither a rail nor a
## window sill can be crossed.
const ARRIVAL_SIGHT_HEIGHTS := [0.5, 1.4]

@export var ship_root_path: NodePath
@export var interior_root_path: NodePath
@export var player_path: NodePath
@export var atmosphere_path: NodePath
@export var fade_rect_path: NodePath

var _ship_root: Node3D
var _interior_root: Node3D
var _player: CharacterBody3D
var _atmosphere: Node
var _fade_rect: ColorRect

var is_transferring: bool = false
var is_indoors: bool = false
var active_interior_id: String = ""
var active_interior_instance: Node3D = null
## The space the player is in: a "room_space" node, or the whole room if it has none.
var active_space: Node3D = null
var _orbit_preview_active: bool = false


func _ready() -> void:
	_ship_root = get_node_or_null(ship_root_path) as Node3D
	_interior_root = get_node_or_null(interior_root_path) as Node3D
	_player = get_node_or_null(player_path) as CharacterBody3D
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

	var arrive := _arrive_on_deck.bind(
		zone_id,
		FactDatabase.vec3_from_array(loc.get("spawn_position", [8.1, 18.08, -62.5])),
		float(loc.get("spawn_yaw_deg", 18.0)),
		FactDatabase.get_fallback_spawns(loc)
	)
	if str(loc.get("zone_type", "exterior")) == "interior":
		var place := str(loc.get("name", zone_id))
		var path := str(loc.get("scene_path", ""))
		if path.is_empty() or not ResourceLoader.exists(path):
			transfer_failed.emit("Could not load interior scene for %s." % place)
			return false
		is_transferring = true
		_lock_player(true)
		var room := await _load_room(path, instant)
		if room == null:
			_lock_player(false)
			is_transferring = false
			transfer_failed.emit("Failed to instantiate interior %s. Click to retry." % place)
			return false
		arrive = _arrive_in_room.bind(zone_id, loc, room)
	return await _transfer(zone_id, arrive, "door_wood" if play_door_sfx else "", instant)


func _load_room(path: String, instant: bool) -> Node3D:
	## Load off the main thread before fading, so the picture never freezes on black.
	var packed: PackedScene = null
	if instant or ResourceLoader.has_cached(path):
		packed = ResourceLoader.load(path) as PackedScene
	elif ResourceLoader.load_threaded_request(path) == OK:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		# Collect a failed load too, or a retry would only find the old failure.
		packed = ResourceLoader.load_threaded_get(path) as PackedScene
	if packed == null or not packed.can_instantiate():
		return null
	var inst: Node = packed.instantiate() if instant else await _build_room(packed)
	if inst != null and not (inst is Node3D):
		inst.free()
		return null
	if inst != null and not instant:
		await _load_finishes(inst)
	return inst as Node3D


## Making a room's nodes takes up to 25 ms, so that is done off the main thread too.
func _build_room(packed: PackedScene) -> Node:
	var made: Array[Node] = [null]
	var task := WorkerThreadPool.add_task(func() -> void: made[0] = packed.instantiate())
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return made[0]


## The finishes' textures are not part of the room file. Loading them on the main thread
## would stop the picture for about a tenth of a second. The room holds them until its
## materials do.
func _load_finishes(room: Node) -> void:
	var waiting := MaterialEnhancer.finish_textures(room).filter(
		func(path: String) -> bool: return ResourceLoader.load_threaded_request(path) == OK)
	var textures := []
	for path: String in waiting:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		textures.append(ResourceLoader.load_threaded_get(path))
	room.set_meta("finish_textures", textures)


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
	var sfx := ""
	if play_door_sfx:
		sfx = sfx_key if not sfx_key.is_empty() else "door_wood"
	# The zone's fallback_spawns belong to its map pin, which may be far from this door.
	var arrive := _arrive_on_deck.bind(zone_id, world_pos, yaw_deg, PackedVector3Array())
	return await _transfer(zone_id, arrive, sfx, instant, caption)


## Moves to a Marker3D in this room, usually in another space, without reloading.
func travel_within_interior(target_marker: StringName, sfx_key := "door_wood", caption := "", instant := false) -> bool:
	if is_transferring or not is_indoors or _orbit_preview_active:
		return false
	var marker := active_interior_instance.find_child(String(target_marker), true, false) as Marker3D
	if marker == null:
		transfer_failed.emit("Unknown destination: %s" % target_marker)
		return false
	return await _transfer(active_interior_id, _arrive_in_space.bind(marker), sfx_key, instant, caption)


func _transfer(zone_id: String, arrive: Callable, sfx_key: String, instant: bool, caption: String = "") -> bool:
	## Shared frame for every journey. `arrive` returns false if it changed nothing.
	is_transferring = true
	transfer_started.emit(zone_id)
	_lock_player(true)
	if not sfx_key.is_empty():
		AudioManager.play_sfx(sfx_key, -4.0)

	var do_fade := not instant and not GameState.is_reduced_motion()
	if do_fade:
		await _fade_to(1.0, FADE_DURATION)
	var ok: bool = await arrive.call()
	if do_fade:
		await _settle()
	# Without a fade this still lifts the cover used while rooms change over.
	await _fade_to(0.0, FADE_DURATION if do_fade else 0.0)

	_lock_player(false)
	if ok and not caption.is_empty():
		GameState.post_caption(caption, 3.8)
	is_transferring = false
	if ok:
		active_anchors_changed.emit()
	else:
		transfer_failed.emit("Transfer to %s failed; restored your previous position." % zone_id)
	transfer_finished.emit(zone_id, ok)
	return ok


## The first pictures of a place are slow: shaders and reflections are made for them. They
## are drawn behind the black, which lifts once the picture runs evenly.
func _settle() -> void:
	var last := Time.get_ticks_usec()
	var even := 0
	for _i in SETTLE_MOST:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		even = even + 1 if now - last < 20000 else 0
		last = now
		if even >= SETTLE_EVEN:
			return


func _lock_player(locked: bool) -> void:
	if _player != null and _player.has_method("set_controls_locked"):
		_player.set_controls_locked(locked)


func _arrive_in_room(zone_id: String, loc: Dictionary, room: Node3D) -> bool:
	# Both rooms use the same coordinates, so the old one leaves the tree while the
	# new one is tried. It stays registered and intact in case it has to come back.
	var previous := active_interior_instance
	if previous != null:
		if _fade_rect != null:
			_fade_rect.color.a = 1.0
		if _atmosphere != null:
			_atmosphere.rest_room_probes(true)
		_interior_root.remove_child(previous)
	_interior_root.add_child(room)
	# The first signal can arrive before the colliders' first step; the second cannot.
	await get_tree().physics_frame
	await get_tree().physics_frame

	var pose := _find_clear_pose(
		FactDatabase.vec3_from_array(loc.get("spawn_position", [0.0, 0.05, 1.5])),
		float(loc.get("spawn_yaw_deg", 0.0)), 2, FactDatabase.get_fallback_spawns(loc))
	if pose == Vector3.INF:
		_interior_root.remove_child(room)
		room.free()
		if previous != null:
			_interior_root.add_child(previous)
			if _atmosphere != null:
				_atmosphere.rest_room_probes(false)
			_show_space(active_space)
		return false

	_unload_interior()
	active_interior_instance = room
	active_interior_id = zone_id
	is_indoors = true
	_enhance_room(room)
	for view in room.find_children("*", "DeckView", true, false):
		if _ship_root != null:
			view.borrow_finishes(_ship_root)
	_apply_render_layer_recursive(room, 2)
	_set_exterior_active(false)
	if _atmosphere != null:
		_atmosphere.register_room(room)
	# Visitors arrive in the first space.
	_show_space(RoomLighting.spaces_in(room)[0])
	_place_player(pose, float(loc.get("spawn_yaw_deg", 0.0)), true)
	GameState.set_zone(zone_id)
	AudioManager.set_environment_profile(zone_id)
	return true


func _arrive_on_deck(zone_id: String, pos: Vector3, yaw_deg: float, fallbacks: PackedVector3Array) -> bool:
	# The ship's colliders are always present, so check before leaving the room.
	var pose := _find_clear_pose(pos, yaw_deg, 1, fallbacks)
	if pose == Vector3.INF:
		return false
	_unload_interior()
	_set_exterior_active(true)
	_place_player(pose, yaw_deg, false)
	GameState.set_zone(zone_id)
	AudioManager.set_environment_profile(_exterior_audio_profile(zone_id))
	return true


func _arrive_in_space(marker: Marker3D) -> bool:
	var facing := marker.global_basis.z
	var yaw_deg := rad_to_deg(atan2(facing.x, facing.z))
	# No fallback_spawns here: they may belong to another space.
	var pose := _find_clear_pose(marker.global_position, yaw_deg, 2)
	if pose == Vector3.INF:
		return false
	for space in RoomLighting.spaces_in(active_interior_instance):
		if space == marker or space.is_ancestor_of(marker):
			_show_space(space)
	_place_player(pose, yaw_deg, true)
	return true


func _show_space(space: Node3D) -> void:
	active_space = space
	for other in RoomLighting.spaces_in(active_interior_instance):
		other.visible = other == space
	if _atmosphere != null:
		_atmosphere.set_active_space(space)


func _enhance_room(node: Node) -> void:
	## One call per space, because finishes and their light map are shared within a call.
	var holds_spaces := not node.is_in_group(RoomLighting.SPACE_GROUP) and node.find_children("*", "Node3D", true, false).any(
		func(n: Node) -> bool: return n.is_in_group(RoomLighting.SPACE_GROUP))
	if not holds_spaces:
		MaterialEnhancer.enhance_interior_or_prop(node)
		return
	for child in node.get_children():
		_enhance_room(child)


## Returns the authored point, a fallback, or a spot close by where the player can
## stand, in that order. Returns Vector3.INF if there is none.
func _find_clear_pose(pos: Vector3, yaw_deg: float, mask: int, fallbacks := PackedVector3Array()) -> Vector3:
	if _player == null or _can_stand(pos, mask):
		return pos
	for lift: Vector3 in [Vector3.ZERO, Vector3.UP * ARRIVAL_NUDGE]:
		for offset: Vector3 in [Vector3.ZERO] + Array(_ring(ARRIVAL_NUDGE, yaw_deg)):
			if _can_stand(pos + lift + offset, mask) and _is_way_clear(pos, pos + offset, mask):
				return pos + lift + offset
	for spare in fallbacks:
		if _can_stand(spare, mask):
			return spare
	if _is_inside_wall(pos, mask):
		return Vector3.INF
	for reach: float in ARRIVAL_RINGS:
		for offset in _ring(reach, yaw_deg):
			if _can_stand(pos + offset, mask) and _is_way_clear(pos, pos + offset, mask):
				return pos + offset
	return Vector3.INF


func _ring(reach: float, yaw_deg := 0.0, count := 8) -> PackedVector3Array:
	## Evenly spaced directions, starting with the way the visitor will face.
	var out := PackedVector3Array()
	for i in count:
		out.append(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw_deg) + i * TAU / count) * reach)
	return out


func _can_stand(pos: Vector3, mask: int) -> bool:
	var body: CollisionShape3D = _player.get_node("CollisionShape3D")
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = body.shape
	fit.transform = Transform3D(Basis.IDENTITY, pos + body.position + Vector3.UP * ARRIVAL_LIFT)
	fit.collision_mask = mask
	fit.exclude = [_player.get_rid()]
	if not _physics_space().intersect_shape(fit, 1).is_empty():
		return false
	var floor_hit := _cast(pos + Vector3.UP * 0.1, pos + Vector3.DOWN * ARRIVAL_DROP, mask)
	return not floor_hit.is_empty() and floor_hit["normal"].angle_to(Vector3.UP) <= _player.floor_max_angle


func _is_way_clear(from: Vector3, to: Vector3, mask: int) -> bool:
	## A ray ignores only the shape it starts inside, so an obstacle standing on the
	## authored point can be left on any side, but nothing beyond it can be crossed.
	for height: float in ARRIVAL_SIGHT_HEIGHTS:
		if not _cast(from + Vector3.UP * height, to + Vector3.UP * height, mask).is_empty():
			return false
	return true


func _is_inside_wall(pos: Vector3, mask: int) -> bool:
	## True if something at head height covers the point and runs on past the ring so
	## that its open sides are apart. Neither side is then known to be the right one.
	var head := pos + Vector3.UP * float(ARRIVAL_SIGHT_HEIGHTS[-1])
	for obstacle in _shapes_at(head, mask):
		# Close enough together to catch a partition 8 cm thick at any angle.
		var inside: Array = Array(_ring(ARRIVAL_RINGS[-1], 0.0, 96)).map(
			func(offset: Vector3) -> bool: return obstacle in _shapes_at(head + offset, mask))
		var edges := 0
		for i in inside.size():
			if inside[i] != inside[i - 1]:
				edges += 1
		if edges > 2:
			return true
	return false


func _shapes_at(point: Vector3, mask: int) -> Array:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = point
	query.collision_mask = mask
	query.exclude = [_player.get_rid()]
	return _physics_space().intersect_point(query).map(func(hit: Dictionary) -> Array: return [hit["rid"], hit["shape"]])


func _cast(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return _physics_space().intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask, [_player.get_rid()]))


func _physics_space() -> PhysicsDirectSpaceState3D:
	return _player.get_world_3d().direct_space_state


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
		if _atmosphere != null:
			_atmosphere.unregister_room(active_interior_instance)
		# Leave the tree now, so its colliders never overlap the next place.
		if active_interior_instance.is_inside_tree():
			_interior_root.remove_child(active_interior_instance)
		active_interior_instance.queue_free()
		active_interior_instance = null
	active_space = null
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
	_player.velocity = Vector3.ZERO


## Where the visitor stands, for a saved game.
func current_spot() -> Dictionary:
	var at := _player.global_position
	return {
		"room": active_interior_id,
		"space": String(active_space.name) if active_space != null else "",
		"position": [at.x, at.y, at.z],
		"yaw_deg": rad_to_deg(_player.rotation.y),
	}


## After arriving in the same room, or on deck: back to the very spot. False, and the visitor
## stays at the arrival point, if it is elsewhere or something stands there now.
func return_to_spot(spot: Dictionary) -> bool:
	var at: Variant = spot.get("position")
	if not at is Array or at.size() != 3 or str(spot.get("room", "")) != active_interior_id:
		return false
	var yaw_deg := float(spot.get("yaw_deg", 0.0))
	var pose := _find_clear_pose(FactDatabase.vec3_from_array(at), yaw_deg, 2 if is_indoors else 1)
	if pose == Vector3.INF:
		return false
	if is_indoors:
		for space in RoomLighting.spaces_in(active_interior_instance):
			if space.name == str(spot.get("space", "")):
				_show_space(space)
	_place_player(pose, yaw_deg, is_indoors)
	active_anchors_changed.emit()
	return true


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
