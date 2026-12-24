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


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene



## Rendered runs only: the maps on the graphics card agree with the sea that scripts ask about,
## what the simulation costs, and three pictures 0.4 s apart to judge the movement.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	var sea: OceanSurface = main_scene.get_node("OceanSurface")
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
