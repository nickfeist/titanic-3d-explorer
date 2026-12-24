class_name PeopleLight
extends RefCounted

## Gives people the lamplight that is baked into a room, from the grids written by
## tools/blender/people/build_light_grids.py. RoomLighting then drives the material's
## day/night blend and firelight together with the room's own surfaces.

const FOLDER := "res://assets/models/people/light/"
const SHADER := preload("res://assets/models/people/person.gdshader")
const MODELS := "res://assets/models/people/"
const CLOSE := MODELS + "close/"
## Metres that a skirt's hem sways on deck.
const HEM := 0.022
## The men were made with heavy lids, which look half asleep from close by.
const LID_LIFT := 0.13
const SHARED := ["night_mix", "day_light", "lamp_light", "day_gain", "lamp_gain", "day_lamp_share"]
## Kept on the room's lighting node, so that it goes when the room does.
const KEPT := &"people_materials"

static var _grids: Dictionary = {}
static var _deck: Dictionary = {} # WeakRefs, so that nothing outlives the people


## The nearest RoomLighting that lights this node, or null out on deck.
static func lighting_for(node: Node) -> RoomLighting:
	var at := node.get_parent()
	while at:
		for child in at.get_children():
			if child is RoomLighting:
				return child
		at = at.get_parent()
	return null


## One material for each kind of figure in each room. `figure` names the texture files.
static func material(figure: String, lighting: RoomLighting) -> ShaderMaterial:
	var kept: Dictionary = _deck
	if lighting:
		if not lighting.has_meta(KEPT):
			lighting.set_meta(KEPT, {})
		kept = lighting.get_meta(KEPT)
	var known: Variant = kept.get(figure)
	if known is WeakRef:
		known = known.get_ref()
	if known:
		return known
	var mat := ShaderMaterial.new()
	mat.resource_name = "Person_" + figure
	mat.shader = SHADER
	mat.set_shader_parameter("color", load(MODELS + figure + "_color.webp"))
	mat.set_shader_parameter("relief", load(MODELS + figure + "_relief.webp"))
	_close_up(mat, figure, lighting == null)
	if lighting:
		_light(mat, lighting)
	if lighting:
		kept[figure] = mat
	else:
		kept[figure] = weakref(mat)
	return mat


## What the shader needs to know to draw this figure's face and cloth from close by.
static func _close_up(mat: ShaderMaterial, figure: String, outside: bool) -> void:
	var about := PersonFace.about(figure)
	if about.is_empty():
		return
	mat.set_shader_parameter("close_map", load(CLOSE + figure + ".png"))
	mat.set_shader_parameter("fine_skin", load(CLOSE + "fine_skin.png"))
	mat.set_shader_parameter("fine_cloth", load(CLOSE + "fine_cloth.png"))
	mat.set_shader_parameter("eye_at", _vector(about["eyes"][1]))
	mat.set_shader_parameter("eye_radius", about["radius"])
	mat.set_shader_parameter("lid_upper", _vector(about["upper"]))
	mat.set_shader_parameter("lid_lower", _vector(about["lower"]))
	mat.set_shader_parameter("lid_lift", clampf(0.17 - float(about["upper"][0]), 0.0, LID_LIFT))
	mat.set_shader_parameter("mouth_at", _vector(about["mouth"]))
	mat.set_shader_parameter("mouth_wide", about["mouth_wide"])
	mat.set_shader_parameter("nose_at", _vector(about["nose"]))
	mat.set_shader_parameter("hair_pole", _vector(about["hair_pole"]).normalized())
	for part: Array in [["iris_color", "iris"], ["lid_color", "skin"], ["hair_color", "hair"]]:
		var c: Array = about[part[1]]
		mat.set_shader_parameter(part[0], Color(c[0], c[1], c[2]))
	mat.set_meta(&"hem", HEM if outside and about["skirt"] else 0.0)
	tune(mat)


## Fine work goes at the LOW quality, and wind in skirts with reduced motion too.
static func tune(mat: ShaderMaterial) -> void:
	var on: bool = GraphicsQuality.level > GraphicsQuality.LOW
	mat.set_shader_parameter("fine", 1.0 if on else 0.0)
	mat.set_shader_parameter("wind", float(mat.get_meta(&"hem", 0.0)) if on and not GameState.is_reduced_motion() else 0.0)


static func _vector(from: Array) -> Vector3:
	return Vector3(from[0], from[1], from[2])


static func has_grid(space_id: String) -> bool:
	return _table().has(space_id)


static func space_id(lighting: RoomLighting) -> String:
	return lighting.transfer.resource_path.get_file().trim_suffix("_light.png") if lighting.transfer else ""


static func _table() -> Dictionary:
	if _grids.is_empty():
		_grids = (load(FOLDER + "grids.json") as JSON).data # As a resource, so that exports include it
	return _grids


static func _light(mat: ShaderMaterial, lighting: RoomLighting) -> void:
	var id := space_id(lighting)
	if not has_grid(id):
		return # A room with live lamps lights people like anything else.
	var info: Dictionary = _table()[id]
	var cells := Vector3i(int(info["cells"][0]), int(info["cells"][1]), int(info["cells"][2]))
	var picture: Image = (load(FOLDER + id + ".png") as Texture2D).get_image()
	if picture == null:
		return # No renderer, as in the headless tests
	picture.convert(Image.FORMAT_RGBA8)
	for part in 2:
		var layers: Array[Image] = []
		for y in cells.y:
			layers.append(picture.get_region(Rect2i(part * cells.x, y * cells.z, cells.x, cells.z)))
		var grid := ImageTexture3D.new()
		grid.create(Image.FORMAT_RGBA8, cells.x, cells.z, cells.y, false, layers)
		mat.set_shader_parameter("grid_day" if part == 0 else "grid_lamp", grid)
	var low := Vector3(info["low"][0], info["low"][1], info["low"][2])
	var high := Vector3(info["high"][0], info["high"][1], info["high"][2])
	mat.set_shader_parameter("grid_low", low)
	mat.set_shader_parameter("grid_size", high - low)
	mat.set_shader_parameter("grid_scale", info["scale"])
	mat.set_shader_parameter("room_from_world", (lighting.get_parent() as Node3D).global_transform.affine_inverse())
	mat.set_shader_parameter("baked", true)
	# RoomLighting.collect() finds this mark. A person who arrives after that joins here.
	mat.set_meta("room_surface", true)
	if not lighting.shells.is_empty():
		var model: ShaderMaterial = null
		for shell in lighting.shells:
			if shell.has_meta("room_surface"):
				model = shell
				break
		if model:
			for key: String in SHARED:
				var value: Variant = model.get_shader_parameter(key)
				if value != null:
					mat.set_shader_parameter(key, value)
		lighting.shells.append(mat)
