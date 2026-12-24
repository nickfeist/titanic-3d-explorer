extends Node3D

## Smoothly interpolates between Late-Afternoon North Atlantic Day and
## the Starry Moonless Night of April 14, 1912, driving sky, sun/starlight,
## ocean calmness, deck lamps, and nightglow exterior materials.

## The change between day (0) and night (1), at every step and at both ends.
signal blend_changed(t: float)

@export var world_environment_path: NodePath
@export var sun_light_path: NodePath
@export var ocean_path: NodePath
@export var ship_lights_path: NodePath

var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D
var _ocean: Node
var _ship_lights: Node3D
const SUN_AZIMUTH := 47.0
const SUN_ELEVATION := 24.0
## Strength outdoors of the sun and of the sky's light.
const DAY_SUN := 2.65
const DAY_AMBIENT := 0.72
## There was no moon. This is what eyes used to the dark make of stars and the glow of the
## air, from almost overhead so that decks can be told from walls. The lamps do the rest.
const STARLIGHT := 0.05
const NIGHT_AMBIENT := 1.25

var _smoke_mat: ShaderMaterial
var _sky_mat: ShaderMaterial
## As night_air.gdshaderinc has it at the horizon.
const NIGHT_HAZE := Color(0.120, 0.146, 0.167)
var day_sky: DaySky
var night_stars: NightStars
var _env: Environment
## Exposure, colour tables and air.
var look: ShipLook

var _nightglow_materials: Array[StandardMaterial3D] = []
const ShipWindows := preload("res://scripts/world/finishes/windows.gd")
var _windows: Array[ShaderMaterial] = []
var _wind_cloth: Array[ShaderMaterial] = []
var _wind_phase := 0.0
var _deck_lights: Array[Light3D] = []
var _probes: Array[ReflectionProbe] = []
var _room_shell: Array[ShaderMaterial] = []
var _indoors := false
var _room: RoomLighting
var _room_root: Node3D
var _room_horizon: Node

## 0 by day and 1 at night. Read only.
var night_blend: float:
	get:
		return _night_blend

var _night_blend: float = 0.0
var _target_night_blend: float = 0.0


func _add_probe(parent: Node, center: Vector3, size: Vector3, layer: int) -> void:
	var probe := ReflectionProbe.new()
	probe.size = size
	probe.box_projection = true
	probe.position = center
	probe.cull_mask = layer
	probe.reflection_mask = layer
	probe.interior = layer == 2
	probe.enable_shadows = true
	probe.max_distance = 30.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	parent.add_child(probe)
	_probes.append(probe)


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D
	_ocean = get_node_or_null(ocean_path)
	_ship_lights = get_node_or_null(ship_lights_path) as Node3D

	_setup_environment()
	if _ship_lights != null:
		_add_ship_lights()
		_add_funnel_smoke()
		_collect_deck_lights(_ship_lights)

	GameState.lighting_changed.connect(_on_lighting_changed)
	_target_night_blend = 1.0 if GameState.is_night else 0.0
	_night_blend = _target_night_blend
	_apply_blend(_night_blend)


func _setup_environment() -> void:
	if _world_env == null:
		return
	_env = Environment.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://assets/materials/atlantic_sky.gdshader")
	day_sky = DaySky.new()
	add_child(day_sky)
	day_sky.setup(_sky_mat, Basis.from_euler(Vector3(deg_to_rad(-SUN_ELEVATION), deg_to_rad(SUN_AZIMUTH), 0.0)).z)
	day_sky.shade_sea(_ocean)
	night_stars = NightStars.new()
	add_child(night_stars)
	night_stars.setup(_sky_mat)
	NightStars.mirror_in(_ocean)
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.88
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.0
	_env.adjustment_enabled = true
	_env.ssao_enabled = true
	_env.ssao_radius = 0.7
	_env.ssao_intensity = 2.7
	_env.ssao_power = 1.7
	# A little in direct light too, or things in the sun seem to float on the deck.
	_env.ssao_light_affect = 0.12
	_env.ssil_enabled = true
	_env.ssil_radius = 3.2
	_env.ssil_intensity = 0.42
	_env.ssr_enabled = true
	_env.ssr_max_steps = 48
	_env.ssr_fade_in = 0.15
	_env.ssr_fade_out = 2.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.42
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.15
	# Small and tight: the finest levels only.
	_env.set_glow_level(0, 0.5)
	_env.set_glow_level(1, 0.7)
	_env.set_glow_level(2, 0.3)
	_env.set_glow_level(3, 0.08)
	_env.volumetric_fog_length = 96.0
	_env.volumetric_fog_albedo = Color(0.96, 0.98, 1.0)
	_env.volumetric_fog_anisotropy = 0.55
	_env.volumetric_fog_ambient_inject = 0.0
	_env.volumetric_fog_sky_affect = 0.0
	_env.fog_enabled = true
	_env.fog_density = 0.00048
	_env.fog_aerial_perspective = 0.67
	GraphicsQuality.use_environment(_env)
	_world_env.environment = _env
	look = ShipLook.new()
	look.name = "ShipLook"
	add_child(look)
	look.setup(_env, _sun_light)
	if _sun_light:
		# Metres at which each shadow map ends: 7, 26 and 90, then the whole ship.
		_sun_light.directional_shadow_split_1 = 0.0195
		_sun_light.directional_shadow_split_2 = 0.072
		_sun_light.directional_shadow_split_3 = 0.25
		_sun_light.shadow_bias = 0.03
		_sun_light.shadow_normal_bias = 0.8


