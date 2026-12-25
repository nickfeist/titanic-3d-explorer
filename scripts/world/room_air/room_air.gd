class_name RoomAir
extends Node3D

## The light and air of one enclosed room: shafts of sunlight with a little dust, a glare
## round each lamp, and the fires of the boiler room. A room or space has one as a child
## called "RoomAir", and its RoomLighting tells it the time of day and the fire's strength.
##
## Everything is on render layer 2 and belongs to the room's own scene, so it is gone with the
## room, and hidden with a space the visitor is not in. The strengths are estimates.

const GLASS := preload("res://assets/materials/lamp_glass.gdshader")
const GLARE := preload("res://assets/materials/lamp_glare.gdshader")
const SHAFT := preload("res://assets/materials/room_shaft.gdshader")
const MOTES := preload("res://assets/materials/room_motes.gdshader")
const COALS := preload("res://assets/materials/room_coals.gdshader")
const EMBERS := preload("res://assets/materials/room_embers.gdshader")
const STEAM := preload("res://assets/materials/room_steam.gdshader")
const SHIMMER := preload("res://assets/materials/room_shimmer.gdshader")
const SPARK := preload("res://assets/materials/room_spark.gdshader")

## The way sunlight travels: the sun is 47 degrees from the stern to starboard and 24 up.
const SUN_WAY := Vector3(-0.6681, -0.4067, -0.6230)
const SUN_COLOR := Color(1.0, 0.91, 0.78)
const LAMP_COLOR := Color(1.0, 0.75, 0.46)
const LAYER := 2
## Share of the dust for each GraphicsQuality level. LOW has no dust, shafts or shimmer.
const DUST: Array[float] = [0.0, 0.6, 1.0, 1.0]
const EMBERS_EACH := 14
## Share of the stoker's clip at which the shovel is farthest into the furnace.
const STIR_AT := 0.6
const SIDE := Vector3(1, 0, 0)
## Seconds for the spark to come and go, so that it cannot flash hard.
const SPARK_EASE := 0.05
const SPARK_ENERGY := 0.7

## Openings to starboard that the sun reaches, as pairs of opposite corners.
@export var windows := PackedVector3Array()
@export var round_windows := false
## Metres that a shaft can be followed.
@export var reach := 5.0
## Height of the floor that the sunlight falls on.
@export var floor_y := 0.0
@export var shaft_strength := 0.13
@export var motes_each := 12
## A dome of obscured glass: its middle and its size across. Its daylight falls softly.
@export var dome_at := Vector3.ZERO
@export var dome_size := Vector2.ZERO
@export var dome_reach := 5.0
@export var dome_strength := 0.05
## Middles of the lamps, for their glare, and its strength by day and night.
@export var lamps := PackedVector3Array()
@export var glare := Vector2(0.3, 0.8)
## Draw "Lamp_Globe" glass with a hot core: its strength by day and night. Zero leaves it alone.
@export var core := Vector2.ZERO
## Lamps with dust about them, and how many motes each has.
@export var dusty_lamps := PackedVector3Array()
@export var lamp_motes := 0

@export_group("Boiler room")
## Open furnace doors, at the middle of the mouth. Those forward of the middle open aft.
@export var fires := PackedVector3Array()
@export var steam_at := Vector3.ZERO

@export_group("Marconi room")
## Middle of the pane with the spark behind it.
@export var spark_at := Vector3.ZERO
@export var spark_size := Vector2.ZERO

var clock := 0.0
var night := 0.0
## Shafts, dust, glare and so on, for tests.
var parts: Dictionary[String, GeometryInstance3D] = {}
var coals: Array[ShaderMaterial] = []
var ages := PackedFloat32Array([99, 99, 99, 99, 99, 99])
var spark := 0.0
var spark_light: OmniLight3D
var _still := false
var _looks: Array[ShaderMaterial] = []
var _shafts: Array[Transform3D] = []
var _cores: Array[ShaderMaterial] = []
var _stokers: Array = [] # [Person, furnace, last position in the clip]
var _spark_left := 0.0
var _marks := 0
var _key: MiniInteraction


func _ready() -> void:
	_add_shafts()
	_add_dust()
	_add_glare()
	if fires.size() > 0:
		_add_fires()
	if spark_size != Vector2.ZERO:
		_add_spark()
	GraphicsQuality.level_changed.connect(func(_level: int) -> void: _use_settings())
	GameState.settings_changed.connect(_use_settings)
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree()))
	_use_settings()
	apply(0.0)


func _process(delta: float) -> void:
	_move_spark(delta)
	if _still:
		return
	clock = fmod(clock + delta, 3600.0)
	for look in _looks:
		look.set_shader_parameter("clock", clock)
	_watch_stokers(delta)


func _use_settings() -> void:
	_still = GameState.is_reduced_motion()
	var level: int = GraphicsQuality.level
	var share := DUST[level]
	if parts.has("shafts"):
		parts["shafts"].visible = share > 0.0
	if parts.has("dust"):
		var many := (parts["dust"] as MultiMeshInstance3D).multimesh
		many.visible_instance_count = roundi(many.instance_count * share)
		parts["dust"].visible = share > 0.0
	if parts.has("shimmer"):
		parts["shimmer"].visible = share > 0.0 and not _still
	if _still:
		ages.fill(99.0)
	_show_ages()
	_use_day()


