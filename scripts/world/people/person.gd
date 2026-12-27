class_name Person
extends Node3D

## One person placed in a life scene: a figure from scenes/people/, playing one clip.
## They face -Z with the floor at y = 0. A seated person's hips are over the origin.
##
## Standing and seated people are solid. Someone with the clip `walk` and a path is not, so
## that they can never trap a visitor: they wait when one comes near. Check every life scene
## with check_people() in tests/fixtures/people_checks.gd.

const FIGURES := "res://assets/models/people/people.json"
## Metres at which the next, simpler model takes over, and the last one goes.
const DISTANCES := [6.0, 18.0, 110.0]
## A model is kept this much farther, or nearer, than its limit, so that it does not flicker.
const KEEP := 0.3
## Seconds for the old model to fade away in front of the new one. This goes by time and not
## by distance: a visitor who stopped half way would see both, with a blotchy skirt.
const SWAP := 0.25
## The last model fades away over this distance on each side of its limit.
const LAST_BLEND := 12.0
## [distance from the camera, seconds between movements]. Closer people move every frame.
const SLOWER := [[60.0, 0.12], [25.0, 0.05]]
## Walkers out of view only change place, this often, so that they are never found too far on.
const UNSEEN_STEP := 0.25
## Shades of copies of one figure: cloth, hair, skin, and the width of the jaw. The first is
## as painted. Uniforms keep their cloth.
const LOOKS := [Vector4.ZERO, Vector4(-0.34, 0.75, -0.05, 0.05), Vector4(0.24, -0.42, 0.05, -0.05), Vector4(-0.12, 0.35, -0.10, -0.03), Vector4(0.10, -0.25, 0.03, 0.04)]
const UNIFORMED := ["steward", "officer"]
## Clips of standing and sitting people run a little faster or slower than each other's.
const OWN_TIME := 0.07
const FOOT_SHADE := 0.8
const SHADOW := "res://assets/models/people/contact_shadow.png"

## Used while a figure has no clip of that name. Someone told to sit is never left standing
## in a chair: if they cannot sit at all, they are not shown.
const INSTEAD := {&"talk": &"stand", &"lean_rail": &"stand", &"work": &"stand", &"walk": &"stand", &"sit_read": &"sit", &"sit": &"sit_read"}
const SEATED := [&"sit", &"sit_read"]
## Too lively for reduced motion.
const LIVELY := [&"walk", &"work", &"talk"]

## A walker waits for a visitor this close, and goes on when they are farther than the second.
const WAIT_WITHIN := 1.2
const WAIT_UNTIL := 1.6
## Share of full walking speed gained or lost in a second.
const PACE_CHANGE := 2.5
## Below this pace they come to a stand instead of taking ever slower steps.
const SHUFFLE := 0.35
## A visitor can walk through a walker, who is away while nearer than the first distance and
## back beyond the second. Nobody stays half faded in a visitor's face.
const THROUGH := Vector2(0.65, 0.85)
const THROUGH_FADE := 0.15
## Seconds for one set of people to fade out, and then for the next to fade in.
const FADE := 0.7
## Nobody appears this close to a visitor, or they could be shut in a corner.
const ROOM_TO_ARRIVE := 1.5
const FLOOR_REACH := 0.25

## Name of the model and textures in assets/models/people/.
@export var figure: String = "woman"
@export var clip: StringName = &"stand"
## 1 on deck, 2 in a room. Their solid body is on the physics layer of the same number.
@export_flags_3d_render var render_layer: int = 1
@export_enum("both", "day", "night") var time_of_day: String = "both"
## A Path3D to stroll along. Only the `walk` clip moves along it.
@export var path: NodePath
## Seconds into the clip at the start, so that neighbours do not move together.
@export var phase: float = 0.0
@export var tint := Color.WHITE
## Moves a standing person up or down onto the floor, if it is within 0.25 m.
@export var find_floor := true

static var _info: Dictionary = {}
static var _told: Dictionary = {} # Missing clips already warned about

