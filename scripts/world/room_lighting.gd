class_name RoomLighting
extends Node

## Lighting description for one enclosed room, placed as a "RoomLighting" child
## of the room root. AtmosphereController drives it with the day/night blend.
## In a room with several spaces, each "room_space" node has its own instead,
## and it lights only that space.
##
## Lights that change with time of day carry `day_energy` and `night_energy`
## metadata. Lights without them keep their authored energy.

const SKY_COLOR := Color(0.88, 0.95, 1.0)
const LAMP_COLOR := Color(1.0, 0.75, 0.46)
const SPACE_GROUP := &"room_space"
## Matches day_light and day_gain in room_surface.gdshaderinc.
const PRIMARY_DEFAULT := Color(0.93, 0.97, 1.0)
const PRIMARY_GAIN := 1.2
## Only this many fire lights waver at once: those nearest the camera.
const LIVELY_FIRES := 2
const WEAR := preload("res://assets/textures/finish_roughness.png")

@export var probe_centers := PackedVector3Array()
@export var probe_sizes := PackedVector3Array()
@export var ambient_day: float = 0.38
@export var ambient_night: float = 0.71
## Exposure once the eyes have settled. ShipLook reads it.
@export var exposure: float = 1.0
## Let the exterior sun shine in through window openings. The room then needs
## "Blocker" geometry outside its walls to stop it everywhere else.
@export var live_sun: bool = false
@export var sun_day: float = 2.65
## Baked light for "Room_" materials, from tools/blender/interior_light.py.
@export var transfer: Texture2D
## Glowing materials by name, as Vector2(day energy, night energy).
@export var glow: Dictionary = {}
## Reflect the room itself, from its probes, instead of the sky. Off by default,
## because it changes every polished finish: compare captures by day and night first.
@export var local_reflections: bool = false
## Strength of each probe's reflection, in the order of probe_centers. Lower it where polished
## metal faces only bright paint, and would mirror it as a flat, pale disc.
@export var probe_intensities := PackedFloat32Array()
## Polished finishes by name, as Vector2(roughness, wear): "Tile" is Room_Tile and RoomV_Tile.
## Wear from 0 to 1 breaks the reflection in patches, as feet and cloths do.
@export var polish: Dictionary = {}

@export_group("Rooms without daylight")
## From 0 to 1, hold this day/night blend whatever the time, keep the lamps at
## full strength and shut out the sky's ambient light and reflections. -1 follows day and night.
@export_range(-1.0, 1.0) var fixed_blend: float = -1.0
## Colour of the light baked in the map's red channel, and of "Fire" glows.
@export var primary_color := PRIMARY_DEFAULT
## How far the red channel, "Fire" glows and nearby fire lights rise and fall, as
## a share of their strength. Lights with `fire_energy` metadata are fire lights.
@export_range(0.0, 0.12) var flicker: float = 0.0

var shells: Array[ShaderMaterial] = []
var fire_strength := 1.0
## The room's RoomAir, if it has one. Naming the class here would load it before the autoloads.
var air: Node3D
var _glowing: Array = []
var _lights: Array[Light3D] = []
var _fires: Array[Light3D] = []
var _liveliness := PackedFloat32Array()
var _blend := 0.0
var _clock := 0.0


## The separately built spaces of a room, in tree order. A room without any is
## one space.
static func spaces_in(room: Node3D) -> Array[Node3D]:
	var spaces: Array[Node3D] = []
	if not room.is_in_group(SPACE_GROUP):
		for node: Node3D in room.find_children("*", "Node3D", true, false):
			if node.is_in_group(SPACE_GROUP):
				spaces.append(node)
	if spaces.is_empty():
		spaces.append(room)
	return spaces


func _ready() -> void:
	set_process(flicker > 0.0)


func _process(delta: float) -> void:
	_clock += delta
	var still: bool = get_node("/root/GameState").is_reduced_motion()
	set_fire(1.0 if still else fire_level(_clock, flicker), delta)


## Firelight at a moment, around an average of 1. Three slow waves that never
## repeat together: the fastest takes 0.9 seconds, so it cannot flash.
static func fire_level(seconds: float, amount: float) -> float:
	return 1.0 + amount * (0.5 * sin(seconds * TAU * 0.29) + 0.3 * sin(seconds * TAU * 0.67 + 1.3)
			+ 0.2 * sin(seconds * TAU * 1.1 + 4.0))


