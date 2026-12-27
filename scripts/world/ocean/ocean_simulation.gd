class_name OceanSimulation
extends RefCounted

## The moving sea on the graphics card, shared by every OceanSurface, so it never runs twice:
## spectrum, inverse FFT, then maps of displacement, slope and foam in one layer for each
## cascade. Without a RenderingDevice only the clock runs, and `ready` stays false.

const SHADERS := {
	"spectrum": preload("res://assets/materials/ocean_spectrum.glsl"),
	"evolve": preload("res://assets/materials/ocean_evolve.glsl"),
	"fft": preload("res://assets/materials/ocean_fft.glsl"),
	"assemble": preload("res://assets/materials/ocean_assemble.glsl"),
	"mips": preload("res://assets/materials/ocean_mips.glsl"),
}
const N := OceanWaves.N
const LAYERS := 4
const MIPS := 9
const CALM_SPEED := 0.35  ## With reduced motion the sea is slow, but never still.

static var _shared: WeakRef

## The sea's own clock in seconds, and how far it has moved aft in m. Neither ever jumps.
var clock := 40.0
var drift := 0.0
var night := 0.0
var ready := false
## How often the maps were worked out, for tests.
var steps := 0
var displacement := Texture2DArrayRD.new()
var slopes := Texture2DArrayRD.new()

## Meshes that surfaces share, by their number of rings.
var discs := {}

var _device: RenderingDevice
var _frame := -1
var _waiting: Array[float] = [0.0, 0.0]
var _half := 0
var _rids: Array[RID] = []
var _pipelines := {}
var _sets := {}
var _mip_sets: Array[RID] = []


## The one simulation. It lives as long as somebody holds it.
static func shared() -> OceanSimulation:
	var found: OceanSimulation = _shared.get_ref() if _shared != null else null
	if found == null:
		found = OceanSimulation.new()
		_shared = weakref(found)
	return found


func _init() -> void:
	_device = RenderingServer.get_rendering_device()
	if _device != null:
		RenderingServer.call_on_render_thread(_create)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and not _rids.is_empty():
		displacement.texture_rd_rid = RID()
		slopes.texture_rd_rid = RID()
		RenderingServer.call_on_render_thread(_free_all.bind(_device, _rids))


## Newest first, so nothing is freed before what is made from it.
static func _free_all(device: RenderingDevice, rids: Array[RID]) -> void:
	for i in range(rids.size() - 1, -1, -1):
		if rids[i].is_valid():
			device.free_rid(rids[i])


## Called by every surface that can be seen. Only the first call in a frame counts.
## When `every` is 2, two of the four cascades run each frame so GPU time stays even
## instead of alternating heavy and empty frames. The sea still moves aft in each frame.
func advance(delta: float, every: int = 1) -> void:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	delta = minf(delta, 0.1) * (CALM_SPEED if GameState.is_reduced_motion() else 1.0)
	clock += delta
	drift += delta * OceanWaves.AFT_SPEED
	_waiting[0] += delta
	_waiting[1] += delta
	if every <= 1 or steps == 0:
		steps += 1
		if ready:
			RenderingServer.call_on_render_thread(_step.bind(fmod(clock, OceanWaves.PERIOD), _waiting[0], OceanWaves.gains(night), 0, LAYERS))
		_waiting[0] = 0.0
		_waiting[1] = 0.0
		_half = 0
	else:
		var part := _half
		_half = 1 - _half
		if part == 1:
			steps += 1
		if ready:
			RenderingServer.call_on_render_thread(_step.bind(fmod(clock, OceanWaves.PERIOD), _waiting[part], OceanWaves.gains(night), part * 2, 2))
		_waiting[part] = 0.0


func _keep(rid: RID) -> RID:
	_rids.append(rid)
	return rid


