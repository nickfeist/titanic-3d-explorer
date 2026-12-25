extends RefCounted

## Milestone 4, part 01: the sea. Pictures by day and night, and what a picture cannot show.

const LOCATION := "bow"
const VIEWS := [
	["bow_rail", Vector3(5.4, 14.25, -106.9), 312, -4],
	{"name": "side_down", "from": Vector3(15.2, 19.8, -40), "to": Vector3(19.5, 0, -80), "fov": 65.0},
	["stern_sun", Vector3(3.2, 16.52, 123.97), 212, -6],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 4, -8],
	{"name": "orbit_low", "orbit": [120.0, 2.0, 190.0]},
	{"name": "orbit_high", "orbit": [60.0, 42.0, 335.0]},
	{"name": "title_bow", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
]
## Pictures of a room's window, taken by capture().
const WINDOWS := {"cafe_parisien": ["cafe_window", Vector3(0.0, 0.05, -4.6), -80, -4]}

var suite: SceneTree
var main: Node
var state: Node
var sea: OceanSurface


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	sea = main.get_node("OceanSurface")
	_check_fallback()
	_check_heights()
	_check_hull()
	await _check_night()
	await _check_motion()
	await _check_rooms()
	_check_quality()


func _check_fallback() -> void:
	var sim := sea.simulation
	var plain: bool = "ocean_fallback" in sea.material_override.shader.resource_path
	suite._assert(sim.ready == (RenderingServer.get_rendering_device() != null) and plain == not sim.ready and sim._rids.is_empty() == not sim.ready,
		"Without a RenderingDevice the sea is the plain one, and nothing is left on the graphics card")


## The rendered run compares scripts with the maps: see capture().
func _check_heights() -> void:
	var waves := OceanWaves.shared()
	var sim := sea.simulation
	var worst := 0.0
	var power := 0.0
	var drawn: PackedVector4Array = waves.strongest(waves._kx.size(), 71.0, 33.0, 0.0)
	for i in 12:
		var rest := Vector2(i * 31.0 - 170.0, i * 23.0 - 130.0)
		var y := 0.0
		for wave in drawn: # As ocean_fallback.gdshader adds them up.
			y += wave.z * cos(wave.x * rest.x + wave.y * rest.y + wave.w)
		var asked := waves.offset(rest, 71.0, 33.0, 0.0).y
		worst = maxf(worst, absf(y - asked))
		power += asked * asked
	suite._assert(worst < 0.002 and power > 0.1, "Scripts and the shader's waves give the same height (%.4f m apart at worst)" % worst)
	var top := 0.0
	for i in 150:
		top = maxf(top, absf(waves.height(Vector2(i * 17.3, i * -41.7), i * 3.1, 0.0, 0.0)))
	var here := OceanSurface.height_at(Vector2(40, 10), 0.5)
	suite._assert(top > 0.4 and top < 1.7 and is_equal_approx(here, waves.height(Vector2(40, 10), sim.clock + 0.5, sim.drift + 2.3, sim.night)),
		"By day waves stand %.2f m above or below sea level, well under the lowest cabin floor" % top)


func _check_hull() -> void:
	var hull: MeshInstance3D = main.find_child("Hull", true, false)
	var uncovered := 0
	var checked := 0
	var faces := hull.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		# Where the plating crosses the highest and the lowest water.
		for level: float in [-1.5, 0.0, 1.5]:
			for side in 3:
				var a := hull.global_transform * faces[i + side]
				var b := hull.global_transform * faces[i + (side + 1) % 3]
				if (a.y - level) * (b.y - level) >= 0.0:
					continue
				var p := a.lerp(b, (level - a.y) / (b.y - a.y))
				if absf(p.x) < 0.6 or absf(p.z) > 122.0:
					continue # The stem, the keel line and the counter over the rudder.
				checked += 1
				uncovered += int(absf(p.x) < OceanSurface.hull_beam(p.z) - 0.45)
	suite._assert(checked > 500 and uncovered == 0, "The hole in the sea stays inside the plating, so no gap shows (%d of %d)" % [uncovered, checked])