var player: AnimationPlayer
## Metres walked along the path.
var travelled := 0.0
## Whether this person belongs to the present time of day and has arrived.
var here := false
## Share of full walking speed, from 0 to 1.
var pace := 1.0
## Solid body, or null for a walker.
var body: StaticBody3D
var _meshes: Array[MeshInstance3D] = []
var _tools: Array[MeshInstance3D] = []
var _shadow: Decal
var _feet: Array[Decal] = []
var _foot_bones: Array[Vector2i] = []
var _skeleton: Skeleton3D
var _track: Path3D
var _round: Stroll
var _solid_for := &""
var _still := false
var _seen := true
var _owed := 0.0
var _waiting := false
var _passed := false # The visitor is walking through
var _presence := 1.0 # Below 0 while the people of the other time of day fade out
var _shown := 1.0
var _tries := 60
var _level := -1 # Of the model shown, or -1 before the first
var _old_level := -1
var _face: PersonFace
var _face_on := -1 # The model that shows the face, or -1
var _own_rate := 1.0
var _swap := 0.0 # What is left of the old model


static func info(name_of: String) -> Dictionary:
	if _info.is_empty():
		_info = (load(FIGURES) as JSON).data # As a resource, so that exports include it
	return _info.get(name_of, {})


## The floor within `reach` above or below a place, or Vector3.INF. People are not a floor.
static func floor_under(node: Node3D, place: Vector3, reach: float, layer: int) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * reach, place + Vector3.DOWN * reach, layer)
	var skip: Array[RID] = []
	for person: Person in node.get_tree().get_nodes_in_group(&"person"):
		if person.body:
			skip.append(person.body.get_rid())
	var visitor := node.get_tree().get_first_node_in_group(&"player") as CollisionObject3D
	if visitor:
		skip.append(visitor.get_rid())
	ray.exclude = skip
	var hit := node.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"] if hit else Vector3.INF


func _init() -> void:
	add_to_group(&"own_materials")
	add_to_group(&"person")


func _ready() -> void:
	player = find_child("AnimationPlayer", true, false)
	_skeleton = find_child("Skeleton3D", true, false)
	_track = get_node_or_null(path) as Path3D
	travelled = phase * float(_clip_info(&"walk").get("speed", 0.0))
	var number := _copy_number()
	_own_rate = 1.0 + OWN_TIME * (fposmod(number * 0.618 + phase * 0.37, 1.0) * 2.0 - 1.0)
	_dress()
	_vary(number)
	if not PersonFace.about(figure).is_empty():
		_face = PersonFace.new(self, _skeleton, number)
	_ground()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	GameState.settings_changed.connect(_choose)
	GraphicsQuality.level_changed.connect(func(_level_now: int) -> void: _tune())
	var watch := VisibleOnScreenNotifier3D.new()
	watch.layers = render_layer
	watch.aabb = AABB(Vector3(-0.8, 0, -1.3), Vector3(1.6, 1.95, 2.1))
	watch.screen_entered.connect(func() -> void: _seen = true)
	watch.screen_exited.connect(func() -> void: _seen = false)
	add_child(watch)
	_show_for_time()
	_choose()


func _exit_tree() -> void:
	if _round:
		_round.walkers.erase(self)


func _enter_tree() -> void:
	if is_node_ready():
		_join_stroll()
		_choose.call_deferred() # Settings may have changed while the room was away.


func _clip_info(which: StringName) -> Dictionary:
	return info(figure).get("clips", {}).get(String(which), {})


## The clip that this figure can play for `which`, or an empty name.
func playable(which: StringName) -> StringName:
	if player.has_animation(which):
		return which
	var other: StringName = INSTEAD.get(which, &"")
	return other if other and player.has_animation(other) else &""


func is_walker() -> bool:
	return clip == &"walk"


## The round this person walks, or null.
func get_stroll() -> Stroll:
	return _round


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
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if "Tool" in mesh.name:
			_tools.append(mesh)
			mesh.visibility_range_end = DISTANCES[1]
			mesh.visibility_range_end_margin = KEEP
			continue
		_meshes.append(mesh)
		mesh.visibility_range_end = DISTANCES[-1]
		mesh.visibility_range_end_margin = LAST_BLEND
	_meshes.sort_custom(func(a: Node, b: Node) -> bool: return _level_of(a) < _level_of(b))
	_pick_model(0.0, INF)


