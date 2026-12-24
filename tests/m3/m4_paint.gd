extends RefCounted

## Painted steel: the hull, the white upperworks and the funnels.

const LOCATION := "bow"
const Paint := preload("res://scripts/world/finishes/paint.gd")
const VIEWS := [
	{"name": "hull_bow_close", "from": Vector3(17.0, 9.0, -117.0), "to": Vector3(5.5, 8.0, -106.0), "fov": 55.0},
	{"name": "hull_amidships", "orbit": [82.0, 5.0, 75.0]},
	{"name": "title_bow", "from": Vector3(26.0, 9.0, -170.0), "to": Vector3(0.0, 13.0, -110.0), "fov": 40.0},
	{"name": "stern_name", "from": Vector3(24.0, 9.0, 146.0), "to": Vector3(4.0, 9.5, 122.0), "fov": 50.0},
	{"name": "waterline", "from": Vector3(20.5, 3.2, -30.0), "to": Vector3(14.0, 2.4, -39.0), "fov": 55.0},
	{"name": "house_wall", "from": Vector3(6.6, 19.4, -22.0), "to": Vector3(5.4, 19.4, -22.7), "fov": 60.0},
	{"name": "funnel_close", "from": Vector3(6.0, 24.0, -20.0), "to": Vector3(2.0, 26.0, -24.0), "fov": 60.0},
	{"name": "funnel_whole", "from": Vector3(30.0, 30.0, -40.0), "to": Vector3(0.0, 32.0, -24.0), "fov": 48.0},
	["well_bulkhead", Vector3(5.2, 10.3, -86.0), 180, 5],
]

var suite: SceneTree
var main: Node


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	_check_finishes()
	_check_imported()
	_check_colours()
	_check_laps()
	_check_plates()


func _surfaces() -> Array:
	var found := []
	for mi: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		# The cover of Funnel 4's section has a finish of its own while it lifts away.
		if mi.mesh != null and mi.name != "Funnel4Cover" and not mi.is_in_group(MaterialEnhancer.OWN_MATERIALS):
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i)
				if src is StandardMaterial3D and Paint.PAINTS.has(src.resource_name.to_lower().get_slice(".", 0)):
					found.append([mi, i, src])
	return found


func _check_finishes() -> void:
	var names := {}
	var wrong := {}
	var answers := {}
	for found: Array in _surfaces():
		var src: StandardMaterial3D = found[2]
		names[src.resource_name.to_lower().get_slice(".", 0)] = true
		var worn: Material = found[0].get_active_material(found[1])
		if not (worn is ShaderMaterial and worn.shader == Paint.SHADER and worn.resource_name == src.resource_name):
			wrong[str(found[0].name, " ", src.resource_name)] = true
		if not answers.has(src.resource_name):
			answers[src.resource_name] = ExteriorFinishes.FINISHES.filter(func(script: GDScript) -> bool: return script.finish(src) != null).size()
	suite._assert(names.size() == Paint.PAINTS.size() and wrong.is_empty() and answers.values().all(func(n: int) -> bool: return n == 1),
		"Every painted surface wears the ship's paint, from one finish only: %d paints, wrong %s" % [names.size(), wrong.keys()])


