extends RefCounted

## Light and lens: views where exposure, colour tables, shadows and air must agree, and checks
## of what ShipLook and the quality levels promise. Rooms are photographed by capture().

const LOCATION := "boat_deck"
const VIEWS := [
	["boat_deck", Vector3(8.1, 18.08, -62.5), 18, -2],
	["davits", Vector3(8.4, 17.9, 30.0), -25, -6],
	["well_deck", Vector3(7.4, 10.5, -91.0), 82, 8],
	["promenade", Vector3(11.8, 14.80, -8.0), 172, -3],
	{"name": "person", "from": Vector3(8.6, 19.4, -64.4), "to": Vector3(7.0, 18.9, -66.4), "fov": 38.0},
	{"name": "orbit", "orbit": [132.0, 11.0, 205.0]},
]
## [name, place, arrival marker, feet, yaw, pitch], in the room's own frame.
const ROOMS := [
	["staircase", "grand_staircase", &"", Vector3(0.2, 0.05, 6.0), 50, -8],
	["cabin", "second_class", &"StateroomArrival", Vector3(-0.55, 0.05, -1.1), 213, -22],
	["boilers", "boiler_room", &"", Vector3(0, 0.05, -6.6), 180, -6],
	["cafe_window", "cafe_parisien", &"", Vector3(-0.5, 0.05, 1.9), -38, -8],
]

var suite: SceneTree
var main: Node
var state: Node
var look: ShipLook
var env: Environment


func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	main_scene.get_node("UILayer").hide()
	var rooms: Node = main_scene.interior_manager
	main_scene.player.set_physics_process(false)
	for room: Array in ROOMS:
		await rooms.travel_to_location(room[1], false, true)
		if room[2] != &"":
			await rooms.travel_within_interior(room[2], "", "", true)
		main_scene.player.global_position = rooms.active_space.global_transform * (room[3] as Vector3)
		main_scene.player.set_look_angles(deg_to_rad(room[4]), deg_to_rad(room[5]))
		await tool._settle(40)
		await tool._capture("m4_look_%s_%s" % [room[0], time])
	await rooms.travel_to_location(LOCATION, false, true)


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	look = main.atmosphere.look
	env = main.get_node("WorldEnvironment").environment
	await _check_places()
	await _check_adaptation()
	await _check_shade()
	_check_levels()
	_check_floor()
	_check_tables()


func _check_places() -> void:
	var rooms: Node = main.interior_manager
	var seen := []
	var settled := true
	for night: bool in [false, true]:
		state.set_night(night, false)
		for place: String in ["boat_deck", "boiler_room", "cafe_parisien"]:
			await rooms.travel_to_location(place, false, true)
			await suite.process_frame
			seen.append([look.weights(), env.volumetric_fog_enabled])
			settled = settled and look.unsettled == 0.0 and is_equal_approx(env.tonemap_exposure, look.exposure)
	await rooms.travel_to_location(LOCATION, false, true)
	var room := [Vector3(0, 0, 1), false]
	suite._assert(seen == [[Vector3(1, 0, 0), true], room, room, [Vector3(0, 1, 0), true], room, room],
		"Each place and time has its own colours, and no haze is drawn in rooms %s" % [seen])
	suite._assert(settled and not look.adapts, "Tests and captures see a settled exposure at once")


func _check_adaptation() -> void:
	var rooms: Node = main.interior_manager
	state.set_night(false, false)
	look.settle()
	look.adapts = true
	var peaks := []
	var within := true
	for night: bool in [false, true]:
		state.set_night(night, false)
		await rooms.travel_to_location("boiler_room", false, true)
		look.settle()
		await rooms.travel_to_location(LOCATION, false, true)
		var settled := ShipLook.NIGHT if night else ShipLook.DAY
		var first := env.tonemap_exposure / settled
		var last := first
		var steady := true
		for _i in 900:
			look._step(1.0 / 60.0)
			var now := env.tonemap_exposure / settled
			steady = steady and absf(now - 1.0) <= absf(last - 1.0) + 0.0001
			within = within and env.tonemap_exposure >= ShipLook.LIMITS.x and env.tonemap_exposure <= ShipLook.LIMITS.y
			last = now
		peaks.append([snappedf(first, 0.01), snappedf(last, 0.01), steady])
	look.adapts = false
	suite._assert(within and peaks[0][0] > 1.2 and peaks[1][0] < 0.85 and peaks[0][1] == 1.0 and peaks[1][1] == 1.0 and peaks[0][2] and peaks[1][2],
		"From a room, daylight dazzles and the night is dark, and both settle without swinging %s" % [peaks])
	state.set_night(false, false)


