class_name NightStars
extends MeshInstance3D

## The stars and Mars as they stood over the ship at 10:20 pm on 14 April 1912, each a point of
## light. tools/sky/build_night_sky.py makes the list from the Yale Bright Star Catalogue.

const LIST := preload("res://assets/textures/sky/stars.png")
const MILKY_WAY := preload("res://assets/textures/sky/stars_milky_way.png")
const SEA := preload("res://assets/textures/sky/stars_sea.hdr")

## Ship directions, brightest first, and what the eye sees of each after the air.
var directions: PackedVector3Array = []
var magnitudes: PackedFloat32Array = []
var planets: PackedInt32Array = []  ## places in the list
var look := ShaderMaterial.new()


func setup(sky_material: ShaderMaterial) -> void:
	sky_material.set_shader_parameter("milky_way", MILKY_WAY)
	look.shader = preload("res://scripts/world/sky/night_stars.gdshader")
	look.render_priority = -100  # Behind smoke and window glass.
	material_override = look
	layers = 3  # The rooms' windows look out on the same sky.
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-9000, -400, -9000), Vector3(18000, 9000, 18000))
	mesh = _build()
	GameState.settings_changed.connect(_use_settings)
	_use_settings()


func _use_settings() -> void:
	look.set_shader_parameter("twinkle", 0.0 if GameState.is_reduced_motion() else 1.0)


## 1 at night, 0 by day.
func set_night(amount: float) -> void:
	visible = amount > 0.0
	look.set_shader_parameter("amount", amount * amount)


## Gives a sea the stars to mirror.
static func mirror_in(sea: Node) -> void:
	if sea is GeometryInstance3D and sea.material_override is ShaderMaterial:
		sea.material_override.set_shader_parameter("star_streaks", SEA)


## The colour of a star by its colour index, brightest channel 1.
static func tint(index: float) -> Color:
	var most := maxf(1.0, 1.06 - 0.40 * index)
	return Color(1.0 / most, clampf((0.95 - 0.15 * index) / most, 0.05, 1.0), clampf((1.06 - 0.40 * index) / most, 0.05, 1.0))


func _build() -> ArrayMesh:
	var picture := LIST.get_image()
	if picture.is_compressed():
		picture.decompress()
	picture.convert(Image.FORMAT_RGB8)
	var data := picture.get_data()
	var points: PackedVector3Array = []
	var corners: PackedVector2Array = []
	var facts: PackedVector2Array = []
	var colors: PackedColorArray = []
	var order: PackedInt32Array = []
	for i in data.size() / 9:
		var at := i * 9
		if data[at + 6] == 255:
			break
		var bearing := (data[at] << 16 | data[at + 1] << 8 | data[at + 2]) / 16777215.0 * TAU
		var height := (data[at + 3] << 16 | data[at + 4] << 8 | data[at + 5]) / 16777215.0 * PI - PI / 2.0
		var direction := Vector3(sin(bearing) * cos(height), sin(height), -cos(bearing) * cos(height))
		var magnitude := data[at + 6] / 24.0 - 2.0
		if data[at + 8] == 255:
			planets.append(i)
		directions.append(direction)
		magnitudes.append(magnitude)
		var color := tint(data[at + 7] / 80.0 - 0.5)
		var fact := Vector2(pow(10.0, -0.4 * magnitude), -1.0 if data[at + 8] == 255 else fmod(i * 0.61803399, 1.0))
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(direction)
			corners.append(corner)
			facts.append(fact)
			colors.append(color)
		order.append_array([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = facts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
