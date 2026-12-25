class_name SeaBirds
extends MultiMeshInstance3D

## A few gulls gliding well astern, by day only. How many followed Titanic in mid-Atlantic is
## not known: this is an estimate, kept small. All are one draw call and make no sound.

const COUNT := 5
## Middle of each bird's long loop, in ship coordinates.
const HOMES: Array[Vector3] = [
	Vector3(22, 26, 192), Vector3(-30, 31, 205), Vector3(6, 35, 232),
	Vector3(44, 22, 214), Vector3(-10, 23, 188),
]
## Half the width, height and length of a loop.
const REACH := Vector3(22, 4, 24)

var clock := 40.0
var _day := true


func _ready() -> void:
	name = "SeaBirds"
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _gull()
	many.instance_count = COUNT
	many.custom_aabb = AABB(Vector3(-100, 10, 140), Vector3(200, 50, 220))
	multimesh = many
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/materials/gull.gdshader")
	material_override = look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fly()
	_join.call_deferred()


func _join() -> void:
	var atmosphere := get_tree().root.find_child("AtmosphereController", true, false)
	if atmosphere:
		atmosphere.blend_changed.connect(_set_night)
		_set_night(atmosphere.night_blend)


func _set_night(t: float) -> void:
	_day = t < 0.5
	visible = _day


func _process(delta: float) -> void:
	if not is_visible_in_tree() or GameState.is_reduced_motion():
		return
	clock += delta
	_fly()


static func place(bird: int, time: float) -> Vector3:
	var p := bird * 2.4
	var rate := 0.11 + 0.013 * bird
	return HOMES[bird] + REACH * Vector3(
		sin(rate * time + p),
		sin(rate * 1.7 * time + 2.0 * p),
		sin(rate * 0.63 * time + 3.0 * p))


## The wing beat: a short run of two or three strokes, and long glides between.
static func beat(bird: int, time: float) -> float:
	var turn := fmod(time + 5.3 * bird, 11.0 + 1.7 * bird)
	return sin(TAU * 2.2 * turn) * sin(PI * turn / 1.36) if turn < 1.36 else 0.0


func _fly() -> void:
	for i in COUNT:
		var at := place(i, clock)
		var velocity := place(i, clock + 0.2) - at
		var later := place(i, clock + 1.2) - place(i, clock + 1.0)
		var ahead := velocity.normalized()
		# Bank into the turn.
		var turn := Vector2(velocity.x, velocity.z).angle_to(Vector2(later.x, later.z))
		var bank := clampf(turn * 2.5, -0.6, 0.6)
		var basis_ := Basis.looking_at(ahead, Vector3.UP).rotated(ahead, bank)
		multimesh.set_instance_transform(i, Transform3D(basis_, at))
		multimesh.set_instance_custom_data(i, Color(beat(i, clock), 0, 0, 0))


## 1.4 m from tip to tip, heading -Z.
static func _gull() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, wing: float) -> void:
		var normal := (c - a).cross(b - a).normalized()
		# COLOR.r says whether the front face looks up, for the grey back of a wing.
		st.set_color(Color(1.0 if normal.y > 0.0 else 0.0, 0, 0))
		for v: Vector3 in [a, b, c]:
			st.set_uv(Vector2(v.x / 0.7, wing))
			st.set_normal(normal if wing < 0.5 else Vector3.UP)
			st.add_vertex(v)
	# Body: rings from bill to tail.
	var rings := [[-0.30, 0.004], [-0.23, 0.04], [-0.15, 0.047], [-0.04, 0.078], [0.10, 0.06], [0.22, 0.016]]
	for i in rings.size() - 1:
		for k in 6:
			var at := func(ring: Array, n: int) -> Vector3:
				return Vector3(cos(TAU * n / 6.0) * ring[1], sin(TAU * n / 6.0) * ring[1], ring[0])
			tri.call(at.call(rings[i], k), at.call(rings[i + 1], k), at.call(rings[i + 1], k + 1), 0.0)
			tri.call(at.call(rings[i], k), at.call(rings[i + 1], k + 1), at.call(rings[i], k + 1), 0.0)
	tri.call(Vector3(0, 0, 0.16), Vector3(-0.09, 0, 0.32), Vector3(0.09, 0, 0.32), 0.0)
	# Wings: distance out, leading edge, trailing edge.
	var wing := [[0.04, -0.11, 0.09], [0.20, -0.14, 0.07], [0.34, -0.13, 0.05], [0.50, -0.08, 0.06], [0.62, -0.02, 0.08], [0.71, 0.08, 0.10]]
	for side: float in [-1.0, 1.0]:
		for i in wing.size() - 1:
			var a := Vector3(side * wing[i][0], 0, wing[i][1])
			var b := Vector3(side * wing[i][0], 0, wing[i][2])
			var c := Vector3(side * wing[i + 1][0], 0, wing[i + 1][1])
			var d := Vector3(side * wing[i + 1][0], 0, wing[i + 1][2])
			tri.call(a, c, d, 1.0)
			tri.call(a, d, b, 1.0)
	return st.commit()
