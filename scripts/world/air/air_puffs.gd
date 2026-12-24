class_name AirPuffs
extends Node3D

## Wisps of steam at two exhaust pipes abaft the funnels, and breath in the freezing night.
## All are drawn as one batch. The places of the steam are an estimate.

## Tops of exhaust pipes, from tools/blender/build_ship_detail.py.
const STEAM: Array[Vector3] = [Vector3(0.42, 40.8, -53.75), Vector3(-0.42, 40.8, 16.65)]
const STEAM_WIND := 4.6
const DECK_WIND := 1.1 ## m/s aft on deck, behind rails and houses.
const REACH := 16.0 ## m from the camera to the farthest breath
const ROOM := 160 ## puffs at one time
const CALM_SPEED := 0.2
## Puffs of steam in a second for each GraphicsQuality level.
const STEAM_RATE: Array[float] = [3.0, 6.0, 9.0, 9.0]

var batch := MultiMeshInstance3D.new()
var clock := 0.0
var night := 0.0
## Breaths so far, for tests.
var breaths := 0
var own_breaths := 0
var _look := ShaderMaterial.new()
var _next := 0
var _steam_due: Array[float] = [0.0, 0.0]
var _due: Dictionary = {} # Person: time of the next breath
var _own_due := 3.0
var _found_at := -1.0
var _near: Array[Person] = []


func _ready() -> void:
	name = "AirPuffs"
	_look.shader = preload("res://assets/materials/air_puff.gdshader")
	_look.set_shader_parameter("puffs", preload("res://assets/textures/air_puffs.png"))
	_look.set_shader_parameter("wind", DECK_WIND)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	many.instance_count = ROOM
	for i in ROOM:
		many.set_instance_transform(i, Transform3D(Vector3(-100, 1, 0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO))
	many.custom_aabb = AABB(Vector3(-20, 0, -140), Vector3(40, 60, 290))
	batch.multimesh = many
	batch.material_override = _look
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	_find_night.call_deferred()


func _find_night() -> void:
	var atmosphere: Node = get_tree().root.find_child("AtmosphereController", true, false)
	if atmosphere:
		atmosphere.blend_changed.connect(_use_night)
		_use_night(atmosphere.night_blend)


func _use_night(t: float) -> void:
	night = t
	_look.set_shader_parameter("skylight", Vector3(0.42, 0.50, 0.60).lerp(Vector3(0.010, 0.012, 0.014), t))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var still: bool = GameState.is_reduced_motion()
	clock += minf(delta, 0.1) * (CALM_SPEED if still else 1.0)
	_look.set_shader_parameter("now", clock)
	for i in STEAM.size():
		if clock >= _steam_due[i]:
			# It comes in slow waves, and now and then stops.
			var push := 0.5 + 0.5 * sin(clock * 0.31 + i * 2.6) * sin(clock * 0.117 + i)
			_steam_due[i] = clock + randf_range(0.7, 1.3) / STEAM_RATE[GraphicsQuality.level]
			if push > 0.22:
				var way := Vector3(randf_range(-0.4, 0.4), 4.2 * push + randf_range(0.0, 0.8), 0.6 - STEAM_WIND * 0.2)
				_add(STEAM[i], way + Vector3(0, 0, STEAM_WIND - DECK_WIND), 1.5 + 1.5 * push, 0.22, 2.3, 0.42 * push)
	if night < 0.5:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if clock - _found_at > 0.5 or clock < _found_at:
		_found_at = clock
		_near = find_breathers(camera.global_position)
	for person in _near:
		if is_instance_valid(person) and clock >= float(_due.get(person, 0.0)):
			_breathe(person)
	if still:
		return
	if clock >= _own_due:
		_own_due = clock + randf_range(7.0, 13.0)
		if camera.get_parent() is Node and _is_visitor(camera):
			own_breaths += 1
			var ahead := -camera.global_basis.z
			_exhale(camera.global_position + ahead * 0.30 + Vector3.DOWN * 0.16, ahead, 0.075)


func _is_visitor(camera: Camera3D) -> bool:
	var visitor := get_tree().get_first_node_in_group(&"player")
	return visitor != null and visitor.is_ancestor_of(camera)


## People on the open decks close enough for their breath to be seen.
func find_breathers(eye: Vector3) -> Array[Person]:
	var found: Array[Person] = []
	var all := get_tree().get_nodes_in_group(&"person")
	for person: Person in all:
		if person.render_layer == 1 and person.is_visible_in_tree() and person.global_position.distance_to(eye) < REACH:
			found.append(person)
			if person not in _due:
				# Nobody breathes in step.
				_due[person] = clock + randf_range(0.0, 4.0)
	for person: Variant in _due.keys():
		if not is_instance_valid(person) or person not in found:
			_due.erase(person)
	return found


func _breathe(person: Person) -> void:
	_due[person] = clock + randf_range(3.4, 4.8)
	var bones := person.find_child("Skeleton3D", true, false) as Skeleton3D
	var head := bones.find_bone("head") if bones else -1
	if head < 0:
		return
	breaths += 1
	var rest := bones.get_bone_global_rest(head).basis
	var turned := bones.global_basis.orthonormalized() * bones.get_bone_global_pose(head).basis.orthonormalized() * rest.orthonormalized().inverse()
	var ahead := turned * Vector3.BACK
	var mouth := bones.global_transform * bones.get_bone_global_pose(head).origin + turned * Vector3(0, 0.035, 0.13)
	_exhale(mouth, ahead, 0.20)


func _exhale(mouth: Vector3, ahead: Vector3, cover: float) -> void:
	for i in 4:
		var way := ahead * randf_range(0.7, 1.0) + Vector3(randf_range(-0.08, 0.08), randf_range(-0.10, 0.08), randf_range(-0.08, 0.08))
		_add(mouth, way, randf_range(1.3, 2.1), 0.06, randf_range(0.34, 0.5), cover * (1.0 - 0.15 * i), i * 0.16)


func _add(at: Vector3, way: Vector3, life: float, first: float, last: float, cover: float, wait := 0.0) -> void:
	batch.multimesh.set_instance_transform(_next, Transform3D(Vector3(clock + wait, life, first), way, Vector3(randf(), cover, last), at))
	_next = (_next + 1) % ROOM
