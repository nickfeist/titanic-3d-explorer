extends CompositorEffect

## Draws the funnel smoke into a small map just before each picture, for that picture's own
## camera, so the two never disagree. FunnelSmoke sets the values. All of it runs on the
## render thread.

const SHADER := preload("res://scripts/world/air/funnel_smoke.glsl")
const SHAPE := preload("res://assets/textures/sky/cloud_shape.png")
const DETAIL := preload("res://assets/textures/sky/cloud_detail.png")

var map := Texture2DRD.new()
var drift := 0.0
var clock := 0.0
var night := 0.0
var steps := 40
var speed := 7.0
var to_sun := Vector3.UP
var rims: Array[Vector3] = []

var _device: RenderingDevice
var _kept: Array[RID] = []
var _sized: Array[RID] = []
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _shape: RID
var _detail: RID
var _set: RID
var _size := Vector2i.ZERO


func setup(device: RenderingDevice) -> void:
	_device = device
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	RenderingServer.call_on_render_thread(_create)
	RenderingServer.force_sync()


func resize(size: Vector2i) -> void:
	if size == _size or not _pipeline.is_valid():
		return
	map.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_create_map.bind(size))
	RenderingServer.force_sync()
	map.texture_rd_rid = _sized[0]


func is_ready() -> bool:
	return _set.is_valid()


func release() -> void:
	enabled = false
	map.texture_rd_rid = RID()
	if _device != null:
		RenderingServer.call_on_render_thread(DaySky._free_all.bind(_device, _kept + _sized))
	_set = RID()
	_kept = []
	_sized = []
	_device = null


func _create() -> void:
	_shader = _device.shader_create_from_spirv(SHADER.get_spirv())
	if not _shader.is_valid():
		return
	_kept.append(_shader)
	_pipeline = _device.compute_pipeline_create(_shader)
	_kept.append(_pipeline)
	var sampling := RDSamplerState.new()
	sampling.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	sampling.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	sampling.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_sampler = _device.sampler_create(sampling)
	_kept.append(_sampler)
	_shape = _volume(SHAPE, 128)
	_detail = _volume(DETAIL, 64)


## As tools/sky/build_sky_textures.py folds them: mip after mip.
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
	var rid := _device.texture_create(format, RDTextureView.new(), [image.get_data().slice(0, bytes)])
	_kept.append(rid)
	return rid


func _create_map(size: Vector2i) -> void:
	DaySky._free_all(_device, _sized)
	_sized.clear()
	_size = size
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.width = size.x
	format.height = size.y
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_sized.append(_device.texture_create(format, RDTextureView.new()))
	var uniforms: Array[RDUniform] = []
	for rids: Array in [[_sized[0]], [_sampler, _shape], [_sampler, _detail]]:
		var uniform := RDUniform.new()
		uniform.binding = uniforms.size()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if rids.size() == 1 else RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		for rid: RID in rids:
			uniform.add_id(rid)
		uniforms.append(uniform)
	_set = _device.uniform_set_create(uniforms, _shader, 0)
	_sized.append(_set)


func _render_callback(_type: int, data: RenderData) -> void:
	if not _set.is_valid() or data == null:
		return
	var scene := data.get_render_scene_data()
	var eye := scene.get_cam_transform()
	var lens := scene.get_cam_projection()
	var right := eye.basis.x / lens.x.x
	var up := eye.basis.y / absf(lens.y.y)
	var ahead := -eye.basis.z + right * lens.z.x + up * lens.z.y
	var at := eye.origin
	var floats := PackedFloat32Array([
		at.x, at.y, at.z, drift, right.x, right.y, right.z, steps, up.x, up.y, up.z, night,
		ahead.x, ahead.y, ahead.z, clock, to_sun.x, to_sun.y, to_sun.z, speed])
	for rim in rims:
		floats.append_array([rim.x, rim.y, rim.z, 0.0])
	var bytes := floats.to_byte_array()
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, _set, 0)
	_device.compute_list_set_push_constant(list, bytes, bytes.size())
	_device.compute_list_dispatch(list, ceili(_size.x / 8.0), ceili(_size.y / 8.0), 1)
	_device.compute_list_end()