func _check_night() -> void:
	var waves := OceanWaves.shared()
	var power := [0.0, 0.0]
	for i in 60:
		for night in 2:
			var p := Vector2(i * 27.1, i * 13.7)
			power[night] += pow(waves.offset(p, 50.0, 0.0, night).y, 2.0)
	state.set_night(true, false)
	var dark: bool = sea.simulation.night == 1.0 and sea.material_override.get_shader_parameter("night_mix") == 1.0
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, false)
	var heard: Array[float] = []
	await suite._until(func() -> bool:
		heard.append(sea.simulation.night)
		return heard[-1] == 0.0)
	state.set_setting("reduced_motion", true, false)
	var smooth := heard.size() > 5
	for i in range(1, heard.size()):
		smooth = smooth and heard[i] <= heard[i - 1] and heard[i - 1] - heard[i] < 0.2
	suite._assert(dark and smooth and power[1] < power[0] * 0.05, "The night is flat calm, and the sea changes smoothly (heights %.2f m and %.2f m rms)" % [sqrt(power[0] / 60.0), sqrt(power[1] / 60.0)])


func _check_motion() -> void:
	var speeds: Array[float] = []
	for reduced: bool in [false, true]:
		state.set_setting("reduced_motion", reduced, false)
		var clock := sea.simulation.clock
		var drift := sea.simulation.drift
		var passed := 0.0
		for _i in 20:
			await suite.process_frame
			passed += minf(sea.get_process_delta_time(), 0.1)
		speeds.append((sea.simulation.clock - clock) / passed)
		speeds.append((sea.simulation.drift - drift) / passed)
	suite._assert(absf(speeds[0] - 1.0) < 0.1 and absf(speeds[1] - 4.6) < 0.46 and speeds[2] > 0.2 and speeds[2] < 0.5 and speeds[3] < 2.3,
		"The sea moves aft at 4.6 m/s, and slowly with reduced motion %s" % [speeds])


func _check_rooms() -> void:
	var rooms: Node = main.interior_manager
	var sim := sea.simulation
	await rooms.travel_to_location("cafe_parisien", false, true)
	var window: OceanSurface = rooms.active_interior_instance.get_node("LocalOceanHorizon")
	await suite.process_frame
	var steps := sim.steps
	var frame := Engine.get_process_frames()
	for _i in 20:
		await suite.process_frame
	var share := float(sim.steps - steps) / (Engine.get_process_frames() - frame)
	suite._assert(window.simulation == sim and window.is_watched() and not sea.is_watched() and share > 0.3 and share < 0.7,
		"A room's window shows the same sea, worked out every other frame (%.2f)" % share)
	await rooms.travel_to_location("boiler_room", false, true)
	await suite.process_frame
	steps = sim.steps
	var clock := sim.clock
	for _i in 10:
		await suite.process_frame
	var still := sim.steps == steps and sim.clock == clock
	await rooms.exit_current_interior(false, true)
	for _i in 5:
		await suite.process_frame
	suite._assert(still and sim.steps > steps, "The sea stops in the Boiler Room, where none can be seen, and starts again on deck")


func _check_quality() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var seen: Array[int] = []
	for level: int in [quality.LOW, quality.MEDIUM, quality.HIGH, quality.ULTRA]:
		quality.set_level(level, false)
		seen.append(sea.mesh.surface_get_array_len(0))
	quality.set_level(quality.LOW, false)
	var often := [sea._every]
	quality.set_level(quality.HIGH, false)
	often.append(sea._every)
	suite._assert(seen[0] < seen[1] and seen[1] < seen[2] and seen[2] < seen[3] and often == [2, 1], "Each quality level has a finer sea %s" % [seen])