## Called by RoomLighting with its own blend, at each step between day and night.
func apply(t: float) -> void:
	night = t
	_use_day()


func _use_day() -> void:
	var day := 1.0 - night
	for id: String in ["shafts", "dust"]:
		if parts.has(id):
			(parts[id].material_override as ShaderMaterial).set_shader_parameter("day", day)
	if parts.has("shafts"):
		parts["shafts"].visible = day > 0.001 and DUST[GraphicsQuality.level] > 0.0
	if parts.has("dust") and lamp_motes == 0:
		parts["dust"].visible = parts["shafts"].visible
	if parts.has("glare"):
		(parts["glare"].material_override as ShaderMaterial).set_shader_parameter("lit", lerpf(glare.x, glare.y, night))
	for look in _cores:
		look.set_shader_parameter("lit", lerpf(core.x, core.y, night))


## Called by RoomLighting once it has found the room's materials. Imported ones stay as they are.
func dress(lighting: RoomLighting) -> void:
	coals.clear()
	_cores.clear()
	var made := {}
	for mesh: MeshInstance3D in lighting.get_parent().find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.owner == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var src := mesh.mesh.surface_get_material(i)
			var key := src.resource_name.get_slice(".", 0) if src else ""
			var hot := key in ["Fire", "FireCrown"] and fires.size() > 0
			if not hot and not (key == "Lamp_Globe" and core != Vector2.ZERO):
				continue
			if not made.has(key):
				var look := ShaderMaterial.new()
				look.resource_name = key
				if hot:
					look.shader = COALS
					look.set_shader_parameter("coals", key == "Fire")
					look.set_shader_parameter("energy", lighting.glow[key].x)
					look.set_shader_parameter("hue", Vector3(lighting.primary_color.r, lighting.primary_color.g, lighting.primary_color.b))
					coals.append(look)
					_looks.append(look)
				else:
					look.shader = GLASS
					look.set_shader_parameter("kind", 2)
					_cores.append(look)
				made[key] = look
			mesh.set_surface_override_material(i, made[key])
	set_fire(lighting.fire_strength)
	_use_day()


## The coals rise and fall with the firelight on the plates and the stokers.
func set_fire(strength: float) -> void:
	for look in coals:
		look.set_shader_parameter("fire", strength)


# --- Sunlight and dust ---

func _add_shafts() -> void:
	var tints: Array[Color] = []
	for i in range(0, windows.size(), 2):
		var a := windows[i]
		var b := windows[i + 1]
		var along := SUN_WAY * reach
		var basis_of := Basis(Vector3(0, 0, absf(b.z - a.z)), Vector3(0, absf(b.y - a.y), 0), along)
		_shafts.append(Transform3D(basis_of, (a + b) * 0.5 + along * 0.5))
		tints.append(Color(SUN_COLOR.r * shaft_strength, SUN_COLOR.g * shaft_strength, SUN_COLOR.b * shaft_strength, float(round_windows)))
	if dome_size != Vector2.ZERO:
		# Obscured glass scatters the sun, so its light leans only a little.
		var fall := Vector3(-0.16, -1.0, -0.15) * dome_reach
		_shafts.append(Transform3D(Basis(Vector3(dome_size.x, 0, 0), Vector3(0, 0, dome_size.y), fall), dome_at + fall * 0.5))
		tints.append(Color(0.88 * dome_strength, 0.94 * dome_strength, dome_strength, 1.0))
	if _shafts.is_empty():
		return
	var many := _batch("shafts", BoxMesh.new(), _shafts.size(), SHAFT)
	for i in _shafts.size():
		many.set_instance_transform(i, _shafts[i])
		many.set_instance_color(i, tints[i])
	parts["shafts"].material_override.set_shader_parameter("sun_way", SUN_WAY)
	parts["shafts"].material_override.set_shader_parameter("floor_y", floor_y)


func _add_dust() -> void:
	var boxes := _shafts.duplicate()
	var count := _shafts.size() * motes_each
	for lamp in dusty_lamps:
		boxes.append(Transform3D(Basis.from_scale(Vector3(1.7, 1.5, 1.7)), lamp - Vector3(0, 0.25, 0)))
	count += dusty_lamps.size() * lamp_motes
	if count == 0:
		return
	var many := _batch("dust", QuadMesh.new(), count, MOTES)
	var dice := RandomNumberGenerator.new()
	dice.seed = 1912
	# Taken in turn, so that fewer motes are fewer everywhere.
	for i in count:
		var box := i % boxes.size()
		var lamp := box >= _shafts.size()
		many.set_instance_transform(i, boxes[box])
		many.set_instance_color(i, Color(LAMP_COLOR, 1.0) if lamp else Color(SUN_COLOR, 0.0))
		many.set_instance_custom_data(i, Color(dice.randf(), dice.randf(), dice.randf(), dice.randf()))


