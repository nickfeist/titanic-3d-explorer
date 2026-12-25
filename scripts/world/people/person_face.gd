class_name PersonFace
extends RefCounted

## The small life of a person seen from close by: blinks, eyes that move in small steps, a
## glance at a visitor, a mouth that moves in talk, fingers that are never quite still. It
## turns bones after the clip has set them, and tells person.gdshader about the eyes.
## Person asks for it only within FAR metres, and never at the LOW quality.

const FACES := "res://assets/models/people/close/faces.json"
const FAR := 6.0
## A visitor this close may be noticed.
const NOTICE := 4.0
## Limits in radians. Together they are the farthest that anyone looks round.
const HEAD := Vector2(0.56, 0.22)
const EYES := Vector2(0.40, 0.22)
## Share of the way that the head takes. The eyes do the rest.
const HEAD_SHARE := 0.55
const NECK_SHARE := 0.35
## Seconds that the head follows after the eyes.
const HEAD_LATE := 0.30
## Shortest and longest: before noticing, looking, and minding their own business again.
const BEFORE := Vector2(0.4, 1.5)
const LOOKING := Vector2(1.3, 2.7)
const AFTER := Vector2(14.0, 32.0)
const BETWEEN_BLINKS := Vector2(1.6, 6.8)
const SHUTTING := 0.07
const OPENING := 0.15
## Readers and people at work do not look up.
const LOOK_UP := [&"stand", &"talk", &"sit", &"lean_rail", &"walk"]
## How many of ten people take notice at all.
const CURIOUS := 6
const EYE_SPEED := 8.0
const TURN := 2.7 ## Larger is quicker
const FINGERS := ["index_01_", "middle_01_", "ring_01_", "thumb_02_"]

static var _faces: Dictionary = {}

var curious := false
## Turn of the head and of the eyes, right and up, in radians.
var head := Vector2.ZERO
var eyes := Vector2.ZERO
var shut := 0.0 ## 1 when the lids are closed
var mouth := 0.0
## Whether they are looking at the visitor.
var looking := false

var _person: Person
var _skeleton: Skeleton3D
var _head: int
var _neck: int
var _rest: Transform3D # From the model at rest to the head's bone
var _between: Vector3 # Between the eyes, at rest
var _dice := RandomNumberGenerator.new()
var _clock := 0.0
var _speed := Vector2.ZERO
var _wander := Vector2.ZERO
var _next_step := 0.0
var _next_blink := 0.0
var _blink_from := -1.0
var _again := false
var _wait := 0.0
var _looked := 0.0
var _sight_in := 0.0
var _sight := false
var _kept: Dictionary = {} # Bone to its pose before we turned it


static func about(figure: String) -> Dictionary:
	if _faces.is_empty():
		_faces = (load(FACES) as JSON).data # As a resource, so that exports include it
	return _faces.get(figure, {})


func _init(person: Person, skeleton: Skeleton3D, number: int) -> void:
	_person = person
	_skeleton = skeleton
	_dice.seed = hash([person.figure, number, snappedf(person.phase, 0.01)])
	_head = skeleton.find_bone("head")
	_neck = skeleton.find_bone("neck_01")
	_rest = skeleton.get_bone_global_rest(_head).affine_inverse()
	var info := about(person.figure)
	var one: Array = info["eyes"][1]
	_between = Vector3(0, one[1], one[2])
	curious = _dice.randi_range(1, 10) <= CURIOUS
	_wait = _between_of(BEFORE)
	_next_blink = _dice.randf_range(0.2, BETWEEN_BLINKS.y)


func _between_of(limits: Vector2) -> float:
	return _dice.randf_range(limits.x, limits.y)


## Puts the bones back as the clip left them. The next frame of the clip may not set them all.
func restore() -> void:
	for bone: int in _kept:
		_skeleton.set_bone_pose_rotation(bone, _kept[bone])
	_kept.clear()


## Called after the clip has moved, with the seconds since the last time.
func live(delta: float, clip: StringName, still: bool) -> void:
	_clock += delta
	_blink(still)
	_mind(delta, clip, still)
	_talk(delta, clip, still)
	if not still and clip in [&"stand", &"sit"]:
		_fidget()
	if head.length_squared() > 1e-7:
		_turn(_neck, NECK_SHARE)
		_turn(_head, 1.0 - NECK_SHARE)


## The posed head, as a turn and shift of the head at rest.
func posed() -> Transform3D:
	return _skeleton.get_bone_global_pose(_head) * _rest


func show_on(mesh: MeshInstance3D) -> void:
	var back := posed().affine_inverse()
	var b := back.basis
	mesh.set_instance_shader_parameter(&"head_x", Vector4(b.x.x, b.y.x, b.z.x, back.origin.x))
	mesh.set_instance_shader_parameter(&"head_y", Vector4(b.x.y, b.y.y, b.z.y, back.origin.y))
	mesh.set_instance_shader_parameter(&"head_z", Vector4(b.x.z, b.y.z, b.z.z, back.origin.z))
	mesh.set_instance_shader_parameter(&"face", Vector4(eyes.x, eyes.y, shut, mouth))


static func hide_on(mesh: MeshInstance3D) -> void:
	mesh.set_instance_shader_parameter(&"head_x", Vector4.ZERO)