## Rendered runs only: the maps on the graphics card agree with the sea that scripts ask about,
## what the simulation costs, and three pictures 0.4 s apart to judge the movement.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	sea = main_scene.get_node("OceanSurface")
	var sim := sea.simulation
	main_scene.get_node("UILayer").hide()
	await tool.create_timer(3.0).timeout
	sea.set_process(false)
	var device := RenderingServer.get_rendering_device()
	# One step at a time that is known exactly.
	sim._step(fmod(sim.clock, OceanWaves.PERIOD), 0.0, OceanWaves.gains(sim.night))
	await tool.process_frame
	await tool.process_frame
	var maps: Array[Image] = []
	for layer in 3:
		maps.append(Image.create_from_data(256, 256, false, Image.FORMAT_RGBAH, device.texture_get_data(sim.displacement.texture_rd_rid, layer)))
	var worst := 0.0
	var square := 0.0
	var power := 0.0
	var top := -9.0
	for i in 60:
		var rest := Vector2(fmod(i * 37.7, 300.0) - 150.0, fmod(i * 61.3, 400.0) - 200.0)
		var there := Vector3.ZERO
		for layer in 2:
			there += _read(maps[layer], (rest - Vector2(0, sim.drift)) / OceanWaves.LENGTHS[layer])
		var here := OceanWaves.shared().offset(rest, sim.clock, sim.drift, sim.night)
		worst = maxf(worst, here.distance_to(there))
		square += here.distance_squared_to(there)
		power += there.length_squared()
	var shares: Array[String] = []
	for layer in 3:
		var sum := 0.0
		for y in range(0, 256, 2):
			for x in range(0, 256, 2):
				var c := maps[layer].get_pixel(x, y)
				sum += c.g * c.g
				top = maxf(top, c.g)
		shares.append("%.3f" % sqrt(sum / 16384.0))
	print("ocean %s: script against map, worst %.3f m, rms %.3f of %.3f m; heights rms %s, top %.2f" % [time, worst, sqrt(square / 60.0), sqrt(power / 60.0), shares, top])
	if square > power * 0.03:
		push_error("The sea in OceanWaves differs from the maps")
	for layer in 3:
		var foam := Image.create_from_data(256, 256, false, Image.FORMAT_RGBAH, device.texture_get_data(sim.slopes.texture_rd_rid, layer).slice(0, 256 * 256 * 8))
		var covered := 0
		var slope := 0.0
		for y in range(0, 256, 2):
			for x in range(0, 256, 2):
				covered += int(foam.get_pixel(x, y).a > 0.3)
				slope += foam.get_pixel(x, y).b
		print("  cascade %d: foam on %.2f %%, slope squared %.4f" % [layer, covered / 163.84, slope / 16384.0])
	sea.set_process(true)
	await tool.create_timer(0.5).timeout
	var begun := 0
	for i in device.get_captured_timestamps_count():
		if device.get_captured_timestamp_name(i) == "ocean_start":
			begun = device.get_captured_timestamp_gpu_time(i)
		elif device.get_captured_timestamp_name(i) == "ocean_end":
			print("  simulation: %.3f ms GPU" % ((device.get_captured_timestamp_gpu_time(i) - begun) * 1e-6))
	await tool._pose(VIEWS[6], Transform3D.IDENTITY)
	await tool._settle(12)
	for i in 3:
		await tool._capture("motion_%s_%d" % [time, i])
		await tool.create_timer(0.4).timeout
	await tool._release_camera()
	for id: String in WINDOWS:
		await main_scene.interior_manager.travel_to_location(id, false, true)
		await tool.create_timer(1.0).timeout
		main_scene.player.set_physics_process(false)
		await tool._pose(WINDOWS[id], main_scene.interior_manager.active_space.global_transform)
		await tool._settle(24)
		await tool._capture("m4_ocean_%s_%s" % [WINDOWS[id][0], time])
	main_scene.player.set_physics_process(true)
	await main_scene.interior_manager.travel_to_location(LOCATION, false, true)


func _read(map: Image, uv: Vector2) -> Vector3:
	var at := Vector2(fposmod(uv.x, 1.0), fposmod(uv.y, 1.0)) * 256.0 - Vector2(0.5, 0.5)
	var low := at.floor()
	var part := at - low
	var found := Color(0, 0, 0, 0)
	for y in 2:
		for x in 2:
			found += map.get_pixel(posmod(int(low.x) + x, 256), posmod(int(low.y) + y, 256)) * ((part.x if x else 1.0 - part.x) * (part.y if y else 1.0 - part.y))
	return Vector3(found.r, found.g, found.b)