func register_exterior_root(exterior_root: Node) -> void:
	_nightglow_materials.clear()
	_windows.clear()
	_wind_cloth.clear()
	_scan_nightglow_materials(exterior_root)
	if not GraphicsQuality.level_changed.is_connected(_detail_windows):
		GraphicsQuality.level_changed.connect(_detail_windows)
	_detail_windows(GraphicsQuality.level)
	_add_probe(exterior_root, Vector3(7.95, 19.5, -63), Vector3(3.55, 4.6, 18.0), 1)
	_add_probe(exterior_root, Vector3(4.96, 19.74, -74.47), Vector3(5.0, 4.2, 4.7), 1)
	_add_probe(exterior_root, Vector3(5.61, 19.4, -51.88), Vector3(6.8, 3.4, 5.0), 1)
	_apply_blend(_night_blend)


func register_room(room: Node3D) -> void:
	## Take over a room's lights, probes and, if it has one, its view of the sea.
	if room == null or room == _room_root:
		return
	unregister_room(_room_root)
	_room_root = room
	var collected: Array[RoomLighting] = []
	for space in RoomLighting.spaces_in(room):
		var lighting := _lighting_for(space)
		if lighting == null or lighting in collected:
			continue
		collected.append(lighting)
		lighting.collect()
		for i in lighting.probe_centers.size():
			_add_probe(lighting.get_parent(), lighting.probe_centers[i], lighting.probe_sizes[i], 2)
	_room_horizon = room.find_child("LocalOceanHorizon", true, false)
	if _room_horizon != null and _room_horizon.has_method("set_night_mix"):
		_room_horizon.set_night_mix(_night_blend)
		if day_sky:
			day_sky.shade_sea(_room_horizon)
			NightStars.mirror_in(_room_horizon)
	set_active_space(RoomLighting.spaces_in(room)[0])


func unregister_room(room: Node3D) -> void:
	if room == null or room != _room_root:
		return
	_room_root = null
	_room_horizon = null
	_room = null
	_room_shell = []
	for probe in _probes.duplicate():
		if room.is_ancestor_of(probe):
			_probes.erase(probe)
			probe.queue_free()
	_apply_room_light(_night_blend)


## The renderer takes several frames over a probe, and fails if the probe leaves the tree
## meanwhile. So a room that leaves only for a time hides its probes from the renderer first.
func rest_room_probes(resting: bool) -> void:
	for probe in _probes:
		if _room_root != null and _room_root.is_ancestor_of(probe):
			RenderingServer.instance_set_base(probe.get_instance(), RID() if resting else probe.get_base())


func set_active_space(space: Node3D) -> void:
	## Light the registered room for the space the visitor is in.
	if space == null or _room_root == null:
		return
	_room = _lighting_for(space)
	_room_shell = _room.shells if _room else ([] as Array[ShaderMaterial])
	_apply_room_light(_night_blend)
	for probe in _probes:
		if space.is_ancestor_of(probe):
			probe.update_mode = ReflectionProbe.UPDATE_ONCE


func _lighting_for(space: Node3D) -> RoomLighting:
	var own := space.get_node_or_null("RoomLighting") as RoomLighting
	return own if own else _room_root.get_node_or_null("RoomLighting") as RoomLighting


func set_active_render_layer(layer_mask: int) -> void:
	## Isolate directional sun/moon lighting strictly to the active layer (1=Exterior, 2=Interior)
	## so exterior hull geometry never casts shadows into enclosed rooms.
	if _sun_light != null:
		_sun_light.light_cull_mask = layer_mask
		_indoors = layer_mask == 2
		_apply_room_light(_night_blend)
		# The room is hidden during orbit, so refresh reflections once it returns.
		if _indoors:
			for probe in _probes:
				if probe.reflection_mask == 2:
					probe.update_mode = ReflectionProbe.UPDATE_ONCE


