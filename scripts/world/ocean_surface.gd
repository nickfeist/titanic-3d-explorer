class_name OceanSurface
extends MeshInstance3D

## The North Atlantic around one place: the ship, or a room's window (LocalOceanHorizon).
## All of them share one OceanSimulation, which runs only while a camera can see one of them.
## The mesh is a disc of rings that the shader keeps around the camera, out to the horizon.

## The size and detail that room scenes were made with. The sea now reaches the horizon.
@export var plane_size: Vector2 = Vector2(2400.0, 2400.0)
@export var subdivisions: int = 96
@export var wake_enabled: bool = true
## A part of the room that lies below the sea, in metres from this node: x and z. The sea is
## kept out of it. Leave 2 m or more round it, because the sheet is coarse.
@export var hollow := Rect2()

## For each GraphicsQuality level: rings and spokes, and frames for each step of the waves.
const DETAIL: Array[Dictionary] = [
	{"rings": 130, "spokes": 160, "every": 2},
	{"rings": 220, "spokes": 256, "every": 2},
	{"rings": 340, "spokes": 400, "every": 1},
	{"rings": 520, "spokes": 640, "every": 1},
]
const FALLBACK_WAVES := 24

static var _bound: Array[WeakRef] = []
static var _bound_frame := -1

var simulation: OceanSimulation
var _shader_mat := ShaderMaterial.new()
var _every := 1


## Keeps the uniforms of ocean_common.gdshaderinc right in `material`, for as long as it lives.
static func bind(material: ShaderMaterial) -> void:
	_bound.append(weakref(material))
	_feed(material, OceanSimulation.shared())


## Height of the sea at `point` (x and z in ship coordinates), in m from sea level. `ahead` is
## in seconds from now. It costs about 0.3 ms, so ask for a few points in a frame, not hundreds.
static func height_at(point: Vector2, ahead: float = 0.0) -> float:
	var sim := OceanSimulation.shared()
	return OceanWaves.shared().height(point, sim.clock + ahead, sim.drift + ahead * OceanWaves.AFT_SPEED, sim.night)


## Half the ship's breadth at the waterline. The shaders have the same in ocean_hull_beam().
static func hull_beam(z: float) -> float:
	return 14.15 * (1.0 - pow(clampf(absf(z) / 134.5, 0.0, 1.0), 2.8 if z < 0.0 else 5.5))


static func _feed(material: ShaderMaterial, sim: OceanSimulation) -> void:
	material.set_shader_parameter("ocean_displacement", sim.displacement)
	material.set_shader_parameter("ocean_drift", sim.drift)


func _ready() -> void:
	simulation = OceanSimulation.shared()
	custom_aabb = AABB(Vector3(-9000, -400, -9000), Vector3(18000, 800, 18000))
	extra_cull_margin = 16000.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shader_mat.set_shader_parameter("sea", preload("res://assets/textures/sea.png"))
	_shader_mat.set_shader_parameter("wake_enabled", wake_enabled)
	_shader_mat.set_shader_parameter("night_mix", 0.0)
	var middle := hollow.get_center()
	_shader_mat.set_shader_parameter("hollow", Vector4(middle.x, middle.y, hollow.size.x / 2.0, hollow.size.y / 2.0))
	material_override = _shader_mat
	_use_shader()
	GraphicsQuality.level_changed.connect(_use_level)
	_use_level(GraphicsQuality.level)


func _use_shader() -> void:
	if not simulation.ready:
		_shader_mat.shader = preload("res://assets/materials/ocean_fallback.gdshader")
	else:
		_shader_mat.shader = preload("res://assets/materials/ocean_shader.gdshader") if wake_enabled else preload("res://assets/materials/ocean_room.gdshader")
		_shader_mat.set_shader_parameter("ocean_slopes", simulation.slopes)
		_shader_mat.set_shader_parameter("ocean_slopes_fine", simulation.slopes)
		_shader_mat.set_shader_parameter("ocean_lengths", Vector4(OceanWaves.LENGTHS[0], OceanWaves.LENGTHS[1], OceanWaves.LENGTHS[2], OceanWaves.LENGTHS[3]))
	_refresh()


func _use_level(level: int) -> void:
	var detail := DETAIL[level]
	# A window shows little of the sea, so rooms have a plain mesh and a step every other frame.
	_every = detail["every"] if wake_enabled else maxi(detail["every"], 2)
	var fine := detail if wake_enabled else DETAIL[mini(level, GraphicsQuality.MEDIUM) if level > GraphicsQuality.HIGH else GraphicsQuality.LOW]
	mesh = _disc(fine["rings"], fine["spokes"])
	_shader_mat.set_shader_parameter("ring_step", maxf(6.3 / fine["rings"], TAU / fine["spokes"]))


func _disc(rings: int, spokes: int) -> ArrayMesh:
	if simulation.discs.has(rings):
		return simulation.discs[rings]
	var points: PackedVector3Array = []
	var shares: PackedVector2Array = []
	var order: PackedInt32Array = []
	for ring in rings + 1:
		for spoke in spokes:
			# Every other ring is turned by half a step, which hides the spokes.
			var angle := TAU * (spoke + 0.5 * (ring % 2)) / spokes
			points.append(Vector3(cos(angle), 0.0, sin(angle)))
			shares.append(Vector2(float(ring) / rings, 0.0))
	for ring in rings:
		for spoke in spokes:
			var a := ring * spokes + spoke
			var b := ring * spokes + (spoke + 1) % spokes
			var c := a + spokes
			var d := b + spokes
			order.append_array([a, b, c, b, d, c] if ring % 2 == 0 else [a, b, d, a, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = shares
	arrays[Mesh.ARRAY_INDEX] = order
	var disc := ArrayMesh.new()
	disc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	simulation.discs[rings] = disc
	return disc


## Whether the camera in use can see this sea. The one on deck stays in the tree in rooms.
func is_watched() -> bool:
	var camera := get_viewport().get_camera_3d()
	return is_visible_in_tree() and (camera == null or camera.cull_mask & layers != 0)


func _process(delta: float) -> void:
	if not is_watched():
		return
	simulation.advance(delta, _every)
	_refresh()


func _refresh() -> void:
	_feed(_shader_mat, simulation)
	if not simulation.ready:
		_shader_mat.set_shader_parameter("waves", OceanWaves.shared().strongest(FALLBACK_WAVES, simulation.clock, simulation.drift, simulation.night))
	if _bound_frame != Engine.get_process_frames():
		_bound_frame = Engine.get_process_frames()
		for i in range(_bound.size() - 1, -1, -1):
			var material: ShaderMaterial = _bound[i].get_ref()
			if material == null:
				_bound.remove_at(i)
			else:
				_feed(material, simulation)


func set_night_mix(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if simulation != null:
		simulation.night = value
	_shader_mat.set_shader_parameter("night_mix", value)
