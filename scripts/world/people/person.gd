class_name Person
extends Node3D

## One person placed in a life scene: a figure from scenes/people/, playing one clip.
## They face -Z with the floor at y = 0. A seated person's hips are over the origin.
## People have no solid body here. Strollers never collide, and F18 adds colliders for others.

const FIGURES := "res://assets/models/people/people.json"
## Metres at which the next, simpler model takes over, and the last one goes.
const DISTANCES := [6.0, 18.0, 110.0]
const OVERLAP := 0.6
## Beyond this, the skeleton moves less often.
const FAR_MOTION := 25.0
const FOOT_SHADE := 0.8
const SHADOW := "res://assets/models/people/contact_shadow.png"

## Name of the model and textures in assets/models/people/.
@export var figure: String = "woman"
@export var clip: StringName = &"stand"
## 1 on deck, 2 in a room.
@export_flags_3d_render var render_layer: int = 1
@export_enum("both", "day", "night") var time_of_day: String = "both"
## A Path3D to stroll along. Only the `walk` clip moves along it.
@export var path: NodePath
## Seconds into the clip at the start, so that neighbours do not move together.
@export var phase: float = 0.0
@export var tint := Color.WHITE

static var _info: Dictionary = {}

var player: AnimationPlayer
var travelled := 0.0
var _meshes: Array[MeshInstance3D] = []
var _tools: Array[MeshInstance3D] = []
var _shadow: Decal
var _feet: Array[Decal] = []
var _skeleton: Skeleton3D
var _track: Path3D
var _still := false
var _seen := true
var _owed := 0.0


static func info(name_of: String) -> Dictionary:
	if _info.is_empty():
		_info = (load(FIGURES) as JSON).data # As a resource, so that exports include it
	return _info.get(name_of, {})


func _init() -> void:
	add_to_group(&"own_materials")
	add_to_group(&"person")


func _ready() -> void:
	player = find_child("AnimationPlayer", true, false)
	_skeleton = find_child("Skeleton3D", true, false)
	_track = get_node_or_null(path) as Path3D
	travelled = phase * float(_clip_info(&"walk").get("speed", 0.0))
	_dress()
	_ground()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	GameState.settings_changed.connect(_choose)
	GameState.lighting_changed.connect(func(_night: bool) -> void: _show_for_time())
	var watch := VisibleOnScreenNotifier3D.new()
	watch.layers = render_layer
	watch.aabb = AABB(Vector3(-0.8, 0, -1.3), Vector3(1.6, 1.95, 2.1))
	watch.screen_entered.connect(func() -> void: _seen = true)
	watch.screen_exited.connect(func() -> void: _seen = false)
	add_child(watch)
	_show_for_time()
	_choose()


func _clip_info(which: StringName) -> Dictionary:
	return info(figure).get("clips", {}).get(String(which), {})


func _dress() -> void:
	var mat := PeopleLight.material(figure, PeopleLight.lighting_for(self) if render_layer & 2 else null)
	if tint != Color.WHITE:
		mat = mat.duplicate()
		mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.layers = render_layer
		mesh.material_override = mat
		# Bounds of the resting pose. Every clip stays inside them.
		mesh.custom_aabb = AABB(Vector3(-0.8, -0.05, -1.4), Vector3(1.6, 2.0, 2.3))
		if "Tool" in mesh.name:
			_tools.append(mesh)
			mesh.visibility_range_end = DISTANCES[1]
			continue
		_meshes.append(mesh)
		var level := int(String(mesh.name).get_slice("LOD", 1).left(1))
		mesh.visibility_range_begin = 0.0 if level == 0 else DISTANCES[level - 1]
		mesh.visibility_range_begin_margin = 0.0 if level == 0 else OVERLAP
		mesh.visibility_range_end = DISTANCES[level]
		mesh.visibility_range_end_margin = OVERLAP
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


