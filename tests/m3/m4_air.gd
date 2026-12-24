extends RefCounted

## Funnel smoke, steam and breath (Milestone 4, part 09).

const LOCATION := "boat_deck"
const VIEWS := [
	["up_funnel", Vector3(8.1, 18.08, -52.0), 45, 50],
	# After a view close by, so that this person is already breathing.
	{"name": "breath", "from": Vector3(7.4, 19.95, -64.6), "to": Vector3(8.7, 19.75, -65.8), "fov": 50.0},
	{"name": "nest_aft", "from": Vector3(0.6, 30.1, -89.5), "to": Vector3(3.0, 52.0, -20.0), "fov": 75.0},
	{"name": "orbit_beam", "orbit": [90.0, 9.0, 235.0]},
	{"name": "orbit_astern", "orbit": [20.0, 14.0, 225.0]},
	{"name": "title_bow", "from": Vector3(27, 4.0, -188), "to": Vector3(36.5, 19.5, -90), "fov": 46.0},
	{"name": "steam", "from": Vector3(14.0, 36.0, -44.0), "to": Vector3(0.0, 43.0, -52.0), "fov": 45.0},
]

var suite: SceneTree
var main: Node
var state: Node


## Pictures of breath should not depend on luck: people breathe out again and again.
func capture(tests: SceneTree, main_scene: Node, _space: Node3D, _time: String) -> void:
	var puffs: AirPuffs = main_scene.exterior_effects.find_child("AirPuffs", true, false)
	if puffs.has_node("Again"):
		return
	var again := Timer.new()
	again.name = "Again"
	again.wait_time = 1.1
	again.autostart = true
	again.timeout.connect(func() -> void:
		for person: Person in puffs._due:
			puffs._due[person] = 0.0)
	puffs.add_child(again)
	await tests.process_frame


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	var smoke: FunnelSmoke = main.exterior_effects.find_child("FunnelSmoke", true, false)
	var puffs: AirPuffs = main.exterior_effects.find_child("AirPuffs", true, false)
	suite._assert(smoke != null and puffs != null, "Smoke and small clouds are among the effects outdoors")
	_check_funnels(smoke)
	_check_fallback(smoke)
	_check_layers([smoke, puffs])
	await _check_breath(puffs)
	await _check_motion(smoke, puffs)
	state.set_night(false, false)
	state.set_setting("reduced_motion", true, false)


func _check_funnels(smoke: FunnelSmoke) -> void:
	var from_fourth := FunnelSmoke.WORKING.filter(func(rim: Vector3) -> bool: return rim.z > 41.0)
	suite._assert(FunnelSmoke.WORKING.size() == 3 and from_fourth.is_empty() and smoke.WORKING.all(func(rim: Vector3) -> bool: return rim.x == 0.0 and rim.y > 42.0),
		"Only the three working funnels smoke, from their rims")


## A headless run has no RenderingDevice, and then nothing may be drawn or left half made.
func _check_fallback(smoke: FunnelSmoke) -> void:
	var device := RenderingServer.get_rendering_device() != null
	suite._assert(smoke.ready_to_draw == device and smoke.sheet.visible == device and (smoke.effect != null) == device,
		"The smoke is drawn only where there is a RenderingDevice (%s)" % device)


func _check_layers(effects: Array) -> void:
	var wrong := []
	for effect: Node in effects:
		for item: VisualInstance3D in effect.find_children("*", "VisualInstance3D", true, false):
			if item.layers != 1:
				wrong.append(item.name)
	suite._assert(wrong.is_empty(), "No smoke, steam or breath on the rooms' layer %s" % [wrong])


func _check_breath(puffs: AirPuffs) -> void:
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, true)
	await suite._until(func() -> bool: return main.atmosphere.night_blend == 0.0)
	main.player.global_position = Vector3(7.4, 18.2, -64.6)
	var before := puffs.breaths + puffs.own_breaths
	await _wait(puffs, 6.0)
	var by_day := puffs.breaths + puffs.own_breaths - before
	state.set_night(true, true)
	await suite._until(func() -> bool: return main.atmosphere.night_blend == 1.0)
	before = puffs.breaths
	var own := puffs.own_breaths
	await _wait(puffs, 15.0)
	suite._assert(by_day == 0 and puffs.breaths - before >= 2 and puffs.own_breaths > own,
		"Breath is seen at night and not by day (%d by day, %d and own %d at night)" % [by_day, puffs.breaths - before, puffs.own_breaths - own])

	var rooms: Node = main.interior_manager
	await rooms.travel_to_location("cafe_parisien", false, true)
	before = puffs.breaths + puffs.own_breaths
	for _i in 300:
		await suite.process_frame
	var inside := puffs.breaths + puffs.own_breaths - before
	var shown := puffs.is_visible_in_tree()
	await rooms.exit_current_interior(false, true)
	suite._assert(inside == 0 and not shown, "Nobody's breath is seen in rooms")


func _check_motion(smoke: FunnelSmoke, puffs: AirPuffs) -> void:
	state.set_setting("reduced_motion", true, false)
	var own := puffs.own_breaths
	var clock := puffs.clock
	for _i in 900:
		await suite.process_frame
	var slow := puffs.clock - clock
	state.set_setting("reduced_motion", false, false)
	clock = puffs.clock
	for _i in 900:
		await suite.process_frame
	var usual := puffs.clock - clock
	suite._assert(slow < usual * 0.5 and FunnelSmoke.CALM_SPEED <= 0.2 and smoke.clock > 0.0, "Reduced motion slows smoke and steam (%.1f and %.1f s)" % [slow, usual])
	state.set_setting("reduced_motion", true, false)
	own = puffs.own_breaths
	puffs._own_due = 0.0
	for _i in 60:
		await suite.process_frame
	suite._assert(puffs.own_breaths == own, "Reduced motion hides the visitor's own breath")


func _wait(puffs: AirPuffs, seconds: float) -> void:
	var until := puffs.clock + seconds
	await suite._until(func() -> bool: return puffs.clock >= until)
