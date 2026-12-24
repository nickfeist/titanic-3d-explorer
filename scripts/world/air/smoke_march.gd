extends RefCounted

## Draws the funnel smoke into a small map just before each picture. FunnelSmoke sets the
## values. It is not a CompositorEffect, because breaking into the picture's own pass costs
## 0.6 ms with 8x MSAA. Names with an underscore run on the render thread.

const SHADER := preload("res://scripts/world/air/funnel_smoke.glsl")
const SHAPE := preload("res://assets/textures/sky/cloud_shape.png")
const DETAIL := preload("res://assets/textures/sky/cloud_detail.png")

var map := Texture2DRD.new()
## Where in the map there is smoke, and how far away: one point for 8 x 8.
var tiles := Texture2DRD.new()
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
	RenderingServer.call_on_render_thread(_create)
	RenderingServer.force_sync()


func resize(size: Vector2i) -> void:
	if size == _size or not _pipeline.is_valid():
		return
	map.texture_rd_rid = RID()
	tiles.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_create_map.bind(size))
	RenderingServer.force_sync()
	map.texture_rd_rid = _sized[0]
	tiles.texture_rd_rid = _sized[1]


func is_ready() -> bool:
	return _set.is_valid()


func release() -> void:
	map.texture_rd_rid = RID()
	tiles.texture_rd_rid = RID()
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
	format.width = size.x / 8
	format.height = size.y / 8
	_sized.append(_device.texture_create(format, RDTextureView.new()))
	var uniforms: Array[RDUniform] = []
	for rids: Array in [[_sized[0]], [_sampler, _shape], [_sampler, _detail], [_sized[1]]]:
		var uniform := RDUniform.new()
		uniform.binding = uniforms.size()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if rids.size() == 1 else RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		for rid: RID in rids:
			uniform.add_id(rid)
		uniforms.append(uniform)
	_set = _device.uniform_set_create(uniforms, _shader, 0)
	_sized.append(_set)


## Draws the smoke as this camera sees it. Call it when the camera has its last place.
func draw(camera: Camera3D) -> void:
	var eye := camera.get_camera_transform()
	var lens := camera.get_camera_projection()
	var right := eye.basis.x / lens.x.x
	var up := eye.basis.y / lens.y.y
	var ahead := -eye.basis.z + right * lens.z.x + up * lens.z.y
	var at := eye.origin
	var floats := PackedFloat32Array([
		at.x, at.y, at.z, drift, right.x, right.y, right.z, steps, up.x, up.y, up.z, night,
		ahead.x, ahead.y, ahead.z, clock, to_sun.x, to_sun.y, to_sun.z, speed])
	for rim in rims:
		floats.append_array([rim.x, rim.y, rim.z, 0.0])
	RenderingServer.call_on_render_thread(_march.bind(floats.to_byte_array()))


func _march(bytes: PackedByteArray) -> void:
	if not _set.is_valid():
		return
	_device.capture_timestamp("smoke_start")
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, _set, 0)
	_device.compute_list_set_push_constant(list, bytes, bytes.size())
	_device.compute_list_dispatch(list, _size.x / 8, _size.y / 8, 1)
	_device.compute_list_end()
	_device.capture_timestamp("smoke_end")