## How many of this figure came before, in the same life scene.
func _copy_number() -> int:
	var number := 0
	for other: Person in get_tree().get_nodes_in_group(&"person"):
		if other == self:
			break
		if other.figure == figure and other.get_parent() == get_parent():
			number += 1
	return number


## Two copies of a figure in one place differ in cloth, hair, skin and jaw.
func _vary(number: int) -> void:
	var own: Vector4 = LOOKS[number % LOOKS.size()]
	if figure in UNIFORMED:
		own.x = 0.0
	for mesh in _meshes:
		mesh.set_instance_shader_parameter(&"looks", own)


func _tune() -> void:
	if not _meshes.is_empty():
		PeopleLight.tune(_meshes[0].material_override)


func _level_of(mesh: Node) -> int:
	return int(String(mesh.name).get_slice("LOD", 1).left(1))


## Shows the model for this distance. The old one fades out in front of the new one, which is
## whole from the start, so nobody turns glassy.
func _pick_model(far: float, delta: float) -> void:
	var level := maxi(_level, 0)
	while level < _meshes.size() - 1 and far > DISTANCES[level] + KEEP:
		level += 1
	while level > 0 and far < DISTANCES[level - 1] - KEEP:
		level -= 1
	if level != _level:
		_old_level = _level
		_swap = 1.0
		_level = level
	elif _swap <= 0.0:
		return
	_swap = maxf(_swap - delta / SWAP, 0.0)
	for i in _meshes.size():
		_meshes[i].visible = i == _level or i == _old_level and _swap > 0.0
	_set_transparency()


func _set_transparency() -> void:
	for i in _meshes.size():
		_meshes[i].transparency = 1.0 - _shown * (_swap if i == _old_level and i != _level else 1.0)
	for tool in _tools:
		tool.transparency = 1.0 - _shown


## A soft patch of shade under the body, and a tighter one under each boot. Baked rooms
## have no lamp shadows, and without this people seem to float.
func _ground() -> void:
	_shadow = _patch(Vector3(1.30, 0.5, 1.15), 0.60 if _skeleton.find_bone("skirt_a00") >= 0 else 0.42)
	if _skeleton.find_bone("skirt_a00") < 0:
		for side in ["l", "r"]:
			_feet.append(_patch(Vector3(0.27, 0.5, 0.50), FOOT_SHADE))
			_foot_bones.append(Vector2i(_skeleton.find_bone("foot_" + side), _skeleton.find_bone("ball_" + side)))


func _patch(size: Vector3, strength: float) -> Decal:
	var patch := Decal.new()
	patch.texture_albedo = load(SHADOW)
	patch.size = size
	patch.modulate = Color(0, 0, 0, strength)
	patch.set_meta(&"strength", strength)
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


# --- Day and evening ---


func _belongs() -> bool:
	var now := time_of_day == "both" or (time_of_day == "night") == GameState.is_night
	return now and playable(clip) != &""


## Puts the right people in place at once.
func _show_for_time() -> void:
	here = _belongs()
	_presence = 1.0 if here else 0.0
	_appear()


func _appear() -> void:
	visible = _presence > 0.0
	if body:
		for shape: CollisionShape3D in body.get_children():
			shape.disabled = not here
	_fade_to(clampf(_presence, 0.0, 1.0))


## Watches the time itself, so that a loaded save counts as well as a night change.
func _keep_time(delta: float) -> void:
	var due := _belongs()
	if due != here:
		if due and _visitor_distance() < ROOM_TO_ARRIVE:
			return
		here = due
		if GameState.is_reduced_motion() or not _in_view():
			_show_for_time()
			return
		if here:
			_presence -= 1.0
		_appear()
	if _presence != (1.0 if here else 0.0):
		_presence = move_toward(_presence, 1.0 if here else 0.0, delta / FADE)
		_appear()


## Whether any camera could see this person if they were there. Walls are not considered.
func _in_view() -> bool:
	var parent := get_parent() as Node3D
	var camera := get_viewport().get_camera_3d()
	if camera == null or (parent and not parent.is_visible_in_tree()):
		return false
	var side := camera.global_basis.x * 0.6
	var middle := global_position + Vector3.UP
	return camera.global_position.distance_to(middle) < DISTANCES[-1] + LAST_BLEND and [middle, middle + side, middle - side, middle + Vector3.UP * 0.8, global_position].any(camera.is_position_in_frustum)


