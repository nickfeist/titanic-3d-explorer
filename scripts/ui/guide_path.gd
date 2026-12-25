class_name GuidePath
extends MeshInstance3D

## The way to the next door or story, laid along the floor from the visitor's feet. It follows
## decks and stairs, fades out far ahead, and ends in a ring. Guide.trail() says where it goes.

const WIDE := 0.17         ## Half the width, with the dark edge. See guide_path.gdshader.
const LIFT := 0.012
const RING := 0.36
const STEP := 0.25
const CORNER := 0.8        ## How far before a corner the path starts to bend.
const STAIR_CORNER := 0.25 ## Stairs have posts at their ends.
const LAID := 38.0         ## Metres laid at a time. The shader fades it out by 27.
const RELAY := 9.0
const FADE := 0.35
## The part of the path that a visitor looking level ahead ought to see.
const LOOK_NEAR := 1.2
const LOOK_FAR := 9.0

var guide: Guide
## The laid part: points on the floor, and the metres left to the end from each.
var points := PackedVector3Array()
var to_go := PackedFloat32Array()
## Metres left to the end from beside the visitor.
var left := 0.0
var has_ring := false

var _material := ShaderMaterial.new()
var _version := -1
var _way := PackedVector3Array()   ## The whole way with its corners rounded.
var _way_left := PackedFloat32Array()
var _way_at := 0.0                 ## Metres of `_way` that lie before the laid part.
var _goal := ""
var _shown := 0.0
var _at := 0


func _init() -> void:
	name = "GuidePath"
	mesh = ArrayMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_material.shader = preload("res://assets/materials/guide_path.gdshader")
	material_override = _material
	visible = false


## Once a frame. `wanted` is false while a panel is open, between places, and so on.
func step(delta: float, wanted: bool) -> void:
	wanted = wanted and guide.has_way()
	if wanted and _version != guide.way_version:
		_version = guide.way_version
		_take(guide.trail())
	wanted = wanted and points.size() > 1
	_shown = move_toward(_shown, 1.0, delta / FADE) if wanted else 0.0
	visible = wanted
	if not wanted:
		return
	_follow(guide.main.player.global_position)
	if to_go[0] - left > RELAY and to_go[-1] > 0.01:
		_lay(_way_left[0] - left - 1.0)
		_follow(guide.main.player.global_position)
	_material.set_shader_parameter("left", left)
	_material.set_shader_parameter("shown", smoothstep(0.0, 1.0, _shown))
	_material.set_shader_parameter("night", guide.main.get_node("AtmosphereController").night_blend)
	_material.set_shader_parameter("drift", 0.0 if GameState.is_reduced_motion() else 1.0)


## A point on the path a few steps ahead of the visitor, or its end.
func ahead(metres := 3.0) -> Vector3:
	for i in range(_at, points.size()):
		if left - to_go[i] >= metres:
			return points[i]
	return points[-1]


## True if the visitor's view holds some of the path that is still to walk.
func is_in_view(camera: Camera3D) -> bool:
	for i in range(_at, points.size()):
		var on := left - to_go[i]
		if on > LOOK_FAR:
			return false
		if on >= LOOK_NEAR and camera.is_position_in_frustum(points[i]):
			return true
	return has_ring and left < LOOK_FAR and camera.is_position_in_frustum(points[-1])


# --- Laying it ---

func _take(trail: Dictionary) -> void:
	if _goal != guide.planned_for():
		_goal = guide.planned_for()
		_shown = 0.0
	_way = _rounded(trail["points"], trail["stairs"])
	_way_left.resize(_way.size())
	var total := 0.0
	for i in range(_way.size() - 1, -1, -1):
		if i < _way.size() - 1:
			total += _way[i].distance_to(_way[i + 1])
		_way_left[i] = total
	_lay(0.0)


