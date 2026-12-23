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

@export var probe_centers: PackedVector3Array = []
@export var probe_sizes: PackedVector3Array = []
@export var ambient_day: float = 0.38
@export var ambient_night: float = 0.71
## Let the exterior sun shine in through window openings. The room then needs
## "Blocker" geometry outside its walls to stop it everywhere else.
@export var live_sun: bool = false
@export var sun_day: float = 2.65
## Baked light for "Room_" materials, from tools/blender/interior_light.py.
@export var transfer: Texture2D
## Glowing materials by name, as Vector2(day energy, night energy).
@export var glow: Dictionary = {}

var shells: Array[ShaderMaterial] = []
var _glowing: Array = []
var _lights: Array[Light3D] = []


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


func collect() -> void:
	var room := get_parent()
	shells.clear()
	_glowing.clear()
	_lights.clear()
	for node in room.find_children("*", "Light3D", true, false):
		if node.has_meta("day_energy") and node.has_meta("night_energy"):
			_lights.append(node)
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
					seen[mat] = own
					_glowing.append([own, glow[key], key.begins_with("Lamp")])
				mi.set_surface_override_material(i, seen[mat])
			elif mat is ShaderMaterial and mat.shader != null and not shells.has(mat):
				if mat.get_shader_parameter("transfer") != null or mat.has_meta("room_surface"):
					if mat.has_meta("room_surface"):
						mat.set_shader_parameter("transfer", transfer)
					shells.append(mat)


func apply(t: float) -> void:
	for light in _lights:
		light.light_energy = lerpf(light.get_meta("day_energy"), light.get_meta("night_energy"), t)
		light.visible = light.light_energy > 0.001
	for shell in shells:
		shell.set_shader_parameter("night_mix", t)
	for entry in _glowing:
		entry[0].emission_energy_multiplier = lerpf(entry[1].x, entry[1].y, t)
		entry[0].emission = LAMP_COLOR if entry[2] else SKY_COLOR.lerp(LAMP_COLOR, t)


func ambient(t: float) -> float:
	return lerpf(ambient_day, ambient_night, t)
