extends Node3D

## F02 sample sheet: every shared part and finish, lit as InteriorManager and
## AtmosphereController light a real room. Not part of the game.
## Look at it with: godot res://tests/fixtures/f02_sample_sheet.tscn (N switches day and night)

@onready var lighting: RoomLighting = $RoomLighting
@onready var sun: DirectionalLight3D = $Sun
@onready var probe: ReflectionProbe = $Probe
var env := Environment.new()
var night := false


func _ready() -> void:
	MaterialEnhancer.enhance_interior_or_prop($Mesh)
	lighting.collect()
	# The values AtmosphereController uses.
	var sky := Sky.new()
	sky.sky_material = ShaderMaterial.new()
	sky.sky_material.shader = preload("res://assets/materials/atlantic_sky.gdshader")
	sky.sky_material.set_shader_parameter("panorama", preload("res://assets/textures/kloofendal_38d_partly_cloudy_puresky_4k.hdr"))
	sky.sky_material.set_shader_parameter("sun_azimuth", deg_to_rad(47.0))
	sky.sky_material.set_shader_parameter("sun_elevation", deg_to_rad(24.0))
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.88
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 2.45
	env.ssao_power = 1.85
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.15
	$WorldEnvironment.environment = env
	set_night(false)


func set_night(value: bool) -> void:
	night = value
	var t := 1.0 if night else 0.0
	lighting.apply(t)
	env.ambient_light_energy = lighting.ambient(t)
	env.ambient_light_color = Color("a2bbd0").lerp(Color("405c86"), t)
	env.adjustment_contrast = lerpf(1.075, 1.016, t)
	env.glow_intensity = lerpf(0.4, 0.92, t)
	env.sky.sky_material.set_shader_parameter("night_mix", t)
	sun.light_energy = lerpf(lighting.sun_day, 0.0, t)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and event.keycode == KEY_N:
		set_night(not night)
