class_name FunnelSmoke
extends Node3D

## Smoke of the three working funnels. A compute shader marches through it at low resolution
## (funnel_smoke.glsl), and one sheet over the picture shows the result at the right depth.
## Without a RenderingDevice there is no smoke, and `ready_to_draw` stays false.

const Effect := preload("res://scripts/world/air/funnel_smoke_effect.gd")
## Middle of each rim. The fourth funnel is a ventilator, and never smokes.
const WORKING: Array[Vector3] = [Vector3(0, 43.1, -58.46), Vector3(0, 42.8, -23.72), Vector3(0, 42.8, 11.94)]
## m/s aft: the ship's own way with a light wind from ahead, in the measure of the sea's 4.6.
const SPEED := 7.0
## For each GraphicsQuality level: size of the map and the most steps along a ray.
const LEVELS: Array[Dictionary] = [
	{"size": Vector2i(384, 216), "steps": 24},
	{"size": Vector2i(512, 288), "steps": 32},
	{"size": Vector2i(640, 360), "steps": 44},
	{"size": Vector2i(960, 540), "steps": 64},
]
const CALM_SPEED := 0.2 ## With reduced motion it nearly stands, as the clouds do.
const SMOKE := Color(0.172, 0.152, 0.134) ## Linear. Brown-grey.

var sheet := MeshInstance3D.new()
var ready_to_draw := false
var clock := 400.0
var effect: CompositorEffect
var _look := ShaderMaterial.new()
var _world: WorldEnvironment


func _ready() -> void:
	name = "FunnelSmoke"
	_look.shader = preload("res://assets/materials/funnel_smoke.gdshader")
	_look.render_priority = -50 # Before the stars, behind glass and spray.
	sheet.name = "Smoke"
	sheet.mesh = QuadMesh.new()
	sheet.material_override = _look
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3(-62, 38, -66), Vector3(124, 86, 1166))
	sheet.visible = false
	add_child(sheet)
	_start.call_deferred()


func _start() -> void:
	var atmosphere: Node = get_tree().root.find_child("AtmosphereController", true, false)
	_world = get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	var device := RenderingServer.get_rendering_device()
	if device == null or _world == null or atmosphere == null:
		return
	effect = Effect.new()
	effect.setup(device)
	effect.rims = WORKING
	effect.speed = SPEED
	effect.to_sun = atmosphere.day_sky.to_sun
	_use_level(GraphicsQuality.level)
	if not effect.is_ready():
		return
	_look.set_shader_parameter("smoke_map", effect.map)
	var compositor := _world.compositor if _world.compositor else Compositor.new()
	compositor.compositor_effects = compositor.compositor_effects + ([effect] as Array[CompositorEffect])
	_world.compositor = compositor
	ready_to_draw = true
	sheet.visible = true
	GraphicsQuality.level_changed.connect(_use_level)
	atmosphere.blend_changed.connect(_use_night)
	_use_night(atmosphere.night_blend)
	_process(0.0)


func _use_level(level: int) -> void:
	effect.steps = LEVELS[level]["steps"]
	effect.resize(LEVELS[level]["size"])
	_look.set_shader_parameter("smoke_map", effect.map)


func _use_night(t: float) -> void:
	effect.night = t
	var sun := Color("ffe0b8").srgb_to_linear() * 2.65
	var day := Vector3(sun.r, sun.g, sun.b)
	var smoke := Vector3(SMOKE.r, SMOKE.g, SMOKE.b)
	_look.set_shader_parameter("sunlight", (smoke * day).lerp(Vector3(0.030, 0.013, 0.005), t))
	_look.set_shader_parameter("skylight", smoke * Vector3(0.62, 0.74, 0.92).lerp(Vector3(0.0045, 0.0052, 0.0062), t))


func _process(delta: float) -> void:
	if not ready_to_draw:
		return
	effect.enabled = is_visible_in_tree()
	clock += minf(delta, 0.1) * (CALM_SPEED if GameState.is_reduced_motion() else 1.0)
	effect.clock = clock
	effect.drift = fmod(clock * SPEED, 96.0)


func _exit_tree() -> void:
	if not ready_to_draw:
		return
	ready_to_draw = false
	if is_instance_valid(_world) and _world.compositor:
		var others := _world.compositor.compositor_effects
		others.erase(effect)
		_world.compositor.compositor_effects = others
	effect.release()
