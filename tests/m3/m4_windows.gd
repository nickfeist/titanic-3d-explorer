extends RefCounted

## The ship's windows and portholes seen from outside.

const LOCATION := "bow"
const Windows := preload("res://scripts/world/finishes/windows.gd")
const Table := preload("res://tools/windows/build_window_table.gd")
const VIEWS := [
	{"name": "prom_1m", "from": Vector3(10.0, 16.35, 5.3), "to": Vector3(8.93, 16.2, 4.8), "fov": 60.0},
	{"name": "prom_1m_aft", "from": Vector3(10.0, 16.35, 6.3), "to": Vector3(8.93, 16.2, 4.8), "fov": 60.0},
	["prom_row", Vector3(9.9, 14.75, 3.4), 20, 2],
	{"name": "house", "from": Vector3(8.2, 19.6, -59.6), "to": Vector3(6.55, 19.3, -60.3), "fov": 60.0},
	{"name": "wheelhouse", "from": Vector3(1.6, 20.0, -78.6), "to": Vector3(0.6, 19.95, -75.5), "fov": 55.0},
	{"name": "portholes", "from": Vector3(14.6, 5.2, -69.6), "to": Vector3(12.4, 4.84, -67.7), "fov": 48.0},
	{"name": "bow_front", "from": Vector3(6.0, 15.6, -93.0), "to": Vector3(2.0, 15.6, -78.0), "fov": 60.0},
	{"name": "dome", "from": Vector3(6.4, 23.6, -51.0), "to": Vector3(0.0, 21.4, -45.6), "fov": 55.0},
	{"name": "side", "orbit": [78.0, 5.0, 95.0]},
]

var suite: SceneTree
var main: Node


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	var worn := _check_materials()
	_check_table()
	_check_lamps(worn)
	_check_brightness()
	_check_levels(worn)


func _check_materials() -> Array[ShaderMaterial]:
	var worn: Array[ShaderMaterial] = []
	var names := {}
	var wrong := []
	for mi: MeshInstance3D in main.ship_root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.is_in_group(MaterialEnhancer.OWN_MATERIALS):
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var key := src.resource_name.to_lower().get_slice(".", 0) if src else ""
			if not Windows.GLASS.has(key):
				continue
			names[key] = true
			var made := mi.get_active_material(i) as ShaderMaterial
			var makers := ExteriorFinishes.FINISHES.filter(func(script: GDScript) -> bool: return script.finish(src) != null).size()
			if made == null or made.shader != Windows.SHADER or made.get_shader_parameter("glass") != Windows.GLASS[key] or makers != 1:
				wrong.append(key)
			elif made not in worn:
				worn.append(made)
	suite._assert(names.size() == Windows.GLASS.size() and wrong.is_empty() and worn.size() == main.atmosphere._windows.size(),
		"Every kind of window has its glass, from one finish only: %d kinds, wrong %s" % [names.size(), wrong])
	return worn


## The pane that the shader would find for a point, as the three pixels of the table.
func _look_up(at: Vector3, pane: Dictionary) -> int:
	var cell := Table.cell_of(at, pane["side"], pane["port"])
	var c := Windows.MAP.get_pixel(cell.x, cell.y)
	return c.r8 + c.g8 * 256


func _check_table() -> void:
	var panes := Table.find_panes(load(Table.MODEL))
	var lost := 0
	var glowed := 0
	var lit := 0
	for pane in panes:
		var box: AABB = pane["box"]
		var id := _look_up(box.get_center(), pane)
		for corner in 8:
			if _look_up(box.get_endpoint(corner), pane) != id:
				lost += 1
		var middle := Windows.ROOMS.get_pixel(2, id)
		if id == 0 or absf(middle.r - pane["along"]) > 0.01 or absf(middle.g - pane["y"]) > 0.01:
			lost += 1
		pane["room"] = [Windows.ROOMS.get_pixel(0, id), Windows.ROOMS.get_pixel(1, id).g]
		glowed += int(pane["lit"])
		lit += int(pane["room"][0].a > 0.0)
	suite._assert(panes.size() > 1400 and lost == 0, "Every pane of the model finds its own room (%d panes, %d lost)" % [panes.size(), lost])
	var share := 100.0 * lit / panes.size()
	var before := 100.0 * glowed / panes.size()
	suite._assert(absf(share - before) <= 5.0, "About as many windows are lit as in the model (%.1f%%, %.1f%%)" % [share, before])
	var pairs := 0
	var split := 0
	var same := 0
	var neighbours := 0
	for i in panes.size():
		for j in range(i + 1, panes.size()):
			var a: Dictionary = panes[i]
			var b: Dictionary = panes[j]
			if a["port"] != b["port"] or a["side"] != b["side"] or absf(a["y"] - b["y"]) > 0.3 or absf(a["along"] - b["along"]) > 2.5:
				continue
			if a["box"].get_center().distance_to(b["box"].get_center()) > 2.5 or not is_equal_approx(snappedf(a["half"].x, 0.1), snappedf(b["half"].x, 0.1)):
				continue
			if not a["side"] and absf(a["box"].position.z - b["box"].position.z) > 0.5:
				continue            # the two sides of the docking bridge
			if not a["port"] and absf(a["along"] - b["along"]) < Table.JOIN:
				pairs += 1
				split += int(a["room"] != b["room"])
			elif a["port"]:
				neighbours += 1
				same += int(a["room"][1] == b["room"][1])
	suite._assert(pairs > 60 and split == 0 and neighbours > 300 and same == 0,
		"Panes of one window share a room, and portholes side by side do not (%d pairs, %d split; %d, %d alike)" % [pairs, split, neighbours, same])


func _check_lamps(worn: Array[ShaderMaterial]) -> void:
	var state: Node = suite.root.get_node("GameState")
	var seen := []
	for night: bool in [false, true, false]:
		state.set_night(night, false)
		var values := {}
		for glass in worn:
			values[[glass.get_shader_parameter("lamps"), glass.get_shader_parameter("daylight")]] = true
		seen.append(values.keys())
	suite._assert(seen == [[[0.0, 1.0]], [[1.0, 0.0]], [[0.0, 1.0]]], "No window is lit by day, and all follow the night %s" % [seen])


func _constant(name: String) -> float:
	return Windows.SHADER.code.get_slice("const float %s = " % name, 1).to_float()


func _check_brightness() -> void:
	var glow: float = main.get_node("WorldEnvironment").environment.glow_hdr_threshold
	var walls := _constant("WALL_CAP")
	var lamp := _constant("LAMP_LIGHT")
	suite._assert(walls > 0.3 and walls < glow and lamp > walls * 1.5 and lamp < 4.0,
		"Close to, only the lamp in a room is bright enough to glow (walls %.2f, lamp %.2f, glow from %.2f)" % [walls, lamp, glow])


func _check_levels(worn: Array[ShaderMaterial]) -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var seen := []
	for level: int in [quality.LOW, quality.HIGH]:
		quality.set_level(level, false)
		seen.append(worn.all(func(glass: ShaderMaterial) -> bool: return not glass.get_shader_parameter("simple")))
	suite._assert(seen == [true, true] and not worn.is_empty(), "The rooms behind the panes show at every level: plain panes saved nothing that could be measured")