## Lids shut quickly and open more slowly, at uneven times, now and then twice.
func _blink(still: bool) -> void:
	if _blink_from < 0.0 and _clock >= _next_blink:
		_blink_from = _clock
		_again = not still and _dice.randf() < 0.14
	if _blink_from < 0.0:
		return
	var t := _clock - _blink_from
	shut = smoothstep(0.0, SHUTTING, t) * (1.0 - smoothstep(SHUTTING + 0.03, SHUTTING + 0.03 + OPENING, t))
	if t > SHUTTING + OPENING + 0.03:
		shut = 0.0
		_blink_from = -1.0
		_next_blink = _clock + (0.12 if _again else _between_of(BETWEEN_BLINKS))


## What the eyes and head are after.
func _mind(delta: float, clip: StringName, still: bool) -> void:
	var goal := Vector2.ZERO
	var head_goal := Vector2.ZERO
	if still or not clip in LOOK_UP or not curious:
		looking = false
	else:
		_notice(delta)
	if looking:
		var way := _way_to_visitor()
		_looked += delta
		if _looked > HEAD_LATE:
			head_goal = (way * HEAD_SHARE).clamp(-HEAD, HEAD)
		goal = way - head
	elif not still:
		if _clock >= _next_step:
			_next_step = _clock + _dice.randf_range(0.35, 2.6)
			_wander = Vector2(_dice.randf_range(-0.13, 0.13), _dice.randf_range(-0.06, 0.04))
			if clip == &"sit_read":
				_next_step = _clock + _dice.randf_range(0.22, 0.42)
				_wander = Vector2(fposmod(_clock * 0.11, 0.24) - 0.12, 0.0)
		goal = _wander
	if clip == &"sit_read" or clip == &"work":
		goal.y -= 0.16
	eyes = eyes.move_toward(goal.clamp(-EYES, EYES), delta * EYE_SPEED)
	if still:
		head = Vector2.ZERO
		_speed = Vector2.ZERO
		return
	# A spring without overshoot, in steps short enough to stay calm at low frame rates.
	var left := minf(delta, 0.5)
	while left > 0.0:
		var step := minf(left, 0.02)
		_speed += ((head_goal - head) * TURN * TURN - _speed * 2.0 * TURN) * step
		head += _speed * step
		left -= step
	head = head.clamp(-HEAD, HEAD)


func _notice(delta: float) -> void:
	var way := _way_to_visitor()
	_sight_in -= delta
	if way != Vector2.INF and _sight_in <= 0.0:
		_sight_in = 0.25
		_sight = _can_see()
	var there := way != Vector2.INF and _sight and absf(way.x) < HEAD.x + EYES.x and absf(way.y) < HEAD.y + EYES.y
	if looking:
		if not there or _looked > _until_away:
			looking = false
			_wait = _between_of(AFTER)
			_next_step = 0.0
		return
	if _wait > BEFORE.y or there:
		_wait -= delta
	if there and _wait <= 0.0:
		looking = true
		_looked = 0.0
		_until_away = _between_of(LOOKING)


var _until_away := 0.0


## Right and up from where the clip points the face, or INF when nobody is near.
func _way_to_visitor() -> Vector2:
	if _person._visitor_distance() > NOTICE:
		return Vector2.INF
	var to := posed().affine_inverse() * (_skeleton.global_transform.affine_inverse() * _visitor_eyes()) - _between
	return Vector2(atan2(to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _visitor_eyes() -> Vector3:
	var visitor := _person.get_tree().get_first_node_in_group(&"player") as Node3D
	var camera := visitor.get(&"camera") as Node3D
	return camera.global_position if camera else visitor.global_position + Vector3.UP * 1.6


func _can_see() -> bool:
	var from := _skeleton.global_transform * (posed() * _between)
	var ray := PhysicsRayQueryParameters3D.create(from, _visitor_eyes(), _person.render_layer)
	var skip: Array[RID] = [(_person.get_tree().get_first_node_in_group(&"player") as CollisionObject3D).get_rid()]
	if _person.body:
		skip.append(_person.body.get_rid())
	ray.exclude = skip
	return _person.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## People in talk speak by turns, a few syllables at a time.
func _talk(delta: float, clip: StringName, still: bool) -> void:
	var goal := 0.0
	if clip == &"talk" and not still:
		var mine := fposmod(Time.get_ticks_msec() * 0.001 / 9.0 + _person.phase * 0.31, 1.0) < 0.5
		if mine and sin(_clock * 1.7) > -0.55:
			goal = maxf(0.0, 0.45 + 0.35 * sin(_clock * 15.0) + 0.35 * sin(_clock * 9.3 + 1.0))
	mouth = move_toward(mouth, minf(goal, 1.0), delta * 9.0)


func _fidget() -> void:
	for side in 2:
		for i in FINGERS.size():
			var bone := _skeleton.find_bone(FINGERS[i] + ("l" if side == 0 else "r"))
			var t := _clock * (0.31 + 0.07 * i) + side * 2.1 + i * 0.6
			var bend := 0.05 * sin(t) * sin(t * 2.3 + 1.0)
			_keep(bone)
			_skeleton.set_bone_pose_rotation(bone, _kept[bone] * Quaternion(Vector3.RIGHT, bend))


func _keep(bone: int) -> void:
	if not _kept.has(bone):
		_kept[bone] = _skeleton.get_bone_pose_rotation(bone)


## Turns a bone by its share, about the upright of the body and the line between the ears.
func _turn(bone: int, share: float) -> void:
	_keep(bone)
	var pose := _skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var above := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var across := (posed().basis * Vector3.RIGHT).normalized()
	var turn := Basis(Vector3.UP, -head.x * share) * Basis(across, head.y * share)
	_skeleton.set_bone_pose_rotation(bone, (above.inverse() * turn * pose).get_rotation_quaternion())
