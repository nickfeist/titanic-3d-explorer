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

	var sh := load("res://assets/materials/ocean_shader.gdshader") as Shader
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = sh
	_shader_mat.set_shader_parameter("wake_enabled", 1.0 if wake_enabled else 0.0)
	material_override = _shader_mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_night_mix(value: float) -> void:
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("night_mix", clampf(value, 0.0, 1.0))