func _check_imported() -> void:
	var path := "res://assets/models/exterior/titanic_exterior.glb"
	var fresh: Node = (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate()
	var kept := {}
	for mi: MeshInstance3D in fresh.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m != null:
				kept[m.resource_name] = [m.albedo_color, m.roughness, m.metallic, m.normal_enabled]
	fresh.free()
	var changed := []
	var seen := 0
	for found: Array in _surfaces():
		var m: StandardMaterial3D = found[2]
		if kept.has(m.resource_name) and m.resource_name not in ["Ivory enamel", "detail_white"]:
			seen += 1
			if kept[m.resource_name] != [m.albedo_color, m.roughness, m.metallic, m.normal_enabled]:
				changed.append(m.resource_name)
	suite._assert(seen > 20 and changed.is_empty(), "The imported materials are as they came (%d surfaces) %s" % [seen, changed])


## Luminance of a colour of paint, from 0 to 1.
static func _light(colour: Color) -> float:
	return colour.srgb_to_linear().get_luminance()


func _check_colours() -> void:
	var black: Dictionary = Paint.PAINTS["hull_black"]
	# In full sun, square on: the paint's own light, plus 4% mirrored at most, weighed by "sheen".
	var in_sun: float = _light(black["paint"]) + 0.08 * black["sheen"]
	suite._assert(_light(black["paint"]) < 0.01 and in_sun < 0.045, "The black hull stays black in the sun (%.4f, %.3f)" % [_light(black["paint"]), in_sun])
	var contrast := {}
	for mi: MeshInstance3D in main.ship_root.find_children("Hull", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var worn := mi.get_active_material(i)
			if worn != null and worn.resource_name in ["name_yellow", "gilt_line"] and worn is StandardMaterial3D:
				contrast[worn.resource_name] = (_light(worn.albedo_color) + 0.05) / (_light(black["paint"]) + 0.05)
	suite._assert(contrast.size() == 2 and contrast.values().all(func(c: float) -> bool: return c > 4.5), "The name and the gilt line stand out from the black %s" % [contrast])
	var buff: Color = Paint.BUFF
	suite._assert(buff.h > 0.09 and buff.h < 0.12 and buff.s < 0.62, "Buff is a yellow-brown, not orange (hue %.3f, saturation %.2f)" % [buff.h, buff.s])


## Edges of the plating that run fore and aft and have an open twin 1 to 3 cm in or out: through
## these the sky showed as white scratches.
func _check_laps() -> void:
	var uses := {}
	for mi: MeshInstance3D in main.ship_root.find_children("Hull", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null or src.resource_name not in ["hull_black", "hull_red", "hull_white"]:
				continue
			var arrays := mi.mesh.surface_get_arrays(i)
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, index.size(), 3):
				for k in 3:
					var a := at[index[t + k]].snappedf(0.001)
					var b := at[index[t + (k + 1) % 3]].snappedf(0.001)
					if a != b:
						var key := [a, b] if a < b else [b, a]
						uses[key] = uses.get(key, 0) + 1
	var rims := {}
	for key: Array in uses:
		if uses[key] == 1 and absf(key[0].z - key[1].z) > 0.3 and absf(key[0].x) > 0.5:
			var middle: Vector3 = (key[0] + key[1]) * 0.5
			var bin := roundi(middle.z * 200.0)
			if not rims.has(bin):
				rims[bin] = []
			rims[bin].append(middle)
	var open := 0
	for bin: int in rims:
		for a: Vector3 in rims[bin]:
			for b: Vector3 in rims[bin]:
				var gap := Vector2(a.x - b.x, a.y - b.y).length()
				if gap > 0.008 and gap < 0.03 and a.x * b.x > 0.0:
					open += 1
	suite._assert(uses.size() > 20000 and open == 0, "No strake of the hull stands open to the sky (%d open, of %d edges)" % [open, uses.size()])


func _check_plates() -> void:
	var map := Paint._girth_map().get_image()
	var walked := map.get_pixel(map.get_width() - 1, 0).r
	var amidships := map.get_pixel(544, 0).r - map.get_pixel(540, 0).r
	suite._assert(walked > 272.0 and walked < 300.0 and absf(amidships - 1.0) < 0.01, "Plates are measured along the plating (%.1f m from stem to stern)" % walked)
	# Without a graphics device the hull is still painted, and still told where the sea is.
	var src := StandardMaterial3D.new()
	src.resource_name = "hull_black.007"
	var made := Paint.finish(src) as ShaderMaterial
	src.resource_name = "nightglow_house_window"
	suite._assert(made != null and made.get_shader_parameter("ocean_drift") != null and made.get_shader_parameter("marks") != null and Paint.finish(src) == null,
		"The paint works without a graphics device, and leaves lamps and glass alone")
