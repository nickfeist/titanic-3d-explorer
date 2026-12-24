extends RefCounted

## Light and air in the enclosed rooms. The staircase is seen as in any other set. The views in
## the other room files are in TOUR, and `capture` goes round them: tests/capture_m3.gd and
## tests/time_views.gd both call it.

const LOCATION := "grand_staircase"
const VIEWS := [
	["stairs_gallery", Vector3(-4.3, 2.93, -2.2), 236, 0],
	["stairs_floor", Vector3(1.2, 0.05, 6.5), 4, -5],
]
## [room, marker of a second space or "", view, feet, yaw, pitch, times of day]
const TOUR := [
	["boiler_room", &"", "boiler_furnace", Vector3(-2.9, 0.05, -4.2), 232, 2, ["night"]],
	["boiler_room", &"", "boiler_stokehold", Vector3(3.6, 0.05, -4.6), 97, -2, ["night"]],
	["cafe_parisien", &"", "cafe", Vector3(-1.3, 0.05, -4.6), 212, -6, ["day", "night"]],
	["second_class", &"", "library", Vector3(5.5, 0.05, -4.9), 140, -8, ["day", "night"]],
	["second_class", &"StateroomArrival", "stateroom", Vector3(-0.8, 0.05, -0.9), 250, -10, ["day", "night"]],
	["third_class", &"", "general_room", Vector3(-1.6, 0.05, -3.0), 232, -6, ["day", "night"]],
	["third_class", &"CabinArrival", "cabin", Vector3(-0.95, 0.05, 0.0), 262, -8, ["day", "night"]],
	["marconi_room", &"", "marconi", Vector3(-0.7, 0.05, 1.3), 316, -10, ["day", "night"]],
]

var suite: SceneTree
var main: Node
var state: Node
var quality: Node


func capture(tool: SceneTree, ship: Node, _space: Node3D, time: String) -> void:
	var imgr: Node = ship.interior_manager
	var only := OS.get_environment("ROOM_VIEW")
	ship.get_node("UILayer").hide()
	for stop: Array in TOUR:
		if time not in stop[6] or (only and not (stop[2] as String).begins_with(only)):
			continue
		ship.player.set_physics_process(true)
		if imgr.active_interior_id != stop[0] or stop[1]:
			await imgr.travel_to_location(stop[0], false, true)
			if stop[1]:
				await imgr.travel_within_interior(stop[1], "", "", true)
			await tool.create_timer(1.5).timeout
		ship.player.set_physics_process(false)
		await tool._pose([stop[2], stop[3], stop[4], stop[5]], imgr.active_space.global_transform)
		await tool._shoot("m4_rooms", stop[2], time)
	ship.player.set_physics_process(true)
	await imgr.travel_to_location(LOCATION, false, true)
	await tool.create_timer(1.5).timeout


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	quality = suite.root.get_node("GraphicsQuality")
	var imgr: Node = main.interior_manager
	var seen := {}
	var sun: Vector3 = -main.get_node("SunLight").global_basis.z
	suite._assert(sun.distance_to(RoomAir.SUN_WAY) < 0.002, "Shafts follow the sun by day %s" % sun)
	for stop: Array in [[LOCATION, &"", "stairs"]] + TOUR:
		if seen.has(stop[0] + stop[1]):
			continue
		state.set_night(false, false)
		await imgr.travel_to_location(stop[0], false, true)
		if stop[1]:
			await imgr.travel_within_interior(stop[1], "", "", true)
		var air: RoomAir = imgr.active_space.get_node("RoomAir")
		seen[stop[0] + stop[1]] = true
		_check_place(stop[2], imgr.active_space, air)
		_check_levels(stop[2], air)
		await _check_still(stop[2], air)
		if stop[0] == "boiler_room":
			await _check_fires(imgr.active_space, air)
		elif stop[0] == "marconi_room":
			await _check_spark(imgr.active_space, air)
	await main.camera_rig.enter_orbit(true)
	var inside: Array = suite.root.find_children("*", "RoomAir", true, false)
	var hidden := inside.all(func(air: Node3D) -> bool: return not air.is_visible_in_tree() and not air.is_processing())
	await main.camera_rig.exit_orbit(true)
	await imgr.exit_current_interior(false, true)
	await suite.process_frame
	suite._assert(seen.size() == 8 and inside.size() == 1 and hidden and suite.root.find_children("*", "RoomAir", true, false).is_empty(),
		"No room's air is drawn or runs from orbit, and none is left on deck")