func _fade_to(share: float) -> void:
	if is_equal_approx(share, _shown):
		return
	_shown = share
	_set_transparency()
	for patch: Decal in [_shadow] + _feet:
		patch.modulate.a = float(patch.get_meta(&"strength")) * share


# --- Bodies ---


## Shapes are a little slimmer than the figure, so that visitors are not held up.
func _make_solid() -> void:
	if _solid_for == clip:
		return
	_solid_for = clip
	if body:
		remove_child(body)
		body.queue_free()
		body = null
	if is_walker():
		return
	var height := float(info(figure).get("height", 1.75))
	var size := height / 1.75
	body = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = render_layer
	body.collision_mask = 0
	if clip in SEATED:
		var trunk := CapsuleShape3D.new()
		trunk.radius = 0.2 * size
		trunk.height = 0.455 + 0.50 * height
		_add_shape(trunk, Vector3(0, trunk.height * 0.5, 0))
		var legs := BoxShape3D.new()
		legs.size = Vector3(0.42, 0.60, 0.50 * size)
		_add_shape(legs, Vector3(0, 0.30, -0.25 * size))
	else:
		var whole := CapsuleShape3D.new()
		whole.radius = (0.30 if clip == &"work" else 0.24) * clampf(size, 0.7, 1.0)
		whole.height = height
		_add_shape(whole, Vector3(0, height * 0.5, 0))
	add_child(body)


func _add_shape(shape: Shape3D, at: Vector3) -> void:
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = at
	holder.disabled = not here
	body.add_child(holder)


func _visitor_distance() -> float:
	var visitor := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if visitor == null or visitor.collision_layer & render_layer == 0:
		return INF # In a room, while this person is on deck
	var away := visitor.global_position - global_position
	return Vector2(away.x, away.z).length() if absf(away.y) < 1.5 else INF


# --- Movement ---


## Reduced motion keeps people in place, with only slight movement.
func _choose() -> void:
	if not is_inside_tree():
		return # In a room that has just been left
	_still = GameState.is_reduced_motion()
	_tune()
	_make_solid()
	_join_stroll()
	var now := playable(clip)
	if now != clip and not _told.has([figure, clip]):
		_told[[figure, clip]] = true
		push_warning("%s has no clip '%s'%s" % [figure, clip, ", so '%s' is used" % now if now else " and is not shown"])
	if now == &"":
		_show_for_time()
		now = player.get_animation_list()[0]
	if _still and now in LIVELY or is_walker() and _waiting:
		now = &"stand"
	if is_walker() and not _waiting:
		pace = 1.0
	if player.current_animation != now:
		_play(now)
		player.seek(fposmod(phase, player.current_animation_length), true)
	for tool in _tools:
		# "Tool" is held at work, and "Tool_sit_read" while reading.
		var held_in := String(tool.name).get_slice("Tool", 1).trim_prefix("_")
		tool.visible = now == (StringName(held_in) if INSTEAD.has(StringName(held_in)) else &"work")
	_step(0.0)


func _play(which: StringName, blend := 0.0) -> void:
	player.get_animation(which).loop_mode = Animation.LOOP_LINEAR
	player.play(which, blend)


func _join_stroll() -> void:
	if _round:
		_round.walkers.erase(self)
	_round = Stroll.along(_track) if is_walker() and is_instance_valid(_track) else null
	if _round:
		_round.walkers.append(self)


func _process(delta: float) -> void:
	_keep_time(delta)
	if not is_visible_in_tree():
		return
	if _round and _presence >= 1.0:
		_passed = _visitor_distance() < (THROUGH.y if _passed else THROUGH.x)
		_fade_to(move_toward(_shown, 0.0 if _passed else 1.0, delta / THROUGH_FADE))
	_owed += delta
	if not _seen:
		# Nobody is looking, so the body rests. A walker only changes place.
		_level = -1
		if _round and _owed >= UNSEEN_STEP:
			_walk(_owed)
			_place()
			_owed = 0.0
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		var far := camera.global_position.distance_to(global_position + Vector3.UP)
		_pick_model(far, delta if _level >= 0 else INF)
		for limit: Array in SLOWER:
			if far > limit[0]:
				if _owed < limit[1]:
					return
				break
	if _round:
		_walk(_owed)
	_step(_owed)
	_owed = 0.0