## A soft patch of shade under the body, and a tighter one under each boot. Baked rooms
## have no lamp shadows, and without this people seem to float.
func _ground() -> void:
	_shadow = _patch(Vector3(1.30, 0.5, 1.15), 0.60 if _skeleton.find_bone("skirt_a00") >= 0 else 0.42)
	if _skeleton.find_bone("skirt_a00") < 0:
		for side in 2:
			_feet.append(_patch(Vector3(0.27, 0.5, 0.50), FOOT_SHADE))


func _patch(size: Vector3, strength: float) -> Decal:
	var patch := Decal.new()
	patch.texture_albedo = load(SHADOW)
	patch.size = size
	patch.modulate = Color(0, 0, 0, strength)
	patch.cull_mask = render_layer
	patch.layers = render_layer # What sees the decal, as well as what it falls on
	patch.normal_fade = 0.7 # Floors only, not the boots or skirt
	patch.upper_fade = 0.05 # The drawn floor can be a few centimetres off the collider
	patch.lower_fade = 0.05
	patch.distance_fade_enabled = true
	patch.distance_fade_begin = 24.0
	patch.distance_fade_length = 6.0
	add_child(patch)
	return patch


func _show_for_time() -> void:
	visible = time_of_day == "both" or (time_of_day == "night") == GameState.is_night


## Reduced motion keeps people in place, with only slight movement.
func _choose() -> void:
	_still = GameState.is_reduced_motion()
	var now := clip
	if _still and clip in [&"walk", &"work"]:
		now = &"stand"
	if not player.has_animation(now):
		push_warning("%s has no clip '%s'" % [figure, now])
		now = &"stand"
	player.get_animation(now).loop_mode = Animation.LOOP_LINEAR
	if player.current_animation != now:
		player.play(now)
		player.seek(fposmod(phase, player.current_animation_length), true)
	for tool in _tools:
		tool.visible = now == &"work"
	_step(0.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _track and clip == &"walk" and not _still:
		travelled += delta * float(_clip_info(&"walk").get("speed", 0.0))
	if not _seen:
		_owed += delta # Nobody is looking. Catch up when they do.
		return
	var camera := get_viewport().get_camera_3d()
	_owed += delta
	if camera and camera.global_position.distance_squared_to(global_position) > FAR_MOTION * FAR_MOTION and _owed < 0.05:
		return
	_step(_owed)
	_owed = 0.0


func _step(delta: float) -> void:
	player.advance(delta * (0.4 if _still else 1.0))
	if _track and clip == &"walk":
		_stroll()
	for side in _feet.size():
		var bone := _skeleton.find_bone(["foot_l", "foot_r"][side])
		var ball := _skeleton.find_bone(["ball_l", "ball_r"][side])
		var to_me := global_transform.affine_inverse() * _skeleton.global_transform
		var ankle := to_me * _skeleton.get_bone_global_pose(bone).origin
		var toe := to_me * _skeleton.get_bone_global_pose(ball).origin
		var patch := _feet[side]
		patch.position = Vector3((ankle.x + toe.x) * 0.5, 0.0, (ankle.z + toe.z) * 0.5)
		patch.rotation.y = atan2(ankle.x - toe.x, ankle.z - toe.z)
		patch.modulate.a = FOOT_SHADE * clampf(1.0 - (minf(ankle.y - 0.10, toe.y) - 0.01) * 9.0, 0.15, 1.0)


func _stroll() -> void:
	var curve := _track.curve
	var length := curve.get_baked_length()
	if length < 0.1:
		return
	var at := fposmod(travelled, length)
	var here := curve.sample_baked(at, true)
	var ahead := curve.sample_baked(fposmod(at + 0.25, length), true)
	global_position = _track.to_global(here)
	var way := (_track.to_global(ahead) - global_position) * Vector3(1, 0, 1)
	if way.length_squared() > 1e-5:
		global_basis = Basis.looking_at(way.normalized())