func set_fire(strength: float, delta: float) -> void:
	fire_strength = strength
	if air:
		air.set_fire(strength)
	for shell in shells:
		if shell.has_meta("room_surface"):
			shell.set_shader_parameter("day_gain", PRIMARY_GAIN * strength)
	for entry in _glowing:
		if entry[3]:
			entry[0].emission_energy_multiplier = lerpf(entry[1].x, entry[1].y, _blend) * strength
	var camera := get_viewport().get_camera_3d()
	var order := range(_fires.size())
	if camera:
		var eye := camera.global_position
		order.sort_custom(func(a: int, b: int) -> bool:
			return _fires[a].global_position.distance_squared_to(eye) < _fires[b].global_position.distance_squared_to(eye))
	for rank in order.size():
		var i: int = order[rank]
		# Ease in and out, so that passing a furnace causes no jump.
		_liveliness[i] = move_toward(_liveliness[i], 1.0 if rank < LIVELY_FIRES else 0.0, delta)
		_fires[i].light_energy = float(_fires[i].get_meta("fire_energy")) * lerpf(1.0, strength, _liveliness[i])


func collect() -> void:
	var room := get_parent()
	shells.clear()
	_glowing.clear()
	_lights.clear()
	_fires.clear()
	for node in room.find_children("*", "Light3D", true, false):
		if node.has_meta("day_energy") and node.has_meta("night_energy"):
			_lights.append(node)
		elif flicker > 0.0 and node.has_meta("fire_energy"):
			_fires.append(node)
	_liveliness.resize(_fires.size())
	_liveliness.fill(0.0)
	var seen := {}
	for mi: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat == null:
				continue
			var key := mat.resource_name.get_slice(".", 0)
			if glow.has(key) and mat is StandardMaterial3D:
				# One private copy per finish, so rooms never alter imported resources.
				if not seen.has(mat):
					var own := mat.duplicate() as StandardMaterial3D
					own.emission_enabled = true
					own.metallic_specular = 0.0
					own.disable_ambient_light = own.disable_ambient_light or fixed_blend >= 0.0
					seen[mat] = own
					_glowing.append([own, glow[key], key.begins_with("Lamp"), key.begins_with("Fire")])
				mi.set_surface_override_material(i, seen[mat])
			elif mat is ShaderMaterial and mat.shader != null and not shells.has(mat):
				if mat.get_shader_parameter("transfer") != null or mat.has_meta("room_surface"):
					if mat.has_meta("room_surface"):
						mat.set_shader_parameter("transfer", transfer)
						if primary_color != PRIMARY_DEFAULT:
							mat.set_shader_parameter("day_light", Vector3(primary_color.r, primary_color.g, primary_color.b))
						if fixed_blend >= 0.0:
							mat.set_shader_parameter("day_lamp_share", 1.0)
						var finish: String = mat.resource_name.get_slice("_", 1).get_slice(".", 0)
						if polish.has(finish):
							mat.set_shader_parameter("roughness", polish[finish].x)
							mat.set_shader_parameter("wear", polish[finish].y)
							mat.set_shader_parameter("wear_map", WEAR)
					shells.append(mat)
			elif fixed_blend >= 0.0 and mat is BaseMaterial3D and not mat.disable_ambient_light:
				# Baked finishes replace the sky's ambient light, but plain materials
				# take it at any ambient energy, and it is blue by day.
				if mat.resource_path.is_empty():
					mat.disable_ambient_light = true # Made at run time, like a door plaque.
				else:
					if not seen.has(mat):
						seen[mat] = mat.duplicate()
						seen[mat].disable_ambient_light = true
					mi.set_surface_override_material(i, seen[mat])
	air = room.get_node_or_null("RoomAir") as Node3D
	if air:
		air.dress(self)


func apply(t: float) -> void:
	_blend = t if fixed_blend < 0.0 else fixed_blend
	t = _blend
	if fixed_blend >= 0.0 or local_reflections:
		# Cameras skip a probe whose own layer they do not draw, and the shine on
		# every metal then falls back to the sky. Probes are added after collect().
		var probes := get_parent().get_children().filter(func(node: Node) -> bool: return node is ReflectionProbe)
		for i in probes.size():
			probes[i].layers = probes[i].reflection_mask
			if i < probe_intensities.size():
				probes[i].intensity = probe_intensities[i]
	for light in _lights:
		light.light_energy = lerpf(light.get_meta("day_energy"), light.get_meta("night_energy"), t)
		light.visible = light.light_energy > 0.001
	for shell in shells:
		shell.set_shader_parameter("night_mix", t)
	for entry in _glowing:
		entry[0].emission_energy_multiplier = lerpf(entry[1].x, entry[1].y, t)
		entry[0].emission = LAMP_COLOR if entry[2] else SKY_COLOR.lerp(LAMP_COLOR, t)
		if entry[3]:
			entry[0].emission = primary_color
			entry[0].emission_energy_multiplier *= fire_strength
	if air:
		air.apply(t)


func ambient(t: float) -> float:
	return lerpf(ambient_day, ambient_night, t if fixed_blend < 0.0 else fixed_blend)
