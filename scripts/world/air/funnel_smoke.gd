class_name FunnelSmoke
extends Node3D

## Smoke of the three working funnels. A compute shader marches through it at low resolution
## (funnel_smoke.glsl), and one sheet over the picture shows the result at the right depth.
## Without a RenderingDevice there is no smoke, and `ready_to_draw` stays false.

const March := preload("res://scripts/world/air/smoke_march.gd")
## Middle of each rim. The fourth funnel is a ventilator, and never smokes.
const WORKING: Array[Vector3] = [Vector3(0, 43.1, -58.46), Vector3(0, 42.8, -23.72), Vector3(0, 42.8, 11.94)]
## m/s aft: the ship's own way with a light wind from ahead, in the measure of the sea's 4.6.
const SPEED := 7.0
## For each GraphicsQuality level: size of the map, in whole tiles of 8, and the most steps along a ray.
const LEVELS: Array[Dictionary] = [
	{"size": Vector2i(384, 216), "steps": 24},
	{"size": Vector2i(448, 256), "steps": 32},
	{"size": Vector2i(512, 288), "steps": 40},
	{"size": Vector2i(768, 432), "steps": 64},
]
const CALM_SPEED := 0.2 ## With reduced motion it nearly stands, as the clouds do.
const SMOKE := Color(0.142, 0.133, 0.125) ## Linear. Brown-grey.

var sheet := MeshInstance3D.new()
var ready_to_draw := false
var clock := 400.0
var effect: March
var _look := ShaderMaterial.new()


func _ready() -> void:
	name = "FunnelSmoke"
	_look.shader = preload("res://assets/materials/funnel_smoke.gdshader")
	_look.render_priority = -50 # After the stars and the far haze,
	# behind glass and spray.
	sheet.name = "Smoke"
	sheet.material_override = _look
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3(-62, 38, -66), Vector3(124, 86, 1166))
	sheet.visible = false
	add_child(sheet)
	_start.call_deferred()


func _start() -> void:
	var atmosphere: Node = get_tree().root.find_child("AtmosphereController", true, false)
	var device := RenderingServer.get_rendering_device()
	if device == null or atmosphere == null:
		return
	effect = March.new()
	effect.setup(device)
	effect.rims = WORKING
	effect.speed = SPEED
	# The haze at the horizon is farther than any smoke.
	atmosphere.day_sky.haze.material_override.render_priority = -60
	effect.to_sun = atmosphere.day_sky.to_sun
	_use_level(GraphicsQuality.level)
	if not effect.is_ready():
		return
	ready_to_draw = true
	sheet.visible = true
	RenderingServer.frame_pre_draw.connect(_draw)
	GraphicsQuality.level_changed.connect(_use_level)
	atmosphere.blend_changed.connect(_use_night)
	_use_night(atmosphere.night_blend)
	_process(0.0)


func _use_level(level: int) -> void:
	effect.steps = LEVELS[level]["steps"]
	effect.resize(LEVELS[level]["size"])
	_look.set_shader_parameter("smoke_map", effect.map)
	_look.set_shader_parameter("tile_map", effect.tiles)
	sheet.mesh = _tiles(LEVELS[level]["size"] / 8)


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
	clock += minf(delta, 0.1) * (CALM_SPEED if GameState.is_reduced_motion() else 1.0)
	effect.clock = clock
	effect.drift = fmod(clock * SPEED, 96.0)


## Last of all before the picture, when the camera has moved.
func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and is_visible_in_tree() and camera.cull_mask & 1:
		effect.draw(camera)


## A sheet of separate tiles. Its shader folds away those without smoke, which saves most of
## the cost. VERTEX is a corner in tiles, and UV the middle of its tile.
static func _tiles(count: Vector2i) -> ArrayMesh:
	var corners := PackedVector3Array()
	var middles := PackedVector2Array()
	for y in count.y:
		for x in count.x:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				corners.append(Vector3(x + corner.x, y + corner.y, 0))
				middles.append(Vector2(x + 0.5, y + 0.5))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = middles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _exit_tree() -> void:
	if not ready_to_draw:
		return
	ready_to_draw = false
	RenderingServer.frame_pre_draw.disconnect(_draw)
	effect.release()
