class_name DaySky
extends Node

## Moves the clouds of the day sky. On the graphics card it keeps three maps of the whole sky:
## the picture fades from one to the next while the third is drawn, a few rows in each frame.
## Each map is shifted with the wind as it is shown, so the clouds glide between them.
## Without a RenderingDevice there is clear air with still cirrus, and `moving` stays false.

const SHADER := preload("res://scripts/world/sky/day_clouds.glsl")
const SHAPE := preload("res://assets/textures/sky/cloud_shape.png")
const DETAIL := preload("res://assets/textures/sky/cloud_detail.png")

## For each GraphicsQuality level: width of the maps, steps through the clouds, and the
## seconds from one map to the next.
const LEVELS: Array[Dictionary] = [
	{"size": 1024, "steps": 48, "period": 3.0},
	{"size": 1536, "steps": 72, "period": 2.8},
	{"size": 2048, "steps": 96, "period": 2.4},
	{"size": 2048, "steps": 144, "period": 1.8},
]
const WIND := Vector2(3.4, 9.5)       ## m/s over the ship, x and z
const HIGH_WIND := Vector2(-9.0, 21.0)
const CALM_SPEED := 0.2               ## With reduced motion the clouds nearly stand.
const SHADE_SIZE := 256
const SHADE_BAND := SHADE_SIZE / 4    ## Rows of the shade map drawn each frame, avoiding a 4th-frame spike
const SHADE_WIDTH := 18000.0          ## m of sea under the shade map. ocean_sea.gdshaderinc has it too.
const RADIANCE_EVERY := 30.0          ## s between new radiance maps
const START := 300.0

var material: ShaderMaterial
var to_sun := Vector3.UP
var moving := false
## Seconds that the clouds have lived. It never jumps.
var clock := START
## False where nobody can see the day: at night, and in rooms without a window.
var watched := true
## A window shows little of the sky, so rooms take fewer steps through the clouds.
var indoors := false
## Rows drawn so far, for tests.
var rows_drawn := 0
var shade := Texture2DRD.new()
var haze := MeshInstance3D.new()

var _maps := Texture2DArrayRD.new()
var _state := Texture2DRD.new()
var _device: RenderingDevice
var _kept: Array[RID] = []
var _sized: Array[RID] = []
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _shape: RID
var _detail: RID
var _state_rid: RID
var _shade_rid: RID
var _set: RID
var _layers := [0, 1, 2]  ## shown before, shown next, being drawn
var _begun := START       ## when the first of them is right
var _rows := 0
var _level: Dictionary
var _frame := 0
var _radiance_age := 0.0


func setup(sky_material: ShaderMaterial, sun: Vector3) -> void:
	material = sky_material
	to_sun = sun
	material.set_shader_parameter("to_sun", sun)
	material.set_shader_parameter("air", preload("res://assets/textures/sky/air.hdr"))
	material.set_shader_parameter("cirrus", preload("res://assets/textures/sky/cirrus.png"))
	material.set_shader_parameter("clouds_ready", false)
	_add_haze()
	_level = LEVELS[GraphicsQuality.level]
	_device = RenderingServer.get_rendering_device()
	if _device == null:
		return
	RenderingServer.call_on_render_thread(_create)
	RenderingServer.call_on_render_thread(_create_maps.bind(_level))
	RenderingServer.force_sync()
	GraphicsQuality.level_changed.connect(_use_level)
	_show_maps()


## How much of the day there is: 1 by day, 0 at night.
func set_day(amount: float) -> void:
	haze.visible = amount > 0.0
	haze.material_override.set_shader_parameter("amount", amount)


func _add_haze() -> void:
	var band := CylinderMesh.new()
	band.top_radius = 1.0
	band.bottom_radius = 1.0
	band.height = 0.16
	band.radial_segments = 96
	band.rings = 1
	band.cap_top = false
	band.cap_bottom = false
	var look := ShaderMaterial.new()
	look.shader = preload("res://scripts/world/sky/horizon_haze.gdshader")
	look.set_shader_parameter("air", preload("res://assets/textures/sky/air.hdr"))
	look.set_shader_parameter("to_sun", to_sun)
	haze.mesh = band
	haze.material_override = look
	haze.layers = 3  # The rooms' windows look out on the same sea.
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.custom_aabb = AABB(Vector3(-9000, -400, -9000), Vector3(18000, 800, 18000))
	add_child(haze)


