class_name ShipWash
extends Node3D

## The ship in the water. The sea's own shader draws the wash and wake from two maps
## (ocean_wash.gdshaderinc). This node sets them, and adds what the sea's mesh is too coarse
## for: the sheet of water that climbs the bow, and its spray.
## The ship stands still while the sea passes at 4.6 m/s. Wave lengths are those of 21 knots,
## and heights and foam are chosen by eye.

const NEAR := preload("res://assets/textures/sea/wash_near.exr")
const FAR := preload("res://assets/textures/sea/wash_far.exr")
const FOAM := preload("res://assets/textures/sea/foam.png")
## Half the ship's breadth at the waterline, for each 2 m from the stem. Measured.
const PLATING: PackedFloat32Array = [0.25, 1.0, 1.55, 2.05, 2.55, 3.03, 3.42, 3.82, 4.23, 4.66, 5.1, 5.5, 5.92, 6.38, 6.76, 7.2, 7.6, 8.35, 8.98]
const STEM := -134.4
const SHEET := 32.0 # length, m
const NIGHT_HEIGHT := 0.72 # as in ship_height()

static var _near_image: Image
static var _far_image: Image

var sea: OceanSurface
var sheet := MeshInstance3D.new()
var spray: Array[GPUParticles3D] = []
var _sheet_mat := ShaderMaterial.new()


## How far the ship raises the water at `point` (x and z in ship coordinates), in m.
static func raised(point: Vector2, night: float = 0.0) -> float:
	if _near_image == null:
		_near_image = NEAR.get_image()
		_far_image = FAR.get_image()
	var x := absf(point.x)
	if x > 383.0 or point.y < -149.0 or point.y > 2440.0:
		return 0.0
	var near := (1.0 - smoothstep(33.0, 39.0, x)) * (1.0 - smoothstep(158.0, 173.0, point.y)) * float(point.y >= -145.8)
	var h := 0.0
	if near > 0.0:
		h += near * _read(_near_image, Vector2(x / 40.0, (point.y + 146.0) / 320.0))
	if near < 1.0:
		h += (1.0 - near) * _read(_far_image, Vector2(x / 384.0, sqrt((point.y + 150.0) / 2600.0)))
	return h * lerpf(1.0, NIGHT_HEIGHT, night)


## Height of the water with the ship's own waves, in m from sea level.
static func height_at(point: Vector2, ahead: float = 0.0) -> float:
	return OceanSurface.height_at(point, ahead) + raised(point, OceanSimulation.shared().night)


static func _read(map: Image, uv: Vector2) -> float:
	var size := map.get_size()
	var at := (uv * Vector2(size) - Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2(size - Vector2i.ONE) - Vector2(0.001, 0.001))
	var low := Vector2i(at)
	var part := at - Vector2(low)
	var right := Vector2i(mini(low.x + 1, size.x - 1), low.y)
	var top := lerpf(map.get_pixelv(low).r, map.get_pixelv(right).r, part.x)
	var down := Vector2i(0, 1) if low.y + 1 < size.y else Vector2i.ZERO
	return lerpf(top, lerpf(map.get_pixelv(low + down).r, map.get_pixelv(right + down).r, part.x), part.y)


func _ready() -> void:
	name = "ShipWash"
	_sheet_mat.shader = preload("res://assets/materials/ship_bow_wave.gdshader")
	_set_maps(_sheet_mat)
	OceanSurface.bind(_sheet_mat)
	sheet.name = "BowWave"
	sheet.mesh = _sheet_mesh()
	sheet.material_override = _sheet_mat
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3(-16, -4, STEM - 2), Vector3(32, 10, SHEET + 4))
	# Without a RenderingDevice the sea has no maps to sit on: the plain sea shows the bow wave alone.
	sheet.visible = OceanSimulation.shared().ready
	add_child(sheet)
	for side: float in [1.0, -1.0]:
		for mist: bool in [false, true]:
			spray.append(_make_spray(side, mist))
			add_child(spray[-1])
	_find_sea.call_deferred()


