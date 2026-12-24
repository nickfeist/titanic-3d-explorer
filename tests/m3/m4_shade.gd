extends RefCounted

## The baked light around the ship: shade under cover, and light sent back by teak and paint.

const LOCATION := "bow"
const VIEWS := [
	["00_promenade", Vector3(11.8, 14.80, -8.0), 172, -3],
	["01_promenade_ceiling", Vector3(11.2, 14.80, 22.0), 20, 24],
	{"name": "02_under_boat", "from": Vector3(9.8, 18.5, 34.0), "to": Vector3(12.6, 17.9, 39.0), "fov": 60.0},
	["03_well_corner", Vector3(5.2, 10.3, -86.0), 215, 2],
	["04_docking_bridge", Vector3(2.5, 13.35, 118.0), 190, 8],
	["05_person_shade", Vector3(11.6, 14.79, -3.6), 324, -4],
	["06_person_sun", Vector3(9.4, 17.68, 28.2), 197, 1],
	{"name": "07_boat_deck_above", "from": Vector3(20.0, 34.0, -30.0), "to": Vector3(8.0, 18.0, -52.0), "fov": 55.0},
	{"name": "08_orbit", "orbit": [48.0, 12.0, 205.0]},
]

const Light := preload("res://scripts/world/ship_light.gd")
## The sky's light by day on level ground, as the bake has it.
const DAY_SKY := Vector3(0.168, 0.225, 0.310)

var suite: SceneTree
var main: Node
var maps: Array[Image] = []


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	for path: String in [Light.SKY, Light.SUN, Light.WAY]:
		maps.append(Image.load_from_file(ProjectSettings.globalize_path(path)))
	_check_cover()
	_check_warmth()
	_check_inside()
	_check_wearers()
	_check_night()
	_check_plain()
	await _check_rooms()


## The cells round a point, as [cell, share], the way the shader reads them.
func _cells(place: Vector3, normal: Vector3) -> Array:
	place += normal * Vector3(0.45, 0.31, 0.6)
	var fore := maxf(-place.z - 30.0, 0.0) / 104.53
	var aft := maxf(place.z - 50.0, 0.0) / 84.53
	var y := place.y - 3.962 * fore * fore - 1.77 * aft * aft
	var layer := y / 1.2 if y < 8.4 else (7.0 + (y - 8.4) / 0.3 if y < 21.6 else 51.0 + y - 21.6)
	var at := Vector3((place.x / 29.7 + 0.5) * 66.0, layer, (place.z / 271.8 + 0.5) * 453.0) - Vector3.ONE * 0.5
	var low := at.floor()
	var found := []
	for i in 8:
		var step := Vector3(i & 1, (i >> 1) & 1, i >> 2)
		var share := Vector3.ONE - (at - low - step).abs()
		found.append([Vector3i((low + step).clamp(Vector3.ZERO, Vector3(65, 59, 452))), share.x * share.y * share.z])
	return found


func _pixel(map: int, cell: Vector3i) -> Color:
	return maps[map].get_pixel(cell.x + cell.y % 10 * 66, cell.z + cell.y / 10 * 453)


func _read(map: int, place: Vector3, normal: Vector3) -> Color:
	var sum := Color(0, 0, 0, 0)
	for cell: Array in _cells(place, normal):
		sum += _pixel(map, cell[0]) * cell[1]
	return sum


func _seen(place: Vector3, normal := Vector3.UP) -> float:
	var sky := _read(0, place, normal)
	return clampf(sky.r + (Vector3(sky.g, sky.b, sky.a) * 2.0 - Vector3.ONE).dot(normal), 0.0, 1.0)


func _check_cover() -> void:
	var open := _seen(Vector3(3.2, 13.6, 114.0))
	var covered := {
		"promenade by the wall": [_seen(Vector3(9.6, 14.8, -8.0)), 0.35],
		"beneath a lifeboat": [_seen(Vector3(12.2, 17.72, 42.0)), 0.6],
		"beneath the docking bridge": [_seen(Vector3(2.5, 13.4, 124.0)), 0.7],
	}
	var good := open > 0.85
	for name: String in covered:
		good = good and covered[name][0] < covered[name][1] * open
	var rail := _seen(Vector3(13.2, 14.8, -8.0))
	suite._assert(good and rail > covered["promenade by the wall"][0] * 1.3,
		"Under cover less sky is seen than on the open deck (%.2f), and more by the rail (%.2f): %s" % [open, rail, covered])