func _scan_nightglow_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surf_idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(surf_idx)
				if mat == null:
					continue
				if mat.has_meta(MaterialEnhancer.WIND_CLOTH) and not mat in _wind_cloth:
					_wind_cloth.append(mat)
				if mat is ShaderMaterial and mat.shader == ShipWindows.SHADER:
					if mat not in _windows:
						_windows.append(mat)
					continue
				var lname := mat.resource_name.to_lower()
				if "nightglow" in lname or "lamp" in lname or "porthole_lit" in lname:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup != null:
						dup.emission_enabled = true
						dup.emission = Color("ffb867")
						dup.set_meta("night_energy", 4.2)
						dup.emission_energy_multiplier = 0.0
						mi.set_surface_override_material(surf_idx, dup)
						_nightglow_materials.append(dup)
	for child in node.get_children():
		_scan_nightglow_materials(child)


func _detail_windows(level: int) -> void:
	for glass in _windows:
		ShipWindows.set_simple(glass, level == GraphicsQuality.LOW)


func _add_funnel_smoke() -> void:
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = preload("res://assets/materials/funnel_smoke.gdshader")
	_smoke_mat.set_shader_parameter("turbulence", preload("res://assets/textures/sea.png"))
	var particles := MultiMesh.new()
	particles.transform_format = MultiMesh.TRANSFORM_3D
	particles.mesh = QuadMesh.new()
	particles.instance_count = 48
	for i in particles.instance_count:
		particles.set_instance_transform(i, Transform3D.IDENTITY)
	particles.custom_aabb = AABB(Vector3(-32, -8, -12), Vector3(56, 48, 148))
	# The fourth uptake is a ventilator.
	for z in [-58.45, -23.71, 11.95]:
		var plume := MultiMeshInstance3D.new()
		plume.position = Vector3(0, 42.1, z)
		plume.multimesh = particles
		plume.material_override = _smoke_mat
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ship_lights.add_child(plume)


func _add_ship_lights() -> void:
	for side in [-1, 1]:
		# Match the upper-deck posts and the brass bulkhead fixtures.
		for z in range(-36, 75, 10):
			_add_pool(Vector3(13.41 * side, 19.96, z), 1.6, 7.2)
		for z in [-68.0, -61.0, -55.2]:
			_add_pool(Vector3(7.02 * side, 19.92, z), 0.47, 5.1)
		# Warm light spilling out along the promenade and funnel casings.
		for z in range(-69, 74, 10):
			_add_pool(Vector3(12.55 * side, 16.47, z), 2.15, 8.4)
		for z in [-58.6, -23.86, 11.8, 47.0]:
			_add_pool(Vector3(4.85 * side, 23.0, z), 5.7, 16.0)
		# Milestone 2A: Forecastle, Forward Brow, Aft Terrace, Well Decks, Poop Deck & Docking Bridge
		_add_pool(Vector3(3.3 * side, 17.5, -122.0), 1.15, 12.0)
		_add_pool(Vector3(6.8 * side, 16.5, -106.0), 1.25, 13.0)
		_add_pool(Vector3(7.5 * side, 13.8, -88.0), 1.35, 14.0)
		_add_pool(Vector3(10.0 * side, 17.4, -78.2), 1.10, 9.0)
		_add_pool(Vector3(12.6 * side, 17.4, 82.0), 1.55, 12.5)
		_add_pool(Vector3(9.5 * side, 13.0, 94.0), 1.35, 14.0)
		_add_pool(Vector3(10.6 * side, 15.3, 108.5), 1.35, 13.5)
		_add_pool(Vector3(8.5 * side, 15.7, 120.0), 1.25, 12.5)
		_add_pool(Vector3(7.0 * side, 18.4, 124.0), 1.15, 10.5)
	# Subtle warm glow at Foremast Ladder access on Forward Well Deck & Crow's Nest telephone box
	_add_pool(Vector3(1.5, 13.0, -90.5), 0.95, 7.5)
	_add_pool(Vector3(0.0, 29.0, -89.8), 0.28, 4.2)