## Gives a sea the shade of the clouds.
func shade_sea(sea: Node) -> void:
	if moving and sea is GeometryInstance3D and sea.material_override is ShaderMaterial:
		sea.material_override.set_shader_parameter("cloud_shade", shade)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _device != null:
		_maps.texture_rd_rid = RID()
		_state.texture_rd_rid = RID()
		shade.texture_rd_rid = RID()
		RenderingServer.call_on_render_thread(_free_all.bind(_device, _kept + _sized))


## Newest first, so nothing is freed before what is made from it.
static func _free_all(device: RenderingDevice, rids: Array[RID]) -> void:
	for i in range(rids.size() - 1, -1, -1):
		if rids[i].is_valid():
			device.free_rid(rids[i])


func _process(delta: float) -> void:
	if not watched:
		return
	delta = minf(delta, 0.1) * (CALM_SPEED if GameState.is_reduced_motion() else 1.0)
	clock += delta
	if not moving:
		return
	_frame += 1
	var size: int = _level["size"]
	var period: float = _level["period"]
	var bands: Array[Vector3i] = []  # layer, first row, rows
	var due := (clock - _begun) / period
	var shade_row := (_frame % 4) * SHADE_BAND
	if due >= 1.0:
		if _rows < size:
			bands.append(Vector3i(_layers[2], _rows, size - _rows))
			rows_drawn += size - _rows
		RenderingServer.call_on_render_thread(_draw.bind(bands, _begun + 2.0 * period, SHADE_BAND, shade_row))
		_layers = [_layers[1], _layers[2], _layers[0]]
		_begun += period
		_rows = 0
	else:
		var wanted := mini(ceili(due * size / 8.0) * 8, size)
		if wanted > _rows:
			bands.append(Vector3i(_layers[2], _rows, wanted - _rows))
			rows_drawn += wanted - _rows
			_rows = wanted
		RenderingServer.call_on_render_thread(_draw.bind(bands, _begun + 2.0 * period, SHADE_BAND, shade_row))
	RenderingServer.call_on_render_thread(_tell.bind(_state_now()))
	_radiance_age += delta
	if _radiance_age > RADIANCE_EVERY:
		refresh_radiance()


## The sky's light and reflections, once. The engine spreads the work over several frames.
func refresh_radiance() -> void:
	_radiance_age = 0.0
	material.set_shader_parameter("radiance_turn", fmod(clock, 1000.0))


func _state_now() -> PackedByteArray:
	var period: float = _level["period"]
	var since := clock - _begun
	var before := WIND * since
	var after := WIND * (period - since)
	var ice := HIGH_WIND * clock
	return PackedFloat32Array([_layers[0], _layers[1], smoothstep(0.0, 1.0, since / period), clock,
		before.x, before.y, after.x, after.y, ice.x, ice.y, 0, 0, 0, 0, 0, 0]).to_byte_array()


func _use_level(level: int) -> void:
	if LEVELS[level] == _level:
		return
	_level = LEVELS[level]
	moving = false
	_maps.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_create_maps.bind(_level))
	RenderingServer.force_sync()
	_show_maps()


## Draws the first two maps at once, then shows them.
func _show_maps() -> void:
	if not _set.is_valid():
		return
	var size: int = _level["size"]
	_layers = [0, 1, 2]
	_begun = clock
	_rows = 0
	RenderingServer.call_on_render_thread(_draw.bind([Vector3i(0, 0, size)] as Array[Vector3i], clock, SHADE_SIZE, 0))
	RenderingServer.call_on_render_thread(_draw.bind([Vector3i(1, 0, size)] as Array[Vector3i], clock + _level["period"], 0, 0))
	RenderingServer.call_on_render_thread(_tell.bind(_state_now()))
	_maps.texture_rd_rid = _sized[0]
	_state.texture_rd_rid = _state_rid
	shade.texture_rd_rid = _shade_rid
	material.set_shader_parameter("cloud_map", _maps)
	material.set_shader_parameter("sky_state", _state)
	material.set_shader_parameter("clouds_ready", true)
	moving = true
	refresh_radiance()


