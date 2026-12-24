class_name ShipLook
extends Node

## How the picture is developed: exposure, colour tables and air, by place and time.
## AtmosphereController makes one and tells it where the visitor is.
##
## The eye adapts by place, not by what is in view, so pages over the scene and bright lamps
## can never make the picture pump. After a door or a change of time the exposure starts
## from what the eyes were used to, and settles in a few seconds. In tests and captures it
## is settled at once: see `adapts`.

const SIZE := 33
const LOOKS: Array[String] = ["day", "night", "lamplight"]
## Steps between two tables. Each differs by less than one step of the screen's colours or so.
const STEPS := 16
## The engine reads a table from edge to edge, not from the middle of the first cell to the
## middle of the last. This contrast moves the colours to the middles, so that black is not
## lost. Rooms keep their own contrast, and their table allows for it.
const FIT := (SIZE - 1.0) / SIZE

## Settled exposure.
const DAY := 1.0
const NIGHT := 1.12
## How much more a visitor sees in the shade of the promenade by day.
const SHADE := 1.22
## How bright each place feels, in stops. Only the differences matter.
const FEELS_NIGHT := -2.0
const FEELS_LAMPS := -1.1
const FEELS_DAY_ROOM := -0.8
## The share of a difference that is seen, and the most that it may be, in stops.
const SEEN := 0.6
const MOST := 0.75
## Seconds to settle by about two thirds. Eyes take longer over the dark.
const TO_LIGHT := 0.8
const TO_DARK := 1.7
## Exposure never leaves these, wherever the visitor goes.
const LIMITS := Vector2(0.55, 2.2)
## The covered promenade on both sides, to starboard.
const PROMENADE := AABB(Vector3(9.4, 14.6, -70.0), Vector3(4.6, 2.75, 144.0))

## False while a script runs the game, as tests and captures do.
var adapts := true
## The stops by which the eyes are still wrong. 0 is settled.
var unsettled := 0.0
var exposure := 1.0

var _env: Environment
var _sun: DirectionalLight3D
var _indoors := false
var _fixed := false
var _room_exposure := 1.0
var _night := 0.0
var _used_to := 0.0
var _tables: Array[PackedColorArray] = []
var _mixed: Dictionary[Vector3i, ImageTexture3D] = {}
var _shown := Vector3i(-1, -1, -1)


func setup(environment: Environment, sun: DirectionalLight3D) -> void:
	_env = environment
	_sun = sun
	adapts = get_tree().get_script() == null
	for look in LOOKS:
		var strip := (load("res://assets/looks/%s.res" % look) as Image).duplicate() as Image
		strip.convert(Image.FORMAT_RGBAF)
		var numbers := strip.get_data().to_float32_array()
		var table := PackedColorArray()
		table.resize(SIZE * SIZE * SIZE)
		for i in table.size():
			table[i] = Color(numbers[i * 4], numbers[i * 4 + 1], numbers[i * 4 + 2])
		_tables.append(table)
	GraphicsQuality.level_changed.connect(func(_level: int) -> void: _use_level())
	_use_level()


## Called at every step between day and night and whenever the visitor changes place.
func set_place(indoors: bool, room: RoomLighting, night: float) -> void:
	_indoors = indoors
	_fixed = indoors and room != null and room.fixed_blend >= 0.0
	_room_exposure = room.exposure if indoors and room else 1.0
	_night = night
	_step(0.0)


func settle() -> void:
	_used_to = _feels()
	_step(0.0)


## The shares of the day, night and lamplight tables. Doors change place behind a black
## screen, so only day and night need to be mixed.
func weights() -> Vector3:
	return Vector3(0, 0, 1) if _indoors else Vector3(1.0 - _night, _night, 0.0)


func _process(delta: float) -> void:
	_step(delta)


func _step(delta: float) -> void:
	if _env == null:
		return
	var feels := _feels()
	if adapts:
		var pace := TO_LIGHT if feels > _used_to else TO_DARK
		_used_to = lerpf(_used_to, feels, 1.0 - exp(-delta / pace))
	else:
		_used_to = feels
	unsettled = clampf((feels - _used_to) * SEEN, -MOST, MOST)
	if absf(unsettled) < 0.004:
		unsettled = 0.0
	var settled := _room_exposure if _indoors else lerpf(DAY * lerpf(1.0, SHADE, _shade()), NIGHT, _night)
	exposure = clampf(settled * pow(2.0, unsettled), LIMITS.x, LIMITS.y)
	if not is_equal_approx(_env.tonemap_exposure, exposure):
		_env.tonemap_exposure = exposure
	_use_table()
	_use_air()


func _feels() -> float:
	if _fixed:
		return FEELS_LAMPS
	return lerpf(FEELS_DAY_ROOM, FEELS_LAMPS, _night) if _indoors else lerpf(0.0, FEELS_NIGHT, _night)


## 1 well inside the covered promenade and 0 outside it, with 4 m between the two along the deck.
func _shade() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var at := camera.global_position
	at.x = absf(at.x)
	var away := at - at.clamp(PROMENADE.position, PROMENADE.end)
	away.y *= 4.0 # The deck above is in the sun.
	return 1.0 - smoothstep(0.0, 1.0, away.length() / 4.0)


func _use_table() -> void:
	var key := Vector3i((weights() * STEPS).round())
	if key == _shown:
		return
	_shown = key
	if not _mixed.has(key):
		_mixed[key] = _mix(key)
	_env.adjustment_color_correction = _mixed[key]


func _mix(key: Vector3i) -> ImageTexture3D:
	var share := Vector3(key) / maxf(key.x + key.y + key.z, 1.0)
	var mixed := _tables[0].duplicate()
	for i in mixed.size():
		mixed[i] = _tables[0][i] * share.x + _tables[1][i] * share.y + _tables[2][i] * share.z
	var bytes := mixed.to_byte_array()
	var each := SIZE * SIZE * 16
	var slices: Array[Image] = []
	for b in SIZE:
		var slice := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBAF, bytes.slice(b * each, (b + 1) * each))
		slice.convert(Image.FORMAT_RGBAH)
		slices.append(slice)
	var texture := ImageTexture3D.new()
	texture.create(Image.FORMAT_RGBAH, SIZE, SIZE, SIZE, false, slices)
	return texture


## Thin haze that takes the sun and the deck lamps. It fills the whole view whatever the
## render layer, so it is switched off in rooms, and from afar, where there is only sea
## between the eye and the ship.
func _use_air() -> void:
	var camera := get_viewport().get_camera_3d()
	var on_board := camera != null and absf(camera.global_position.x) < 22.0 and absf(camera.global_position.z) < 145.0
	var wanted: bool = GraphicsQuality.current()["air"] and not _indoors and on_board
	if _env.volumetric_fog_enabled != wanted:
		_env.volumetric_fog_enabled = wanted
	if wanted:
		_env.volumetric_fog_density = lerpf(0.0012, 0.0035, _night)


func _use_level() -> void:
	if _sun:
		# Blur is a dither of single pixels, which shows as a net on white rails.
		_sun.shadow_contact_shadows_blur = 0.0
		_sun.shadow_contact_shadows_allow = GraphicsQuality.current()["contact"]
	_step(0.0)