func _check_shade() -> void:
	var camera: Camera3D = main.camera_rig._inspect_cam
	main.camera_rig._set_single_camera(camera)
	var seen := []
	for at: Vector3 in [Vector3(11.8, 16.4, -8), Vector3(-11.8, 16.4, -8), Vector3(8.1, 19.7, -62.5), Vector3(0, 16.0, -122)]:
		camera.global_position = at
		look._step(0.0)
		seen.append(is_equal_approx(env.tonemap_exposure, ShipLook.DAY * ShipLook.SHADE))
	main.camera_rig._set_single_camera(main.camera_rig._player_cam)
	suite._assert(seen == [true, true, false, false], "Eyes open a little in the shade of both promenades only %s" % [seen])


func _check_levels() -> void:
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var sun: DirectionalLight3D = main.atmosphere._sun_light
	var ok := true
	for level: int in [quality.LOW, quality.MEDIUM, quality.ULTRA, quality.HIGH]:
		quality.set_level(level, false)
		look._step(0.0)
		var now: Dictionary = quality.current()
		ok = ok and sun.shadow_contact_shadows_allow == now["contact"] and env.volumetric_fog_enabled == now["air"]
		ok = ok and (suite.root.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA) == now["smaa"] and now["contact"] == (level >= quality.HIGH)
	suite._assert(ok, "Contact shadows, haze and edge smoothing follow the quality level")


## Light that reaches a deck at night, reckoned from the lamps and the sky as the engine does,
## at places where visitors walk. The picture is judged by eye; this keeps it from sinking.
func _check_floor() -> void:
	state.set_night(true, false)
	var dark := []
	for at: Vector3 in [Vector3(2.1, 15.3, -118), Vector3(5.4, 14.3, -106), Vector3(7.4, 10.6, -91), Vector3(8.1, 18.1, -62), Vector3(11.8, 14.9, -8), Vector3(8, 17.9, 20), Vector3(8, 10.6, 94), Vector3(3.2, 16.6, 122)]:
		var light: float = env.ambient_light_energy * 0.03
		for lamp: Light3D in main.find_child("DeckLamps", true, false).lights:
			if lamp is OmniLight3D or lamp is SpotLight3D:
				var cone := lamp as SpotLight3D
				var reach: float = cone.spot_range if cone else lamp.omni_range
				var fall: float = cone.spot_attenuation if cone else lamp.omni_attenuation
				var away := lamp.global_position - at
				var far: float = away.length() / reach
				var aim := 1.0
				if cone:
					var off := (1.0 - (-cone.global_basis.z).dot(-away.normalized())) / (1.0 - cos(deg_to_rad(cone.spot_angle)))
					aim = 1.0 - pow(clampf(off, 0.0001, 1.0), 1.0 / cone.spot_angle_attenuation)
				if far < 1.0:
					light += aim * lamp.light_energy * pow(1.0 - pow(far, 4.0), 2.0) * pow(maxf(away.length(), 0.001), -fall) * maxf(away.normalized().y, 0.0)
		light *= env.tonemap_exposure
		if light < 0.035:
			dark.append([at, snappedf(light, 0.001)])
	suite._assert(dark.is_empty(), "At night there is light to walk by on every deck %s" % [dark])
	state.set_night(false, false)


func _check_tables() -> void:
	var ends := []
	for table in look._tables:
		ends.append(table[0].get_luminance() < 0.002 and table[-1].get_luminance() > 0.97 and absf(table[-1].r - table[-1].b) < 0.02)
	suite._assert(ends == [true, true, true] and is_equal_approx(env.adjustment_contrast, ShipLook.FIT), "Black stays black and white stays white in every colour table")