func _add_pool(pos: Vector3, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color("ffaf68")
	light.light_energy = energy
	light.omni_range = radius
	light.omni_attenuation = 1.65
	light.light_cull_mask = 1
	light.position = pos
	_ship_lights.add_child(light)


func _collect_deck_lights(node: Node) -> void:
	if node is Light3D:
		var l := node as Light3D
		l.set_meta("night_energy", l.light_energy)
		_deck_lights.append(l)
	for child in node.get_children():
		_collect_deck_lights(child)


func _on_lighting_changed(night: bool) -> void:
	_target_night_blend = 1.0 if night else 0.0
	if GameState.is_reduced_motion():
		_night_blend = _target_night_blend
		_apply_blend(_night_blend)


func _process(delta: float) -> void:
	if _night_blend != _target_night_blend:
		var speed := 1.0 / 1.2
		_night_blend = move_toward(_night_blend, _target_night_blend, delta * speed)
		_apply_blend(_night_blend)
	_move_cloth(delta)


## The phase is added up here, so the cloth never jumps when the wind changes, and it holds
## its shape with reduced motion.
func _move_cloth(delta: float) -> void:
	if GameState.is_reduced_motion():
		return
	_wind_phase = fmod(_wind_phase + delta * lerpf(1.0, 0.35, _night_blend), 200.0 * PI)
	for cloth in _wind_cloth:
		cloth.set_shader_parameter("phase", _wind_phase)


func _apply_room_light(t: float) -> void:
	if day_sky:
		day_sky.indoors = _indoors
		day_sky.watched = t < 1.0 and not (_indoors and _room and _room.fixed_blend >= 0.0)
	if _room:
		_room.apply(t)
	if _env:
		# Until its own reflections are ready, a room without daylight would mirror the blue sky.
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if _indoors and _room and _room.fixed_blend >= 0.0 else Environment.REFLECTION_SOURCE_BG
		_env.ambient_light_energy = _room.ambient(t) if _indoors and _room else lerpf(DAY_AMBIENT, NIGHT_AMBIENT, t)
		# Outdoors the ship's light map has the broad shade, and this only adds the fine creases.
		_env.ssao_intensity = 2.7 if _indoors else 1.5
		# A room without daylight keeps one picture setting, whatever the time.
		var time := _room.fixed_blend if _indoors and _room and _room.fixed_blend >= 0.0 else t
		# Outdoors the contrast is in the colour tables, and this number only fits them.
		_env.adjustment_contrast = lerpf(1.075, 1.016, time) if _indoors else ShipLook.FIT
		_env.ambient_light_color = Color("b0bcc8").lerp(Color("6b6e75"), time)
		# The night's haze is the faint glow of its own air. The sky has that in it already.
		_env.fog_light_color = Color("809cb5").lerp(NIGHT_HAZE, time)
		_env.fog_aerial_perspective = lerpf(0.67, 0.0, time)
		_env.fog_sky_affect = lerpf(1.0, 0.0, time)
		_env.fog_density = lerpf(0.00031, 0.00026, time)
		_env.glow_intensity = lerpf(0.4, 0.92, time)
	# Keep the hull from illuminating the room through opaque walls at night.
	if _sun_light:
		# Cameras cull lights by their own layer, as well as by what they light.
		_sun_light.layers = 2 if _indoors and _room and _room.live_sun else 1
		var day_sun := _room.sun_day if _indoors and _room else DAY_SUN
		_sun_light.light_energy = lerpf(day_sun, 0.0 if _indoors else STARLIGHT, t)
		_sun_light.shadow_enabled = _indoors or t < 0.98
	if look:
		look.set_place(_indoors, _room, t)


func _apply_blend(t: float) -> void:
	_apply_room_light(t)
	# Refresh once at either endpoint, avoiding six new views every frame.
	if t == _target_night_blend:
		for probe in _probes:
			probe.update_mode = ReflectionProbe.UPDATE_ONCE
	for cloth in _wind_cloth:
		cloth.set_shader_parameter("wind", lerpf(1.0, 0.2, t))
	if _smoke_mat != null:
		_smoke_mat.set_shader_parameter("night_mix", t)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("night_mix", t)
		day_sky.set_day(1.0 - t)
		night_stars.set_night(t)

	if _sun_light != null:
		_sun_light.rotation_degrees = Vector3(-lerpf(SUN_ELEVATION, 74.0, t), SUN_AZIMUTH, 0.0)
		_sun_light.light_color = Color("ffe0b8").lerp(Color("dfe5f0"), t)

	if _ocean != null and _ocean.has_method("set_night_mix"):
		_ocean.set_night_mix(t)

	if is_instance_valid(_room_horizon) and _room_horizon.has_method("set_night_mix"):
		_room_horizon.set_night_mix(t)

	var glow_strength := smoothstep(0.25, 0.95, t)
	for mat in _nightglow_materials:
		mat.emission_energy_multiplier = glow_strength * float(mat.get_meta("night_energy"))

	for glass in _windows:
		ShipWindows.light(glass, glow_strength, t)

	for l in _deck_lights:
		var base_e := float(l.get_meta("night_energy", 2.0))
		l.light_energy = base_e * glow_strength
		l.visible = glow_strength > 0.02
	blend_changed.emit(t)
