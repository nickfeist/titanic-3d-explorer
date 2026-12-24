class_name Ensign
extends MeshInstance3D

## The stern ensign: a Blue Ensign by day, a bare staff at night. Titanic could fly it because
## her captain was in the Royal Naval Reserve. See docs/milestone-3/handoffs/F23b.md.
## MaterialEnhancer hides the imported model's stiff red flag.

const FLY := 4.57
const HOIST := 2.29
const HEAD := 20.40
## The after side of the staff.
const STAFF := 133.775
## Where the halyard is made fast, and the block under the truck.
const CLEAT := 15.3
const TRUCK := 20.48


func _ready() -> void:
	name = "Ensign"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sheet(st, 64, 24)
	_rope(st, HEAD, TRUCK)
	_rope(st, CLEAT, HEAD - HOIST)
	mesh = st.commit()
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/materials/ensign.gdshader")
	look.set_shader_parameter("bunting", preload("res://assets/textures/blue_ensign.png"))
	look.set_shader_parameter("wind", 1.0)
	look.set_meta(MaterialEnhancer.WIND_CLOTH, true)
	material_override = look
	custom_aabb = AABB(Vector3(-0.8, CLEAT, STAFF - 0.1), Vector3(1.6, TRUCK - CLEAT + 0.2, FLY + 0.3))
	_join.call_deferred()


## AtmosphereController moves it with the other cloth and says when it is night.
func _join() -> void:
	var atmosphere := get_tree().root.find_child("AtmosphereController", true, false)
	print("ATM ", atmosphere)
	if atmosphere:
		atmosphere._scan_nightglow_materials(self)
		print("JOIN ", atmosphere._wind_cloth.size(), " ", material_override in atmosphere._wind_cloth)
		atmosphere.blend_changed.connect(_set_night)
		_set_night(atmosphere.night_blend)


func _set_night(t: float) -> void:
	visible = t < 0.5


static func _sheet(st: SurfaceTool, along: int, down: int) -> void:
	for i in along:
		for j in down:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var uv := Vector2(float(i + corner.x) / along, float(j + corner.y) / down)
				st.set_color(Color(0, 0, 0, 0))
				st.set_uv(uv)
				st.set_normal(Vector3.RIGHT)
				st.add_vertex(Vector3(0, HEAD - uv.y * HOIST, STAFF + uv.x * FLY))


static func _rope(st: SurfaceTool, low: float, high: float) -> void:
	const STEPS := 12
	const SIDES := 4
	for i in STEPS:
		for k in SIDES:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var t := float(i + corner.x) / STEPS
				var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + corner.y) / SIDES)
				st.set_color(Color(1, t, 0))
				st.set_uv(Vector2.ZERO)
				st.set_normal(side)
				st.add_vertex(Vector3(0, lerpf(low, high, t), STAFF + 0.012) + side * 0.009)


## The shader's point(), for the tests.
static func point(u: float, v: float, phase: float, wind: float) -> Vector3:
	var s := u * FLY
	var calm := 1.0 - wind
	var swing := 0.30 * wind * u * (0.35 + 0.65 * u)
	var x := swing * (sin(2.8 * s + 0.7 * v - 7.0 * phase)
		+ 0.34 * sin(5.1 * s - 2.1 * v - 11.5 * phase + 1.0)
		+ 0.28 * sin(0.9 * s - 2.4 * phase))
	x += 0.09 * calm * u * sin(9.0 * v + 2.0 * s)
	var droop := lerpf(0.55, 2.0, calm) * u * u * (1.0 + 0.08 * v) \
		+ 0.04 * wind * u * sin(2.8 * s - 7.0 * phase + 1.6)
	var along := s * (1.0 - (0.07 * wind + 0.2 * calm) * u)
	return Vector3(x, HEAD - v * HOIST - droop, STAFF + along)
