extends RefCounted

## Milestone 4, part 02: the day sky. Pictures by day, and what a picture cannot show.

const LOCATION := "bow"
const VIEWS := [
	["over_bow", Vector3(2.1, 15.22, -122.0), 12, 10],
	["stern_sun", Vector3(3.2, 16.52, 123.97), 212, 14],
	["funnel_up", Vector3(6.8, 17.86, 71.0), 14, 52],
	["crows_nest", Vector3(0.0, 28.47, -90.4), 300, 2],
	{"name": "orbit_stern", "orbit": [48.0, 4.0, 205.0]},
	{"name": "orbit_port_bow", "orbit": [228.0, 5.0, 225.0]},
	{"name": "title_bow", "from": Vector3(30, 3.4, -194), "to": Vector3(39, 19, -90), "fov": 46.0},
]
## Taken by capture(), with three pictures 4 s apart to judge the movement.
const WINDOW := ["cafe_window", Vector3(0.0, 0.05, -4.6), -80, 2]

var suite: SceneTree
var main: Node
var state: Node
var sky: DaySky
var look: ShaderMaterial


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	sky = main.atmosphere.day_sky
	look = sky.material
	_check_fallback()
	_check_sun()
	_check_air()
	await _check_motion()
	await _check_night()
	await _check_rooms()
	_check_quality()


func _check_fallback() -> void:
	var card: bool = RenderingServer.get_rendering_device() != null
	suite._assert(sky.moving == card and look.get_shader_parameter("clouds_ready") == card and sky._kept.is_empty() == not card and sky._sized.is_empty() == not card,
		"Without a RenderingDevice the sky is clear air, and nothing is left on the graphics card")


func _check_sun() -> void:
	var light: DirectionalLight3D = main.atmosphere._sun_light
	var drawn: Vector3 = look.get_shader_parameter("to_sun")
	var haze: Vector3 = sky.haze.material_override.get_shader_parameter("to_sun")
	var apart := rad_to_deg(drawn.angle_to(light.global_basis.z))
	suite._assert(apart < 0.05 and haze == drawn and absf(rad_to_deg(asin(drawn.y)) - 24.0) < 0.05,
		"The sun stands where its light comes from (%.3f degrees apart)" % apart)


func _check_air() -> void:
	var table: Image = (look.get_shader_parameter("air") as Texture2D).get_image()
	var above := table.get_pixel(128, 0)
	var horizon := table.get_pixel(128, 255)
	var by_sun := table.get_pixel(0, 255)
	suite._assert(table.get_size() == Vector2i(256, 256) and above.b > above.r * 3.0 and horizon.b < horizon.r * 1.6
		and horizon.g > above.g * 3.0 and by_sun.r > by_sun.b and by_sun.g > horizon.g * 1.5,
		"The air is deep blue above, pale at the horizon and warm below the sun")


func _check_motion() -> void:
	var speeds: Array[float] = []
	for reduced: bool in [false, true]:
		state.set_setting("reduced_motion", reduced, false)
		await suite.process_frame
		var clock := sky.clock
		var passed := 0.0
		for _i in 20:
			await suite.process_frame
			passed += minf(sky.get_process_delta_time(), 0.1)
		speeds.append((sky.clock - clock) / passed)
	# The shown maps are shifted to the same moment, so the clouds glide.
	var now := sky._state_now().to_float32_array()
	var period: float = sky._level["period"]
	var whole := Vector2(now[4] + now[6], now[5] + now[7])
	suite._assert(absf(speeds[0] - 1.0) < 0.1 and speeds[1] > 0.1 and speeds[1] < 0.35 and whole.is_equal_approx(DaySky.WIND * period),
		"Clouds drift with the wind, and very slowly with reduced motion %s" % [speeds])


func _check_night() -> void:
	state.set_night(true, false)
	await suite.process_frame
	var clock := sky.clock
	for _i in 5:
		await suite.process_frame
	var dark: bool = look.get_shader_parameter("night_mix") == 1.0 and not sky.haze.visible and sky.clock == clock
	state.set_night(false, false)
	for _i in 5:
		await suite.process_frame
	suite._assert(dark and look.get_shader_parameter("night_mix") == 0.0 and sky.haze.visible and sky.clock > clock,
		"At night nothing of the day sky is drawn, and by day it goes on where it was")