func _batch(id: String, mesh: Mesh, count: int, shader: Shader) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	_place(id, node, shader)
	return many


func _place(id: String, node: GeometryInstance3D, shader: Shader) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = shader
	node.name = id.to_pascal_case()
	node.material_override = look
	node.layers = LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	parts[id] = node
	_looks.append(look)
	return look


# --- Lamps ---

func _add_glare() -> void:
	if lamps.is_empty():
		return
	var many := _batch("glare", QuadMesh.new(), lamps.size(), GLARE)
	for i in lamps.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, lamps[i]))
		many.set_instance_color(i, Color(LAMP_COLOR, 0.0))
		many.set_instance_custom_data(i, Color(0, 1, 4, 0.1)) # Seen from all sides


# --- Fires ---

func _add_fires() -> void:
	var many := _batch("embers", QuadMesh.new(), fires.size() * EMBERS_EACH, EMBERS)
	var dice := RandomNumberGenerator.new()
	dice.seed = 6
	for i in many.instance_count:
		var door := i % fires.size()
		var out := 1.0 if fires[door].z > 0.0 else -1.0
		many.set_instance_transform(i, Transform3D(Basis(SIDE, Vector3.UP, Vector3(0, 0, out)), fires[door]))
		many.set_instance_color(i, Color(door / 10.0, 0, 0))
		many.set_instance_custom_data(i, Color(dice.randf(), dice.randf(), dice.randf(), dice.randf()))
	many.custom_aabb = AABB(Vector3(-11, 0, -5), Vector3(22, 4, 10))
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.5)
	var hot := _batch("shimmer", quad, fires.size(), SHIMMER)
	for i in fires.size():
		hot.set_instance_transform(i, Transform3D(Basis.IDENTITY, fires[i] + Vector3(0, 0.45, 0.22 * signf(fires[i].z))))
	if steam_at != Vector3.ZERO:
		var wisp := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = Vector2(0.5, 0.9)
		sheet.center_offset = Vector3(0, 0.45, 0)
		wisp.mesh = sheet
		wisp.position = steam_at
		_place("steam", wisp, STEAM)
	_find_stokers.call_deferred()


func _find_stokers() -> void:
	for person: Person in get_parent().find_children("*", "Person", true, false):
		if person.clip != &"work":
			continue
		for i in fires.size():
			var gap := fires[i] - person.position
			if Vector2(gap.x, gap.z).length() < 1.6:
				_stokers.append([person, i, 0.0])


## Embers fall as a stoker drives the tool home, once in each round of the clip.
func _watch_stokers(delta: float) -> void:
	if _stokers.is_empty():
		return
	for i in ages.size():
		ages[i] = minf(ages[i] + delta, 99.0)
	for entry: Array in _stokers:
		var player: AnimationPlayer = entry[0].player
		if player == null or not player.current_animation:
			continue
		var now := player.current_animation_position / maxf(player.current_animation_length, 0.01)
		if entry[2] < STIR_AT and now >= STIR_AT:
			ages[entry[1]] = 0.0
		entry[2] = now
	_show_ages()


func _show_ages() -> void:
	if parts.has("embers"):
		(parts["embers"].material_override as ShaderMaterial).set_shader_parameter("ages", ages)
		parts["embers"].visible = Array(ages).any(func(age: float) -> bool: return age < 2.0)


# --- The spark ---

func _add_spark() -> void:
	var pane := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = spark_size
	pane.mesh = quad
	pane.transform = Transform3D(Basis(Vector3.UP, PI / 2.0), spark_at)
	_place("spark", pane, SPARK)
	pane.hide()
	spark_light = OmniLight3D.new()
	spark_light.position = spark_at + SIDE * 0.12
	spark_light.light_color = Color(0.62, 0.76, 1.0)
	spark_light.light_cull_mask = LAYER
	spark_light.layers = LAYER
	spark_light.omni_range = 2.6
	spark_light.light_specular = 0.3
	spark_light.visible = false
	add_child(spark_light)
	_find_key.call_deferred()


func _find_key() -> void:
	for found in get_parent().find_children("*", "MiniInteraction", true, false):
		if found.has_signal("morse_changed"):
			_key = found
			_key.morse_changed.connect(_hear_key)


## A mark sounds when it is added, so the spark starts then and lasts as long as the sound.
func _hear_key() -> void:
	var marks: int = (_key.get("marks") as String).length()
	if marks > _marks:
		_spark_left = 0.12 if (_key.get("marks") as String).ends_with(".") else 0.3
	_marks = marks


func _move_spark(delta: float) -> void:
	if spark_light == null or (_spark_left <= 0.0 and spark <= 0.0):
		return
	_spark_left -= delta
	spark = move_toward(spark, 1.0 if _spark_left > 0.0 and not _still else 0.0, delta / SPARK_EASE)
	spark_light.visible = spark > 0.0
	spark_light.light_energy = SPARK_ENERGY * spark
	parts["spark"].visible = spark > 0.0
	(parts["spark"].material_override as ShaderMaterial).set_shader_parameter("level", spark)