## The corners of the way, bent. `stairs` holds for each point whether a stair leads to it.
static func _rounded(from: PackedVector3Array, stairs: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in from.size():
		if i == 0 or i == from.size() - 1:
			out.append(from[i])
			continue
		var most := STAIR_CORNER if stairs[i] or stairs[i + 1] else CORNER
		var a := from[i].move_toward(from[i - 1], minf(most, from[i].distance_to(from[i - 1]) * 0.45))
		var b := from[i].move_toward(from[i + 1], minf(most, from[i].distance_to(from[i + 1]) * 0.45))
		for k in 7:
			var t := k / 6.0
			out.append(a.lerp(from[i], t).lerp(from[i].lerp(b, t), t))
	return out


## Lays up to LAID metres, beginning `start` metres along the way.
func _lay(start: float) -> void:
	_way_at = maxf(start, 0.0)
	points = PackedVector3Array()
	to_go = PackedFloat32Array()
	_at = 0
	(mesh as ArrayMesh).clear_surfaces()
	has_ring = false
	if _way.size() < 2 or _way_left[0] < 0.05:
		return
	var steps := ceili(minf(LAID, _way_left[0] - _way_at) / STEP)
	var i := 0
	for n in steps + 1:
		var goal := maxf(_way_left[0] - _way_at - n * STEP, 0.0)
		while i < _way.size() - 2 and _way_left[i + 1] > goal:
			i += 1
		var long := _way_left[i] - _way_left[i + 1]
		points.append(_floor(_way[i].lerp(_way[i + 1], clampf((_way_left[i] - goal) / maxf(long, 0.0001), 0.0, 1.0))))
		to_go.append(goal)
	has_ring = to_go[-1] <= 0.01
	_draw_mesh()


## The floor under a point of the way: the one that goes on from the last point laid, so that a
## bench or a person beside it does not lift the path. The way itself runs straight between
## points that can lie some steps before a stair, so it is not a good enough guide.
func _floor(at: Vector3) -> Vector3:
	if not points.is_empty():
		var on := _cast(Vector3(at.x, points[-1].y, at.z), 0.6, 0.8)
		if on != Vector3.INF:
			return on
	var under := _cast(at, 1.6, 1.6)
	return under if under != Vector3.INF else at


func _cast(at: Vector3, up: float, down: float) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * up, at + Vector3.DOWN * down,
		2 if guide.main.interior_manager.is_indoors else 1, [guide.main.player.get_rid()])
	var hit: Dictionary = guide.main.player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"] if not hit.is_empty() and hit["normal"].y > 0.6 else Vector3.INF


func _draw_mesh() -> void:
	var at := PackedVector3Array()
	var uv := PackedVector2Array()
	var kind := PackedColorArray()
	var index := PackedInt32Array()
	for i in points.size():
		var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var side := Vector3(-along.z, 0.0, along.x).normalized() * WIDE
		for s: float in [-1.0, 1.0]:
			at.append(points[i] + side * s + Vector3.UP * LIFT)
			uv.append(Vector2(s, to_go[i]))
			kind.append(Color.BLACK)
		# The line stops at the edge of the ring.
		if i > 0 and (not has_ring or to_go[i] >= RING * 0.7):
			index.append_array([i * 2 - 2, i * 2 - 1, i * 2, i * 2, i * 2 - 1, i * 2 + 1])
	if has_ring:
		var first := at.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			at.append(points[-1] + Vector3(corner.x * RING, LIFT * 1.5, corner.y * RING))
			uv.append(corner)
			kind.append(Color.RED)
		index.append_array([first, first + 1, first + 2, first + 2, first + 1, first + 3])
	if index.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = kind
	arrays[Mesh.ARRAY_INDEX] = index
	(mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	layers = 2 if guide.main.interior_manager.is_indoors else 1


## Finds the place on the path beside the visitor. It looks only a little way back and on, or
## two flights of a stair that lie side by side would be mistaken for each other.
func _follow(feet: Vector3) -> void:
	var best := INF
	var near := _at
	for i in range(maxi(_at - 12, 0), mini(_at + 16, points.size() - 1)):
		var on := Geometry3D.get_closest_point_to_segment(feet, points[i], points[i + 1])
		var off := on.distance_squared_to(feet)
		if off < best:
			best = off
			near = i
			left = to_go[i] - points[i].distance_to(on) / maxf(points[i].distance_to(points[i + 1]), 0.0001) * (to_go[i] - to_go[i + 1])
	_at = near