## Moves a walker on, unless a visitor or another walker is in the way.
func _walk(delta: float) -> void:
	var speed := float(_clip_info(&"walk").get("speed", 0.0)) if player.has_animation(&"walk") else 0.0
	if _still or speed <= 0.0:
		return
	var visitor := _visitor_distance()
	_waiting = visitor < (WAIT_UNTIL if _waiting else WAIT_WITHIN)
	var want := 0.0 if _waiting else 1.0
	var ahead := _round.next_ahead(self)
	if ahead[0] < 1.5 and not _waiting:
		var other: Person = ahead[1]
		var theirs := other.pace * float(other._clip_info(&"walk").get("speed", speed))
		want = 0.0 if ahead[0] < 0.9 else minf(1.0, theirs / speed)
	var before := pace
	pace = move_toward(pace, want, delta * PACE_CHANGE)
	travelled += delta * speed * (before + pace) * 0.5
	if pace < SHUFFLE and want < SHUFFLE:
		if player.current_animation != &"stand":
			_play(&"stand", 0.4)
	elif player.current_animation != &"walk":
		_play(&"walk", 0.4)


func _place() -> void:
	global_position = _round.at(travelled)
	var way := _round.way(travelled)
	if way.length_squared() > 0.5:
		global_basis = Basis.looking_at(way)


## Decks slope and scenes are placed by eye, so standing people look for the floor.
func _settle() -> void:
	if _tries <= 0 or not find_floor or is_walker() or clip in SEATED:
		return
	_tries -= 1
	var hit := floor_under(self, global_position, FLOOR_REACH, render_layer)
	if hit != Vector3.INF:
		global_position.y = hit.y
		_tries = 0


## The face is alive only on the closest model, and near enough to be seen.
func _live(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var near := _face != null and _level == 0 and camera != null and GraphicsQuality.level > GraphicsQuality.LOW \
		and camera.global_position.distance_to(global_position + Vector3.UP) < PersonFace.FAR + KEEP
	if near:
		_face.live(delta, player.current_animation, _still)
		_face.show_on(_meshes[0])
		_face_on = 0
	elif _face_on >= 0:
		PersonFace.hide_on(_meshes[_face_on])
		_face_on = -1


## The body can skip frames out of view. Sound still follows its work cycle.
func work_time() -> float:
	if player.current_animation != &"work":
		return -1.0
	return fposmod(player.current_animation_position + _owed * _own_rate, player.current_animation_length)


func _step(delta: float) -> void:
	# Steps are as slow as the walk, so that feet do not slide.
	var rate := 0.4 if _still else 1.0
	if player.current_animation == &"walk" and not _still:
		rate = maxf(pace, SHUFFLE)
	else:
		rate *= _own_rate
	if _face:
		_face.restore()
	player.advance(delta * rate)
	_live(delta)
	if delta > 0.0:
		_settle()
	if _round:
		_place()
	if _feet.is_empty():
		return
	var to_me := global_transform.affine_inverse() * _skeleton.global_transform
	for side in _feet.size():
		var ankle := to_me * _skeleton.get_bone_global_pose(_foot_bones[side].x).origin
		var toe := to_me * _skeleton.get_bone_global_pose(_foot_bones[side].y).origin
		var patch := _feet[side]
		patch.position = Vector3((ankle.x + toe.x) * 0.5, 0.0, (ankle.z + toe.z) * 0.5)
		patch.rotation.y = atan2(ankle.x - toe.x, ankle.z - toe.z)
		var strength := FOOT_SHADE * clampf(1.0 - (minf(ankle.y - 0.10, toe.y) - 0.01) * 9.0, 0.15, 1.0)
		patch.set_meta(&"strength", strength)
		patch.modulate.a = strength * _shown
