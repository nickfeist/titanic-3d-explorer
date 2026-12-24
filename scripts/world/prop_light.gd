class_name PropLight
extends RefCounted

## Gives loose props the light that is baked into a room, from the grids written by
## tools/blender/life_light.py. RoomLighting then drives the day/night blend and firelight
## together with the room's own surfaces. MaterialEnhancer calls this for "Prop_" finishes.

const FOLDER := "res://assets/models/props/life/light/"
const Table := preload("res://assets/models/props/life/light/grids.gd")
const SHARED := ["night_mix", "day_light", "lamp_light", "day_gain", "lamp_gain", "day_lamp_share"]


## The nearest RoomLighting that lights this node, or null out on deck.
static func lighting_for(node: Node) -> RoomLighting:
	var at := node
	while at != null:
		for child in at.get_children():
			if child is RoomLighting:
				return child
		at = at.get_parent()
	return null


static func space_id(lighting: RoomLighting) -> String:
	return lighting.transfer.resource_path.get_file().trim_suffix("_light.png") if lighting != null and lighting.transfer != null else ""


## The grids' texture files for a space. Empty where every lamp is live.
static func textures(lighting: RoomLighting) -> Array[String]:
	var id := space_id(lighting)
	var paths: Array[String] = []
	if Table.GRIDS.has(id):
		paths.assign([FOLDER + id + "_day.png", FOLDER + id + "_lamp.png"])
	return paths


static func light(mat: ShaderMaterial, lighting: RoomLighting) -> void:
	var grids := textures(lighting)
	if grids.is_empty():
		return # The Marconi Room has live lamps, which light props like anything else.
	var bounds: Dictionary = Table.GRIDS[space_id(lighting)]
	var low := Vector3(bounds["low"][0], bounds["low"][1], bounds["low"][2])
	var high := Vector3(bounds["high"][0], bounds["high"][1], bounds["high"][2])
	mat.set_shader_parameter("grid_day", load(grids[0]))
	mat.set_shader_parameter("grid_lamp", load(grids[1]))
	mat.set_shader_parameter("grid_low", low)
	mat.set_shader_parameter("grid_size", high - low)
	mat.set_shader_parameter("grid_scale", Table.SCALE)
	mat.set_shader_parameter("room_from_world", _placing(lighting.get_parent()).affine_inverse())
	mat.set_shader_parameter("baked", true)
	# RoomLighting.collect() finds this mark. A prop that arrives after that joins here.
	mat.set_meta("room_surface", true)
	for shell in lighting.shells:
		if shell.has_meta("room_surface"):
			for key: String in SHARED:
				var value: Variant = shell.get_shader_parameter(key)
				if value != null:
					mat.set_shader_parameter(key, value)
			break
	if not lighting.shells.is_empty():
		lighting.shells.append(mat)


## The space's place in the world, also before it joins the tree.
static func _placing(space: Node) -> Transform3D:
	var place := Transform3D.IDENTITY
	var at := space
	while at is Node3D:
		place = (at as Node3D).transform * place
		at = at.get_parent()
	return place