# On the render thread.

func _keep(rid: RID) -> RID:
	_kept.append(rid)
	return rid


func _volume(image: Image, size: int) -> RID:
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R8_UNORM
	format.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	format.width = size
	format.height = size
	format.depth = size
	format.mipmaps = roundi(log(size) / log(2.0)) + 1
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	var bytes := 0
	for mip in format.mipmaps:
		bytes += int(pow(size >> mip, 3))
	return _keep(_device.texture_create(format, RDTextureView.new(), [image.get_data().slice(0, bytes)]))


func _map(kind: RenderingDevice.DataFormat, width: int, height: int, layers: int) -> RID:
	var format := RDTextureFormat.new()
	format.format = kind
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY if layers > 1 else RenderingDevice.TEXTURE_TYPE_2D
	format.width = width
	format.height = height
	format.array_layers = layers
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	return _device.texture_create(format, RDTextureView.new())


func _create() -> void:
	_shader = _device.shader_create_from_spirv(SHADER.get_spirv())
	if not _shader.is_valid():
		return
	_keep(_shader)
	_pipeline = _keep(_device.compute_pipeline_create(_shader))
	var sampling := RDSamplerState.new()
	sampling.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	sampling.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	sampling.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_sampler = _keep(_device.sampler_create(sampling))
	_shape = _volume(SHAPE, 128)
	_detail = _volume(DETAIL, 64)
	_state_rid = _keep(_map(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT, 4, 1, 1))
	_shade_rid = _keep(_map(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, SHADE_SIZE, SHADE_SIZE, 1))


func _create_maps(level: Dictionary) -> void:
	_free_all(_device, _sized)
	_sized.clear()
	_set = RID()
	if not _pipeline.is_valid():
		return
	_sized.append(_map(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, level["size"], level["size"], 3))
	var uniforms: Array[RDUniform] = []
	for rids: Array in [[_sized[0]], [_shade_rid], [_sampler, _shape], [_sampler, _detail]]:
		var uniform := RDUniform.new()
		uniform.binding = uniforms.size()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if rids.size() == 1 else RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		for rid: RID in rids:
			uniform.add_id(rid)
		uniforms.append(uniform)
	_set = _device.uniform_set_create(uniforms, _shader, 0)
	_sized.append(_set)


func _draw(bands: Array[Vector3i], at: float, shade_rows: int, shade_first: int) -> void:
	if not _set.is_valid():
		return
	_device.capture_timestamp("day_sky_start")
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, _set, 0)
	for band in bands:
		if band.z > 0:
			_push(list, at, 0, band.y, band.x)
			_device.compute_list_dispatch(list, _level["size"] / 8, ceili(band.z / 8.0), 1)
	if shade_rows > 0:
		_push(list, clock, 1, shade_first, 0)
		_device.compute_list_dispatch(list, SHADE_SIZE / 8, ceili(shade_rows / 8.0), 1)
	_device.compute_list_end()
	_device.capture_timestamp("day_sky_end")


func _push(list: int, at: float, mode: int, row: int, layer: int) -> void:
	var data := PackedFloat32Array([to_sun.x, to_sun.y, to_sun.z, at, WIND.x * at, 0.0, WIND.y * at, SHADE_WIDTH]).to_byte_array()
	data.append_array(PackedInt32Array([mode, row, layer, int(_level["steps"] * (0.5 if indoors else 1.0))]).to_byte_array())
	_device.compute_list_set_push_constant(list, data, data.size())


func _tell(state: PackedByteArray) -> void:
	_device.texture_update(_state_rid, 0, state)