func _check_warmth() -> void:
	var place := Vector3(8.6, 16.3, -8.0)
	var sun := _read(1, place, Vector3.RIGHT)
	var bounce := Vector3(sun.r * sun.r, sun.g * sun.g, sun.b * sun.b) * 1.2 * 1.3
	bounce = (Vector3.ONE * bounce.dot(Vector3(0.2126, 0.7152, 0.0722))).lerp(bounce, 0.36) # As the shader tones it down
	var light := DAY_SKY * _seen(place, Vector3.RIGHT) + bounce
	suite._assert(light.x / light.z > 1.3 * DAY_SKY.x / DAY_SKY.z and bounce.x > bounce.z,
		"Light on the promenade wall is warmer than the sky alone: red to blue %.2f, before %.2f" % [light.x / light.z, DAY_SKY.x / DAY_SKY.z])


## Cells inside things are zero throughout. None may have a part in what a person or the deck shows.
func _check_inside() -> void:
	var bad: PackedStringArray = []
	var count := 0
	for person: Node3D in main.ship_root.find_children("*", "Person", true, false):
		var feet := person.global_position
		if feet.y < 8.0 or absf(feet.x) > 14.0:
			continue
		count += 1
		var spots := [[feet, Vector3.UP]]
		for up: float in [0.5, 1.0, 1.6]:
			for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				spots.append([feet + Vector3.UP * up, way])
		for spot: Array in spots:
			for cell: Array in _cells(spot[0], spot[1]):
				if cell[1] > 0.01 and _pixel(0, cell[0]).r == 0.0:
					bad.append("%s %s" % [person.name, spot[0]])
					break
	suite._assert(count >= 10 and bad.is_empty(), "No cell inside a wall or deck lights the %d people on deck %s" % [count, bad.slice(0, 5)])


func _light() -> Node:
	for effect in main.exterior_effects.get_children():
		if effect.get_script() == Light:
			return effect
	return null


func _check_wearers() -> void:
	var light := _light()
	var lit: Array[ShaderMaterial] = light.materials()
	var kinds := {}
	for mat in lit:
		kinds[mat.resource_name.get_slice("_", 0)] = true
	var wrong := {}
	var worn := {}
	for mi: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.layers & 1 or mi.material_override or mi.is_in_group(MaterialEnhancer.OWN_MATERIALS):
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as StandardMaterial3D
			if mat == null or not Light.can_wear(mat):
				continue
			# The node keeps the imported finish, so compare what is drawn with it.
			var drawn: ShaderMaterial = light.worn_for(mat)
			worn[mat] = true
			if drawn == null or drawn not in lit or drawn.get_shader_parameter("albedo") != mat.albedo_color \
					or drawn.get_shader_parameter("texture_albedo") != mat.albedo_texture or drawn.shader in Light.READS_MAP:
				wrong[mat.resource_name] = true
	suite._assert(lit.size() > 60 and worn.size() > 40 and wrong.is_empty() and kinds.has("Person") and kinds.has("deck") and kinds.has("hull"),
		"Paint, decks, people and %d other finishes read the light map, with their own colours and textures: wrong %s" % [worn.size(), wrong.keys()])


func _check_night() -> void:
	var state: Node = suite.root.get_node("GameState")
	var nights := [[], []]
	for night in 2:
		state.set_night(night == 1, false)
		for mat: ShaderMaterial in _light().materials():
			var value: float = mat.get_shader_parameter("ship_light_night")
			if value not in nights[night]:
				nights[night].append(value)
	state.set_night(false, false)
	suite._assert(nights == [[0.0], [1.0]], "The lamps' bounce is off by day and the sun's at night, on every finish %s" % [nights])


func _check_plain() -> void:
	var src := StandardMaterial3D.new()
	src.resource_name = "sample"
	src.albedo_color = Color(0.3, 0.5, 0.7)
	src.roughness = 0.3
	src.metallic = 0.6
	var worn := Light.wear(src)
	var bare: Variant = worn.get_shader_parameter("ship_light_on")
	src.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	suite._assert(bare == null and worn.get_shader_parameter("albedo") == src.albedo_color and worn.get_shader_parameter("roughness") == src.roughness
		and worn.get_shader_parameter("metallic") == src.metallic and not Light.can_wear(src),
		"A finish keeps its values, stays in the sky's even light until the map is bound, and glass is left alone")


func _check_rooms() -> void:
	var rooms: Node = main.interior_manager
	var env: Environment = main.get_node("WorldEnvironment").environment
	var outside := env.ssao_intensity
	await rooms.travel_to_location("cafe_parisien", false, true)
	var inside := env.ssao_intensity
	var lit: Array[ShaderMaterial] = _light().materials()
	var touched := {}
	for mi: MeshInstance3D in main.interior_root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as ShaderMaterial
			if mat != null and mat in lit:
				touched[mi.name] = true
	await rooms.exit_current_interior(false, true)
	suite._assert(touched.is_empty() and is_equal_approx(inside, 2.7) and outside < inside and is_equal_approx(env.ssao_intensity, outside),
		"Rooms keep their light and corner shade (%.1f, outside %.1f), touched %s" % [inside, outside, touched.keys()])