func _check_place(id: String, space: Node3D, air: RoomAir) -> void:
	var drawn := air.find_children("*", "VisualInstance3D", true, false)
	var ok := drawn.size() >= air.parts.size() and drawn.all(func(n: VisualInstance3D) -> bool:
		return n.layers == 2 and (not n is Light3D or n.light_cull_mask == 2))
	# Another space of the same room, if there is one, has its own air, at rest.
	for other: RoomAir in main.interior_manager.active_interior_instance.find_children("*", "RoomAir", true, false):
		var here := other == air
		ok = ok and other.is_visible_in_tree() == here and other.is_processing() == here
	var quads := 0
	for part: GeometryInstance3D in air.parts.values():
		if part is MultiMeshInstance3D:
			quads += part.multimesh.instance_count
	var lights := air.find_children("*", "Light3D", true, false).size()
	ok = ok and quads <= 420 and air.parts.size() <= 5 and lights == (1 if id == "marconi" else 0)
	suite._assert(ok, "%s: air on layer 2, only in its own space, %d draws, %d quads, %d lights" % [id, air.parts.size(), quads, lights])


func _check_levels(id: String, air: RoomAir) -> void:
	var counts: Array[int] = []
	var ok := true
	for level: int in [quality.LOW, quality.MEDIUM, quality.HIGH]:
		quality.set_level(level, false)
		for name: String in ["shafts", "dust", "shimmer"]:
			if air.parts.has(name):
				ok = ok and air.parts[name].visible == (level != quality.LOW and not (name == "shimmer" and state.is_reduced_motion()))
		if air.parts.has("dust"):
			counts.append(air.parts["dust"].multimesh.visible_instance_count)
	quality.set_level(quality.HIGH, false)
	if counts:
		ok = ok and counts[0] == 0 and counts[1] < counts[2]
	if air.parts.has("shafts"):
		state.set_night(true, false)
		ok = ok and not air.parts["shafts"].visible and not air.parts["dust"].visible
		state.set_night(false, false)
		ok = ok and air.parts["shafts"].visible
	suite._assert(ok, "%s: Low has no shafts, dust or shimmer, and night no sunlight %s" % [id, counts])


func _check_still(id: String, air: RoomAir) -> void:
	state.set_setting("reduced_motion", true, false)
	var held := air.clock
	await suite._physics(10)
	var still := air.clock == held
	state.set_setting("reduced_motion", false, false)
	await suite._until(func() -> bool: return air.clock > held)
	var moved := air.clock > held
	state.set_setting("reduced_motion", true, false)
	suite._assert(still and moved, "%s: the air holds still with reduced motion, and moves without it" % id)


func _check_fires(space: Node3D, air: RoomAir) -> void:
	var lighting: RoomLighting = space.get_node("RoomLighting")
	var hearths: Array = space.find_children("*", "OmniLight3D", true, false).filter(func(l: Node) -> bool: return l.has_meta("fire_energy"))
	var doors := hearths.all(func(l: Node3D) -> bool: return Array(air.fires).any(func(at: Vector3) -> bool: return Vector2(at.x - l.position.x, at.z - l.position.z).length() < 0.3))
	var ok := air.coals.size() == 2
	for strength: float in [0.92, 1.0, 1.08]:
		for i in 90: # Longer than a light needs to join in.
			lighting.set_fire(strength, 1.0 / 60.0)
		var near: Array = hearths.map(func(l: Light3D) -> float: return l.light_energy / float(l.get_meta("fire_energy")))
		ok = ok and near.filter(func(share: float) -> bool: return is_equal_approx(share, strength)).size() >= 2
		ok = ok and air.coals.all(func(coal: ShaderMaterial) -> bool: return is_equal_approx(coal.get_shader_parameter("fire"), strength))
	suite._assert(ok and doors and hearths.size() == 6, "The coals, and the light before each open door, rise and fall together")
	state.set_setting("reduced_motion", false, false)
	var stirred := {}
	await suite._until(func() -> bool:
		for i in air.ages.size():
			if air.ages[i] < 0.5:
				stirred[i] = true
		return stirred.size() == 3
	)
	var hot: bool = air.parts["shimmer"].visible
	state.set_setting("reduced_motion", true, false)
	suite._assert(stirred.size() == 3 and hot and not air.parts["embers"].visible and not air.parts["shimmer"].visible,
		"Embers fall at the three furnaces being stoked, and neither they nor the shimmer with reduced motion %s" % [stirred.keys()])


func _check_spark(space: Node3D, air: RoomAir) -> void:
	var key: Node = space.find_children("*", "MiniInteraction", true, false).filter(func(n: Node) -> bool: return n.has_signal("morse_changed"))[0]
	state.set_setting("reduced_motion", false, false)
	var dark := not air.spark_light.visible
	key.marks = "."
	key.morse_changed.emit()
	await suite._until(func() -> bool: return air.spark >= 1.0)
	var lit := air.spark_light.visible and air.parts["spark"].visible
	await suite._until(func() -> bool: return air.spark <= 0.0)
	var out := not air.spark_light.visible
	key.marks = ""
	key.morse_changed.emit()
	state.set_setting("reduced_motion", true, false)
	key.marks = "-"
	key.morse_changed.emit()
	await suite._physics(20)
	var calm := not air.spark_light.visible
	key.marks = ""
	key.morse_changed.emit()
	suite._assert(dark and lit and out and calm, "The spark lights with a mark of the key, goes out after it, and stays dark with reduced motion")
