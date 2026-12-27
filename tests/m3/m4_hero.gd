extends RefCounted

## The views that judge Milestone 4, and checks of the slots its parts plug into. Copy this
## file for a part's own test. Positions are ship coordinates.

const LOCATION := "bow"
## [name, feet position, yaw, pitch] at eye level, anywhere on deck. Dictionaries are
## cameras that nobody carries: see tests/capture_m3.gd.
const VIEWS := [
	["bow_prow", Vector3(2.1, 15.22, -122.0), 12, -5],
	["bow_rail_sea", Vector3(5.4, 14.25, -106.9), 312, -4],
	["well_foremast", Vector3(7.4, 10.5, -91.0), 82, 8],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 4, -8],
	["boat_deck", Vector3(8.1, 18.08, -62.5), 18, -2],
	["funnels", Vector3(6.8, 17.86, 71.0), 14, 12],
	["promenade", Vector3(11.8, 14.80, -8.0), 172, -3],
	["stern_sun", Vector3(3.2, 16.52, 123.97), 212, -6],
	{"name": "orbit_stbd_bow", "orbit": [132.0, 11.0, 205.0]},
	{"name": "orbit_stbd_stern", "orbit": [48.0, 12.0, 205.0]},
	{"name": "orbit_port_bow", "orbit": [228.0, 11.0, 205.0]},
	{"name": "orbit_beam_high", "orbit": [90.0, 22.0, 225.0]},
]

var suite: SceneTree
var main: Node
var state: Node


class SampleEffect extends Node3D:
	func _ready() -> void:
		var mesh := MeshInstance3D.new()
		mesh.layers = 3
		add_child(mesh)


class SampleFinish extends RefCounted:
	static var made := ShaderMaterial.new()

	static func finish(src: StandardMaterial3D) -> Material:
		return made if src.resource_name == "m4_sample" else null


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	_check_quality()
	_check_saves()
	await _check_blend()
	await _check_effects()
	_check_finishes()


func _picture_settings() -> Array:
	var env: Environment = main.get_node("WorldEnvironment").environment
	return [suite.root.msaa_3d, suite.root.scaling_3d_scale, env.ssr_enabled, env.ssr_max_steps, env.ssil_enabled]


func _check_quality() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var shipped := _picture_settings()
	suite._assert(quality.level == quality.HIGH and shipped == [Viewport.MSAA_4X, 1.0, false, 48, false] and quality.current()["shadow_size"] == 4096,
		"HIGH is the default and keeps the shipping picture outdoors %s" % [shipped])
	var heard: Array[int] = []
	var listen := func(level: int) -> void: heard.append(level)
	quality.level_changed.connect(listen)
	var seen := [shipped]
	for level: int in [quality.LOW, quality.MEDIUM, quality.ULTRA]:
		quality.set_level(level, false)
		if _picture_settings() not in seen:
			seen.append(_picture_settings())
	quality.set_level(quality.HIGH, false)
	quality.set_level(quality.HIGH, false)
	quality.level_changed.disconnect(listen)
	suite._assert(seen.size() == 4 and heard == [quality.LOW, quality.MEDIUM, quality.ULTRA, quality.HIGH] and _picture_settings() == shipped,
		"Every quality level differs, is announced once, and HIGH restores the picture %s" % [heard])
	quality.set_indoors(true)
	var inside := _picture_settings()
	quality.set_indoors(false)
	suite._assert(inside == [Viewport.MSAA_4X, 1.0, true, 48, true] and _picture_settings() == shipped,
		"SSR and SSIL turn on indoors and stay off outdoors %s" % [inside])


func _check_saves() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var path: String = state.save_path.trim_suffix(".json") + "_quality.json"
	quality.set_level(quality.LOW, false)
	state.save_state(path)
	quality.set_level(quality.HIGH, false)
	state.load_state(path)
	var kept: bool = quality.level == quality.LOW
	# A save from before Milestone 4 has no such setting.
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	old["settings"].erase("graphics_quality")
	old["settings"]["text_scale"] = 1.15
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var loaded: bool = state.load_state(path)
	suite._assert(kept and loaded and quality.level == quality.HIGH and state.get_setting("text_scale") == 1.15,
		"The quality level is saved, and an old save loads at HIGH with its other settings")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	state.settings = state._default_settings()
	state.set_setting("reduced_motion", true, false)


func _check_blend() -> void:
	var atmosphere: Node = main.atmosphere
	var heard: Array[float] = []
	var listen := func(t: float) -> void: heard.append(t)
	atmosphere.blend_changed.connect(listen)
	state.set_night(true, false)
	var at_once: bool = heard == [1.0] and atmosphere.night_blend == 1.0
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, false)
	await suite._until(func() -> bool: return atmosphere.night_blend == 0.0)
	atmosphere.blend_changed.disconnect(listen)
	state.set_setting("reduced_motion", true, false)
	suite._assert(at_once and heard[-1] == 0.0 and heard.size() > 5, "Day and night are announced at both ends, and between them (%d steps)" % heard.size())


func _check_effects() -> void:
	var effect: Node3D = main.exterior_effects.add_effect(SampleEffect)
	var rooms: Node = main.interior_manager
	var seen := [effect.is_visible_in_tree()]
	await rooms.travel_to_location("cafe_parisien", false, true)
	seen.append(effect.is_visible_in_tree())
	await main.camera_rig.enter_orbit(true)
	seen.append(effect.is_visible_in_tree())
	await main.camera_rig.exit_orbit(true)
	seen.append(effect.is_visible_in_tree())
	await rooms.exit_current_interior(false, true)
	seen.append(effect.is_visible_in_tree())
	suite._assert(seen == [true, false, true, false, true] and effect.get_child(0).layers == 1,
		"Effects are on layer 1, and seen on deck and in orbit but not in rooms %s" % [seen])
	effect.queue_free()


func _check_finishes() -> void:
	var src := StandardMaterial3D.new()
	src.resource_name = "m4_sample"
	var other := StandardMaterial3D.new()
	other.resource_name = "m4_other"
	ExteriorFinishes.FINISHES.append(SampleFinish)
	var outside := MaterialEnhancer._upgrade_material(src, true)
	var inside := MaterialEnhancer._upgrade_material(src, false)
	var not_mine := MaterialEnhancer._upgrade_material(other, true)
	ExteriorFinishes.FINISHES.erase(SampleFinish)
	suite._assert(outside == SampleFinish.made and outside.resource_name == "m4_sample" and inside == null and not_mine == null,
		"Exterior finishes are asked first, outside only, and the usual rules follow %s" % [[outside, inside, not_mine]])
	SampleFinish.made = null
