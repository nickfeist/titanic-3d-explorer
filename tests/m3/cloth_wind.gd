extends RefCounted

## Checks and review cameras for the ensign and the lifeboat covers in the wind.
## Positions are ship coordinates.

const LOCATION := "stern"
## [name, feet position, yaw, pitch]
const VIEWS := [
	["ensign", Vector3(4.2, 13.6, 128.2), 212, 26],
	["ensign_later", Vector3(4.2, 13.6, 128.2), 212, 26],
	["ensign_side", Vector3(5.6, 13.7, 131.4), 238, 28],
	["boats", Vector3(9.2, 18.9, -57.6), 215, -14],
]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var state := suite.root.get_node("GameState")
	var hidden := 0
	var covers: ShaderMaterial
	for part: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count() if part.mesh != null else 0:
			var source := part.mesh.surface_get_material(i)
			if source is StandardMaterial3D and source.resource_name == "ensign_red":
				var used := part.get_active_material(i) as ShaderMaterial
				hidden += int(used != null and used.get_shader_parameter("furled") == true)
			elif source != null and source.resource_name == "BoatCanvas":
				covers = part.get_active_material(i) as ShaderMaterial
	var sheets: Array = main.ship_root.find_children("EnsignCloth", "MeshInstance3D", true, false)
	suite._assert(hidden == 1 and sheets.size() == 1, "One ensign flies in place of the model's stiff one")
	suite._assert(covers != null and covers.has_meta(MaterialEnhancer.WIND_CLOTH), "The lifeboat covers have the wind material")
	if sheets.size() != 1 or covers == null:
		return
	var ensign := (sheets[0] as MeshInstance3D).get_active_material(0) as ShaderMaterial
	var box: AABB = main.ship_root.global_transform.affine_inverse() * (sheets[0] as MeshInstance3D).global_transform * (sheets[0] as MeshInstance3D).mesh.get_aabb()
	suite._assert(absf(box.position.z - 133.74) < 0.02 and box.end.z > 136.0, "The ensign is fixed at the staff and streams aft")

	var held := _phases(ensign, covers)
	await suite._physics(20)
	suite._assert(_phases(ensign, covers) == held, "Reduced motion keeps the cloth still")
	state.set_setting("reduced_motion", false, false)
	var day: float = await _movement(suite, ensign)
	suite._assert(day > 0.1 and _phases(ensign, covers) != held, "By day the ensign and the covers move")
	state.set_night(true, false)
	await suite._physics(100)
	var night: float = await _movement(suite, ensign)
	suite._assert(night > 0.0 and night < day * 0.12, "On the calm night they hardly move (%.0f%% of the day)" % (100.0 * night / day))
	state.set_night(false, false)
	await suite._physics(100)
	state.set_setting("reduced_motion", true, false)
	await suite._physics(2)
	held = _phases(ensign, covers)
	await suite._physics(20)
	suite._assert(_phases(ensign, covers) == held, "Turning on reduced motion stops the cloth at once")


static func _phases(ensign: ShaderMaterial, covers: ShaderMaterial) -> Array:
	return [ensign.get_shader_parameter("phase"), covers.get_shader_parameter("phase")]


## The size of the waves times how far they travel in 20 frames.
func _movement(suite: SceneTree, cloth: ShaderMaterial) -> float:
	var before: Variant = cloth.get_shader_parameter("phase")
	await suite._physics(20)
	return (float(cloth.get_shader_parameter("phase")) - (float(before) if before != null else 0.0)) * float(cloth.get_shader_parameter("wind"))