func _find_sea() -> void:
	sea = get_tree().root.find_child("OceanSurface", true, false)
	if sea != null:
		_set_maps(sea.material_override)
	var atmosphere: Node = get_tree().root.find_child("AtmosphereController", true, false)
	if atmosphere != null:
		atmosphere.blend_changed.connect(_use_night)
		_use_night(atmosphere.night_blend)
	var state := get_node("/root/GameState")
	state.settings_changed.connect(_use_motion)
	_use_motion()


func _set_maps(material: ShaderMaterial) -> void:
	material.set_shader_parameter("wash_near", NEAR)
	material.set_shader_parameter("wash_far", FAR)
	material.set_shader_parameter("wash_foam", FOAM)


func _use_night(t: float) -> void:
	_sheet_mat.set_shader_parameter("night_mix", t)
	for i in spray.size():
		# The sun is to starboard, ahead. The port side is in the ship's shade.
		var day := Color(2.0, 2.05, 2.1, 0.55) if i < 2 else Color(0.85, 0.95, 1.05, 0.45)
		var material: StandardMaterial3D = spray[i].draw_pass_1.surface_get_material(0)
		if i % 2 == 1:
			day.a *= 0.045
		material.albedo_color = day.lerp(Color(0.010, 0.012, 0.015, 0.05), t)
		spray[i].amount_ratio = lerpf(1.0, 0.25, t)


func _use_motion(_ignored: Variant = null) -> void:
	for cloud in spray:
		cloud.speed_scale = 0.35 if get_node("/root/GameState").is_reduced_motion() else 1.0


func _sheet_mesh() -> ArrayMesh:
	const ROWS := 160
	const ACROSS := 14
	var points: PackedVector3Array = []
	var uvs: PackedVector2Array = []
	var order: PackedInt32Array = []
	for side: float in [1.0, -1.0]:
		var first := points.size()
		for row in ROWS + 1:
			var aft := SHEET * row / ROWS
			var i := mini(int(aft / 2.0), PLATING.size() - 2)
			var x := lerpf(PLATING[i], PLATING[i + 1], aft / 2.0 - i)
			for step in ACROSS + 1:
				points.append(Vector3(side * x, 0.0, STEM + aft))
				uvs.append(Vector2(aft, float(step) / ACROSS))
		for row in ROWS:
			for step in ACROSS:
				var a := first + row * (ACROSS + 1) + step
				var b := a + ACROSS + 1
				order.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A little mist and a few drops thrown off the crest, falling back within two seconds.
func _make_spray(side: float, mist: bool) -> GPUParticles3D:
	var cloud := GPUParticles3D.new()
	cloud.name = ("Mist" if mist else "Drops") + ("Starboard" if side > 0.0 else "Port")
	cloud.position = Vector3(side * 4.4, 1.7, -126.0)
	cloud.amount = 64 if mist else 300
	cloud.lifetime = 1.5
	cloud.randomness = 0.6
	cloud.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 9, 24))
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var moves := ParticleProcessMaterial.new()
	moves.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	moves.emission_box_extents = Vector3(1.0, 0.3, 4.5)
	moves.direction = Vector3(side * 0.55, 0.75, 0.75)
	moves.spread = 24.0
	moves.initial_velocity_min = 2.0
	moves.initial_velocity_max = 5.2
	moves.gravity = Vector3(0, -5.5, 1.5)
	moves.scale_min = 1.2 if mist else 0.03
	moves.scale_max = 2.8 if mist else 0.13
	var sizes := Curve.new()
	sizes.add_point(Vector2(0.0, 0.35))
	sizes.add_point(Vector2(1.0, 1.0))
	var grows := CurveTexture.new()
	grows.curve = sizes
	moves.scale_curve = grows
	var fades := GradientTexture1D.new()
	fades.gradient = Gradient.new()
	fades.gradient.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fades.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	moves.color_ramp = fades
	cloud.process_material = moves
	var soft := GradientTexture2D.new()
	soft.width = 64
	soft.height = 64
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = soft
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	quad.material = material
	cloud.draw_pass_1 = quad
	return cloud