func _uniform(type: RenderingDevice.UniformType, binding: int, rid: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = type
	uniform.binding = binding
	uniform.add_id(rid)
	return uniform


func _create() -> void:
	var shaders := {}
	for id: String in SHADERS:
		var shader := _device.shader_create_from_spirv(SHADERS[id].get_spirv())
		if not shader.is_valid():
			return
		shaders[id] = _keep(shader)
		_pipelines[id] = _keep(_device.compute_pipeline_create(shader))
	var layer := N * N
	var start := _keep(_device.storage_buffer_create(layer * LAYERS * 16))
	var lines := _keep(_device.storage_buffer_create(layer * LAYERS * 32))
	var empty := PackedByteArray()
	empty.resize(layer * LAYERS * 4)
	var foam := _keep(_device.storage_buffer_create(empty.size(), empty))
	var sea := PackedFloat32Array(OceanWaves.LENGTHS + OceanWaves.CUTS)
	sea.append_array([OceanWaves.WIND_DIRECTION.x, OceanWaves.WIND_DIRECTION.y, OceanWaves.WIND_PEAK, OceanWaves.WIND_ALPHA,
		OceanWaves.SWELL_DIRECTION.x, OceanWaves.SWELL_DIRECTION.y, OceanWaves.SWELL_NUMBER, OceanWaves.SWELL_STRENGTH])
	var numbers := _keep(_device.storage_buffer_create(sea.size() * 4, sea.to_byte_array()))

	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.width = N
	format.height = N
	format.array_layers = LAYERS
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	var moved := _keep(_device.texture_create(format, RDTextureView.new()))
	format.mipmaps = MIPS
	var tilted := _keep(_device.texture_create(format, RDTextureView.new()))
	_device.texture_clear(moved, Color(0, 0, 0, 1), 0, 1, 0, LAYERS)
	_device.texture_clear(tilted, Color(0, 0, 0, 0), 0, MIPS, 0, LAYERS)
	var levels: Array[RID] = []
	for mip in MIPS:
		levels.append(_keep(_device.texture_create_shared_from_slice(RDTextureView.new(), tilted, 0, mip, 1, RenderingDevice.TEXTURE_SLICE_2D_ARRAY)))

	const BUFFER := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	const IMAGE := RenderingDevice.UNIFORM_TYPE_IMAGE
	_sets["spectrum"] = _keep(_device.uniform_set_create([_uniform(BUFFER, 0, start), _uniform(BUFFER, 1, numbers)], shaders["spectrum"], 0))
	_sets["evolve"] = _keep(_device.uniform_set_create([_uniform(BUFFER, 0, start), _uniform(BUFFER, 1, lines)], shaders["evolve"], 0))
	_sets["fft"] = _keep(_device.uniform_set_create([_uniform(BUFFER, 0, lines)], shaders["fft"], 0))
	_sets["assemble"] = _keep(_device.uniform_set_create([_uniform(BUFFER, 0, lines), _uniform(BUFFER, 1, foam),
		_uniform(IMAGE, 2, moved), _uniform(IMAGE, 3, levels[0])], shaders["assemble"], 0))
	for mip in range(1, MIPS):
		_mip_sets.append(_keep(_device.uniform_set_create([_uniform(IMAGE, 0, levels[mip - 1]), _uniform(IMAGE, 1, levels[mip])], shaders["mips"], 0)))

	var list := _device.compute_list_begin()
	_run(list, "spectrum", _sets["spectrum"], PackedByteArray(), Vector3i(N / 8, N / 8, LAYERS))
	_device.compute_list_end()
	displacement.texture_rd_rid = moved
	slopes.texture_rd_rid = tilted
	ready = true


func _run(list: int, id: String, uniforms: RID, push: PackedByteArray, groups: Vector3i) -> void:
	_device.compute_list_bind_compute_pipeline(list, _pipelines[id])
	_device.compute_list_bind_uniform_set(list, uniforms, 0)
	if not push.is_empty():
		_device.compute_list_set_push_constant(list, push, push.size())
	_device.compute_list_dispatch(list, groups.x, groups.y, groups.z)
	_device.compute_list_add_barrier(list)


func _step(time: float, delta: float, gain: Vector3, first: int = 0, count: int = LAYERS) -> void:
	_device.capture_timestamp("ocean_start")
	var list := _device.compute_list_begin()
	var push := PackedFloat32Array(OceanWaves.LENGTHS + [time, gain.x, gain.z, OceanWaves.PERIOD, OceanWaves.CHOP, gain.y]).to_byte_array()
	push.append_array(PackedInt32Array([first, 0]).to_byte_array())
	_run(list, "evolve", _sets["evolve"], push, Vector3i(N / 8, N / 8, count))
	_run(list, "fft", _sets["fft"], PackedInt32Array([0, first, 0, 0]).to_byte_array(), Vector3i(N, count * 2, 1))
	_run(list, "fft", _sets["fft"], PackedInt32Array([1, first, 0, 0]).to_byte_array(), Vector3i(N, count * 2, 1))
	# Foam: the Jacobian under which each cascade breaks, seconds, how fast it fades, and gain.
	push = PackedFloat32Array([0.0, 0.81, 0.72, -9.0, delta, 0.38, 3.0]).to_byte_array()
	push.append_array(PackedInt32Array([first]).to_byte_array())
	_run(list, "assemble", _sets["assemble"], push, Vector3i(N / 8, N / 8, count))
	for mip in range(1, MIPS):
		var size := N >> mip
		_run(list, "mips", _mip_sets[mip - 1], PackedInt32Array([size, first, 0, 0]).to_byte_array(), Vector3i(ceili(size / 8.0), ceili(size / 8.0), count))
	_device.compute_list_end()
	_device.capture_timestamp("ocean_end")
