class_name PoolWater
extends MeshInstance3D

## The water in the swimming bath. It moves by itself, and rests while the visitor has
## reduced motion on. The waves are far smaller than those the sea made in it: Milestone 4
## keeps rooms level, so the water stays level with them.

const LOOK := preload("res://assets/materials/pool_water.gdshader")

@export var size := Vector2(4.27, 9.144)

var clock := 20.0
var _look: ShaderMaterial


func _ready() -> void:
	var sheet := PlaneMesh.new()
	sheet.size = size
	mesh = sheet
	_look = ShaderMaterial.new()
	_look.resource_name = "Pool_Water"
	_look.shader = LOOK
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	GameState.settings_changed.connect(_use_settings)
	visibility_changed.connect(_use_settings)
	_look.set_shader_parameter("clock", clock)
	_use_settings()


func _use_settings() -> void:
	set_process(is_visible_in_tree() and not GameState.is_reduced_motion())


func _process(delta: float) -> void:
	clock = fmod(clock + delta, 3600.0)
	_look.set_shader_parameter("clock", clock)
