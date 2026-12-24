extends RefCounted

## Milestone 4, part 05: the ship in the water. Bow wave, wash along the plates, wake and spray.

const LOCATION := "stern"
const VIEWS := [
	{"name": "stem", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
	{"name": "bow_wave", "from": Vector3(21, 6, -148), "to": Vector3(6, 0.5, -124), "fov": 50.0},
	{"name": "boat_deck_side", "from": Vector3(15.2, 19.8, -40), "to": Vector3(18.5, 0, -80), "fov": 65.0},
	{"name": "promenade_down", "from": Vector3(14.6, 16.4, -8), "to": Vector3(16.0, 0, -5), "fov": 65.0},
	{"name": "poop_rail", "from": Vector3(1.5, 18.1, 133.2), "to": Vector3(3, 0, 165), "fov": 70.0},
	{"name": "wake_high", "orbit": [40.0, 32.0, 330.0]},
	{"name": "wake_low", "orbit": [12.0, 3.0, 260.0]},
	{"name": "crows_nest_aft", "from": Vector3(-1.3, 30.2, -89.2), "to": Vector3(-62, 0, 60), "fov": 75.0},
	["poop_deck", Vector3(3.2, 16.52, 123.97), 200, -12],
]


var suite: SceneTree
var main: Node
var state: Node
var wash: ShipWash
var sea: OceanSurface


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	sea = main.get_node("OceanSurface")
	wash = main.exterior_effects.get_node("ShipWash")
	_check_hull()
	_check_heights()
	_check_fallback()
	await _check_motion()
	_check_night()
	await _check_rooms()


## Where the plating meets the raised or lowered water, by day and in the highest waves.
func _check_hull() -> void:
	var hull: MeshInstance3D = main.find_child("Hull", true, false)
	var faces := hull.mesh.get_faces()
	var checked := 0
	var gaps := 0
	var inside := 0.0
	for i in range(0, faces.size(), 3):
		for side in 3:
			var a := hull.global_transform * faces[i + side]
			var b := hull.global_transform * faces[i + (side + 1) % 3]
			for wave: float in [-1.0, 0.0, 1.0]:
				var level := wave + ShipWash.raised(Vector2(a.x, a.z))
				if (a.y - level) * (b.y - level) >= 0.0:
					continue
				var p := a.lerp(b, (level - a.y) / (b.y - a.y))
				if absf(p.x) < 0.6 or absf(p.z) > 122.0:
					continue
				checked += 1
				var hole := OceanSurface.hull_beam(p.z) - 0.45
				gaps += int(absf(p.x) < hole)
				inside = maxf(inside, absf(p.x) - hole)
	suite._assert(checked > 300 and gaps == 0 and inside < 2.6, "The raised water meets the plating, with no gap and at most %.2f m of it behind the plates (%d of %d)" % [inside, gaps, checked])


func _check_heights() -> void:
	var worst := 0.0
	var uneven := 0.0
	var night: float = sea.simulation.night
	for i in 24:
		var z := -130.0 + i * 11.0
		var p := Vector2(OceanSurface.hull_beam(z), z)
		var raised := ShipWash.raised(p, night)
		worst = maxf(worst, absf(ShipWash.height_at(p) - OceanSurface.height_at(p) - raised))
		uneven = maxf(uneven, absf(raised - ShipWash.raised(Vector2(-p.x, z), night)))
	var seam := 0.0
	for i in 40: # The near map hands over to the far one here.
		var a := Vector2(33.0 + i * 0.15, 20.0)
		seam = maxf(seam, absf(ShipWash.raised(a) - ShipWash.raised(a + Vector2(0.15, 0.0))))
	suite._assert(worst < 0.001 and uneven < 0.001 and seam < 0.08, "Along the plating the water is the sea plus the ship's own waves, the same on both sides (%.3f m from map to map)" % seam)
	var crest := ShipWash.raised(Vector2(3.6, -127.0))
	var hollow := 0.0
	for i in 40:
		hollow = minf(hollow, ShipWash.raised(Vector2(13.0, -100.0 + i * 2.0)))
	suite._assert(crest > 1.0 and crest < 2.6 and hollow < -0.3 and ShipWash.raised(Vector2(0, -160)) == 0.0 and absf(ShipWash.raised(Vector2(10, 2430))) < 0.01,
		"Water stands %.2f m high behind the stem, sinks %.2f m along the side, and is flat ahead and at the end of the wake" % [crest, -hollow])


func _check_fallback() -> void:
	var material: ShaderMaterial = sea.material_override
	suite._assert(wash.sheet.visible == sea.simulation.ready and material.get_shader_parameter("wash_near") == ShipWash.NEAR and material.get_shader_parameter("wash_far") == ShipWash.FAR,
		"The sea in use has the wash maps, and the plain sea does without the sheet at the bow")


func _check_motion() -> void:
	var timeless := true
	for path: String in ["ocean_wash.gdshaderinc", "ship_bow_wave.gdshader"]:
		var code := FileAccess.get_file_as_string("res://assets/materials/" + path)
		timeless = timeless and not code.contains("TIME") and code.contains("drift)")
	var speeds: Array[float] = []
	var sprays: Array[float] = []
	for reduced: bool in [false, true]:
		state.set_setting("reduced_motion", reduced, true)
		await suite.process_frame
		var bound: ShaderMaterial = wash.sheet.material_override
		var from: float = bound.get_shader_parameter("ocean_drift")
		var passed := 0.0
		for _i in 20:
			await suite.process_frame
			passed += minf(sea.get_process_delta_time(), 0.1)
		speeds.append((float(bound.get_shader_parameter("ocean_drift")) - from) / passed)
		sprays.append(wash.spray[0].speed_scale)
	suite._assert(timeless and absf(speeds[0] - 4.6) < 0.5 and speeds[1] > 0.5 and speeds[1] < 2.3 and sprays[0] == 1.0 and sprays[1] > 0.1 and sprays[1] < 0.5,
		"Foam lies on the water and moves aft with it, slowly but never still with reduced motion %s" % [speeds])


func _check_night() -> void:
	var brightness: Array[float] = []
	for night: bool in [false, true]:
		state.set_night(night, false)
		var drops: Color = wash.spray[0].draw_pass_1.surface_get_material(0).albedo_color
		brightness.append(drops.get_luminance() * drops.a * wash.spray[0].amount_ratio)
	var dark: float = wash.sheet.material_override.get_shader_parameter("night_mix")
	state.set_night(false, false)
	suite._assert(dark == 1.0 and brightness[1] < brightness[0] * 0.02 and ShipWash.raised(Vector2(3.6, -127), 1.0) < ShipWash.raised(Vector2(3.6, -127), 0.0),
		"At night the bow wave is lower and its spray all but vanishes")


func _check_rooms() -> void:
	var rooms: Node = main.interior_manager
	await rooms.travel_to_location("cafe_parisien", false, true)
	await suite.process_frame
	var window: OceanSurface = rooms.active_interior_instance.get_node("LocalOceanHorizon")
	var hidden := not wash.is_visible_in_tree() and not window.wake_enabled
	await rooms.exit_current_interior(false, true)
	suite._assert(hidden and wash.is_visible_in_tree() and wash.sheet.layers == 1 and wash.spray[0].layers == 1, "The wash is off in rooms, whose windows have the open sea alone")


## Rendered runs only: pictures 0.4 s apart, to judge the movement.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	main_scene.get_node("UILayer").hide()
	for view: int in [1, 4]:
		await tool._pose(VIEWS[view], Transform3D.IDENTITY)
		await tool._settle(12)
		for i in 3:
			await tool._capture("motion_%s_%s_%d" % [VIEWS[view]["name"], time, i])
			await tool.create_timer(0.4).timeout
	await tool._release_camera()
