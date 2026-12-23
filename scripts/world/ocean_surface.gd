extends MeshInstance3D

## Animated North Atlantic ocean plane synchronized with Day/Night atmosphere.

@export var plane_size: Vector2 = Vector2(2400.0, 2400.0)
@export var subdivisions: int = 96
@export var wake_enabled: bool = true

var _shader_mat: ShaderMaterial


func _ready() -> void:
	var pm := PlaneMesh.new()
	pm.size = plane_size
	pm.subdivide_width = subdivisions
	pm.subdivide_depth = subdivisions
	mesh = pm
	# The shader extends the outer ring to a camera-centred 2.25 km horizon.
	custom_aabb = AABB(Vector3(-3000, -1, -3000), Vector3(6000, 2, 6000))

	var sh := load("res://assets/materials/ocean_shader.gdshader") as Shader
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = sh
	_shader_mat.set_shader_parameter("wake_enabled", wake_enabled)
	_shader_mat.set_shader_parameter("sea", preload("res://assets/textures/sea.png"))
	material_override = _shader_mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_night_mix(value: float) -> void:
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("night_mix", clampf(value, 0.0, 1.0))
