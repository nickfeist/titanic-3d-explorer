extends RefCounted

## Light and air in the enclosed rooms. The views stand in five room files, so `capture`
## goes round them itself: tests/capture_m3.gd and tests/time_views.gd both call it.

const LOCATION := "boat_deck"
const VIEWS := []
## [room, marker of a second space or "", view, feet, yaw, pitch, times of day]
const TOUR := [
	["grand_staircase", &"", "stairs_gallery", Vector3(-4.3, 2.93, -2.2), 236, 0, ["day", "night"]],
	["grand_staircase", &"", "stairs_floor", Vector3(1.2, 0.05, 6.5), 4, -5, ["day", "night"]],
	["boiler_room", &"", "boiler_furnace", Vector3(-2.9, 0.05, -4.2), 232, 2, ["night"]],
	["boiler_room", &"", "boiler_stokehold", Vector3(3.6, 0.05, -4.6), 97, -2, ["night"]],
	["cafe_parisien", &"", "cafe", Vector3(-1.3, 0.05, -4.6), 212, -6, ["day", "night"]],
	["second_class", &"", "library", Vector3(5.5, 0.05, -4.9), 140, -8, ["day", "night"]],
	["second_class", &"StateroomArrival", "stateroom", Vector3(-0.8, 0.05, -0.9), 250, -10, ["day", "night"]],
	["third_class", &"", "general_room", Vector3(-1.6, 0.05, -3.0), 232, -6, ["day", "night"]],
	["third_class", &"CabinArrival", "cabin", Vector3(-0.95, 0.05, 0.0), 262, -8, ["day", "night"]],
	["marconi_room", &"", "marconi", Vector3(-0.7, 0.05, 1.3), 316, -10, ["day", "night"]],
]


func capture(tool: SceneTree, main: Node, _space: Node3D, time: String) -> void:
	var imgr: Node = main.interior_manager
	var only := OS.get_environment("ROOM_VIEW")
	main.get_node("UILayer").hide()
	for stop: Array in TOUR:
		if time not in stop[6] or (only and not (stop[2] as String).begins_with(only)):
			continue
		main.player.set_physics_process(true)
		if imgr.active_interior_id != stop[0] or stop[1]:
			await imgr.travel_to_location(stop[0], false, true)
			if stop[1]:
				await imgr.travel_within_interior(stop[1], "", "", true)
			await tool.create_timer(1.5).timeout
		main.player.set_physics_process(false)
		await tool._pose([stop[2], stop[3], stop[4], stop[5]], imgr.active_space.global_transform)
		await tool._shoot("m4_rooms", stop[2], time)
	main.player.set_physics_process(true)
	if imgr.is_indoors:
		await imgr.exit_current_interior(false, true)


func check(_suite: SceneTree, _main: Node, _space: Node3D) -> void:
	pass