func _check_rooms() -> void:
	var rooms: Node = main.interior_manager
	await rooms.travel_to_location("cafe_parisien", false, true)
	var seen := [sky.watched]
	var window: OceanSurface = rooms.active_interior_instance.get_node("LocalOceanHorizon")
	var shaded: bool = (window.material_override.get_shader_parameter("cloud_shade") != null) == sky.moving
	await rooms.travel_to_location("boiler_room", false, true)
	seen.append(sky.watched)
	await rooms.exit_current_interior(false, true)
	seen.append(sky.watched)
	suite._assert(seen == [true, false, true] and shaded, "The clouds pass the café's windows, and rest while the visitor is in the Boiler Room %s" % [seen])


func _check_quality() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var work: Array[float] = []
	for level: int in [quality.LOW, quality.MEDIUM, quality.HIGH, quality.ULTRA]:
		quality.set_level(level, false)
		var set_now: Dictionary = DaySky.LEVELS[level]
		work.append(pow(set_now["size"], 2) * set_now["steps"] / set_now["period"])
	quality.set_level(quality.HIGH, false)
	suite._assert(work[0] < work[1] and work[1] < work[2] and work[2] < work[3], "Each quality level draws finer clouds")


## Rendered runs only: the cost, whether the clouds move and hold still in the right way, how
## sky and far sea meet, and the café window.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	sky = main_scene.atmosphere.day_sky
	main_scene.get_node("UILayer").hide()
	main_scene.player.set_physics_process(false)
	if time == "day":
		await _time_clouds(tool, "deck")
		await tool._pose(VIEWS[0], Transform3D.IDENTITY)
		var pictures: Array[Image] = []
		for i in 3:
			await tool._settle(4)
			await tool._capture("m4_sky_motion_%d" % i)
			pictures.append(tool.root.get_texture().get_image())
			await tool.create_timer(4.0).timeout
		var moved := _difference(pictures[0], pictures[1])
		print("day sky: pictures 4 s apart differ by %.4f" % moved)
		if moved < 0.002:
			push_error("The clouds do not move")
		for yaw: int in [0, 90, 180, 270]:
			# The mast is in the way of looking aft from the Crow's Nest.
			await tool._pose(["horizon", Vector3(3.2, 16.52, 123.97) if yaw == 180 else Vector3(0.0, 28.47, -90.4), yaw, 0], Transform3D.IDENTITY)
			await tool._settle(6)
			_meet(tool.root.get_texture().get_image(), yaw)
		await main_scene.interior_manager.travel_to_location("cafe_parisien", false, true)
		await tool.create_timer(1.0).timeout
		main_scene.player.set_physics_process(false)
		await tool._pose(WINDOW, main_scene.interior_manager.active_space.global_transform)
		await tool._settle(24)
		await tool._capture("m4_sky_cafe_window_day")
		await _time_clouds(tool, "room")
		main_scene.player.set_physics_process(true)
		await main_scene.interior_manager.travel_to_location(LOCATION, false, true)


func _time_clouds(tool: SceneTree, where: String) -> void:
	var device := RenderingServer.get_rendering_device()
	var spent: Array[float] = []
	for _i in 60:
		await tool.process_frame
		var begun := 0
		var sum := 0.0
		for i in device.get_captured_timestamps_count():
			if device.get_captured_timestamp_name(i) == "day_sky_start":
				begun = device.get_captured_timestamp_gpu_time(i)
			elif device.get_captured_timestamp_name(i) == "day_sky_end":
				sum += (device.get_captured_timestamp_gpu_time(i) - begun) * 1e-6
		spent.append(sum)
	var mean: float = spent.reduce(func(a: float, b: float) -> float: return a + b) / spent.size()
	print("day sky: clouds, %s: mean %.3f ms GPU, at most %.3f ms" % [where, mean, spent.max()])


func _difference(a: Image, b: Image) -> float:
	var sum := 0.0
	for x in range(0, a.get_width(), 16):
		for y in range(0, a.get_height() / 2, 16):
			sum += absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance())
	return sum / (a.get_width() / 16.0 * a.get_height() / 32.0)


## The largest step in the mean brightness of rows near the horizon.
func _meet(picture: Image, yaw: int) -> void:
	var middle := picture.get_height() / 2
	var rows: Array[Color] = []
	for y in range(middle - 14, middle + 22):
		var sum := Color(0, 0, 0)
		for x in range(8, picture.get_width(), 24):
			sum += picture.get_pixel(x, y)
		rows.append(sum / (picture.get_width() / 24))
	var step := 0.0
	for i in range(1, rows.size()):
		step = maxf(step, absf(rows[i].get_luminance() - rows[i - 1].get_luminance()))
	print("day sky: horizon at yaw %d: sky %s, sea %s, largest step between rows %.3f" % [yaw, rows[0].to_html(false), rows[-1].to_html(false), step])
	if step > 0.12:
		push_error("Sky and sea do not meet softly")
