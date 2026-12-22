extends Node3D

## Smoothly interpolates between Late-Afternoon North Atlantic Day and
## the Starry Moonless Night of April 14, 1912, driving sky, sun/starlight,
## ocean calmness, deck lamps, and nightglow exterior materials.

@export var world_environment_path: NodePath
@export var sun_light_path: NodePath
@export var ocean_path: NodePath
@export var ship_lights_path: NodePath

var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D
var _ocean: Node
var _ship_lights: Node3D
var _sky_mat: ProceduralSkyMaterial
var _env: Environment
var _star_dome: MeshInstance3D
var _star_mat: StandardMaterial3D

var _nightglow_materials: Array[StandardMaterial3D] = []
var _deck_lights: Array[Light3D] = []
var _interior_horizons: Array[Node] = []

var _night_blend: float = 0.0
var _target_night_blend: float = 0.0


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D
	_ocean = get_node_or_null(ocean_path)
	_ship_lights = get_node_or_null(ship_lights_path) as Node3D

	_setup_environment()
	_build_starfield_dome()
	if _ship_lights != null:
		_collect_deck_lights(_ship_lights)

	GameState.lighting_changed.connect(_on_lighting_changed)
	_target_night_blend = 1.0 if GameState.is_night else 0.0
	_night_blend = _target_night_blend
	_apply_blend(_night_blend)


func _setup_environment() -> void:
	if _world_env == null:
		return
	_env = Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.72
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.05
	_env.ssao_enabled = true
	_env.ssao_radius = 0.85
	_env.ssao_intensity = 1.65
	_env.ssao_power = 1.4
	_env.ssil_enabled = true
	_env.ssil_radius = 3.2
	_env.ssil_intensity = 0.65
	_env.ssr_enabled = true
	_env.ssr_max_steps = 48
	_env.ssr_fade_in = 0.15
	_env.ssr_fade_out = 2.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.42
	_env.glow_bloom = 0.14
	_env.fog_enabled = true
	_env.fog_density = 0.00048
	_env.fog_aerial_perspective = 0.45
	_world_env.environment = _env


func _build_starfield_dome() -> void:
	## Crisp star points rendered at far sky distance on Render Layers 1 & 2 (fades in at night).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 360
	var quad := SphereMesh.new()
	quad.radius = 1.6
	quad.height = 3.2
	quad.radial_segments = 6
	quad.rings = 4
	mm.mesh = quad

	var rng := RandomNumberGenerator.new()
	rng.seed = 19120414
	for i in range(mm.instance_count):
		var theta := rng.randf_range(0.0, TAU)
		var phi := rng.randf_range(0.08, PI * 0.48)
		var r := 780.0
		var pos := Vector3(
			r * cos(phi) * cos(theta),
			r * sin(phi),
			r * cos(phi) * sin(theta)
		)
		var sc := rng.randf_range(0.45, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), pos))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "April14Starfield"
	mmi.multimesh = mm
	mmi.layers = 3 # Visible in Exterior (Layer 1) and Interior windows (Layer 2)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star_mat = StandardMaterial3D.new()
	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_mat.albedo_color = Color(0.92, 0.95, 1.0, 0.0)
	mmi.material_override = _star_mat
	add_child(mmi)


func register_exterior_root(exterior_root: Node) -> void:
	_nightglow_materials.clear()
	_scan_nightglow_materials(exterior_root)
	_apply_blend(_night_blend)


func register_interior_horizon(ocean_node: Node) -> void:
	if ocean_node != null and not (ocean_node in _interior_horizons):
		_interior_horizons.append(ocean_node)
		if ocean_node.has_method("set_night_mix"):
			ocean_node.set_night_mix(_night_blend)


func unregister_interior_horizon(ocean_node: Node) -> void:
	_interior_horizons.erase(ocean_node)


func set_active_render_layer(layer_mask: int) -> void:
	## Isolate directional sun/moon lighting strictly to the active layer (1=Exterior, 2=Interior)
	## so exterior hull geometry never casts shadows into enclosed rooms.
	if _sun_light != null:
		_sun_light.light_cull_mask = layer_mask


func _scan_nightglow_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surf_idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(surf_idx)
				if mat == null:
					continue
				var lname := mat.resource_name.to_lower()
				if "nightglow" in lname or "lamp" in lname or "porthole_lit" in lname:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup != null:
						dup.emission_enabled = true
						dup.emission = Color(1.0, 0.80, 0.46)
						dup.emission_energy_multiplier = 0.0
						mi.set_surface_override_material(surf_idx, dup)
						_nightglow_materials.append(dup)
	for child in node.get_children():
		_scan_nightglow_materials(child)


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
	if absf(_night_blend - _target_night_blend) > 0.001:
		var speed := 1.0 / 1.2
		_night_blend = move_toward(_night_blend, _target_night_blend, delta * speed)
		_apply_blend(_night_blend)


func _apply_blend(t: float) -> void:
	if _sky_mat != null:
		_sky_mat.sky_top_color = Color(0.18, 0.42, 0.72).lerp(Color(0.008, 0.014, 0.036), t)
		_sky_mat.sky_horizon_color = Color(0.76, 0.70, 0.62).lerp(Color(0.022, 0.036, 0.068), t)
		_sky_mat.ground_bottom_color = Color(0.04, 0.11, 0.19).lerp(Color(0.004, 0.008, 0.018), t)
		_sky_mat.ground_horizon_color = Color(0.55, 0.57, 0.60).lerp(Color(0.018, 0.028, 0.052), t)
		_sky_mat.sun_angle_max = lerpf(18.0, 2.5, t)

	if _env != null:
		_env.ambient_light_energy = lerpf(0.95, 0.30, t)
		_env.fog_light_color = Color(0.70, 0.68, 0.66).lerp(Color(0.018, 0.028, 0.055), t)
		_env.fog_density = lerpf(0.00048, 0.00032, t)
		_env.glow_intensity = lerpf(0.28, 0.72, t)

	if _sun_light != null:
		# Late afternoon sun ~22 deg elevation -> subtle cold starlight at night
		_sun_light.rotation_degrees = Vector3(lerpf(-22.0, -52.0, t), lerpf(-42.0, 25.0, t), 0.0)
		_sun_light.light_color = Color(1.0, 0.91, 0.78).lerp(Color(0.46, 0.58, 0.85), t)
		_sun_light.light_energy = lerpf(2.35, 0.28, t)

	if _star_mat != null:
		_star_mat.albedo_color = Color(0.92, 0.95, 1.0, smoothstep(0.35, 0.95, t))

	if _ocean != null and _ocean.has_method("set_night_mix"):
		_ocean.set_night_mix(t)

	for ih in _interior_horizons:
		if is_instance_valid(ih) and ih.has_method("set_night_mix"):
			ih.set_night_mix(t)

	var glow_strength := smoothstep(0.25, 0.95, t)
	for mat in _nightglow_materials:
		mat.emission_energy_multiplier = glow_strength * 2.4

	for l in _deck_lights:
		var base_e := float(l.get_meta("night_energy", 2.0))
		l.light_energy = base_e * glow_strength
		l.visible = glow_strength > 0.02
