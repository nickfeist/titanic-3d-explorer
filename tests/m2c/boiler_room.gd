extends RefCounted

## Checks and review cameras for Boiler Room 6.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const LOCATION := "boiler_room"
const SPACE := "Boiler Room 6"
## The marker that brings visitors here, or empty for the space the map arrives in.
const ARRIVAL := &""
const SURFACE := "steel"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["from_door", Vector3(0, 0.05, -6.6), 180, -2],
	["forward_stokehold", Vector3(-7.5, 0.05, -4.1), -105, 0],
	["aisle", Vector3(0, 0.05, -2.0), 180, 0],
	["aft_stokehold", Vector3(-7.5, 0.05, 4.55), -75, 0],
	["watertight_door", Vector3(2.7, 0.05, 4.3), 180, -4],
	["exit_door", Vector3(0, 0.05, -5.0), 0, -2],
]
## [name, points]. The player capsule walks each one in both directions.
const ROUTES := [
	["centre aisle", [Vector3(0, 0.05, -6.6), Vector3(0, 0.05, 4.5)]],
	["forward stokehold", [Vector3(-9.6, 0.05, -4.1), Vector3(9.6, 0.05, -4.1)]],
	["aft stokehold", [Vector3(-9.6, 0.05, 4.5), Vector3(9.6, 0.05, 4.5)]],
	["to the watertight door", [Vector3(0, 0.05, 4.5), Vector3(2.7, 0.05, 4.5), Vector3(2.7, 0.05, 8.6)]],
]


## Extra checks. `suite` is tests/run.gd: use suite._assert(condition, message),
## suite._physics(frames) and suite._walk_to(player, point). The visitor is already here.
func check(suite: SceneTree, main: Node, space: Node3D) -> void:
	var room: Node3D = main.interior_manager.active_interior_instance
	suite._assert(room.find_child("LocalOceanHorizon", true, false) == null and main.atmosphere._room_horizon == null, "No sea in the Boiler Room")
	var sun: DirectionalLight3D = main.get_node("SunLight")
	suite._assert(sun.layers == 1 and not space.get_node("RoomLighting").live_sun, "No sunlight in the Boiler Room")
	# Day and night are the same down here.
	var state := suite.root.get_node("GameState")
	var energies: Array = []
	for night in [false, true]:
		state.set_night(night, false)
		energies.append([main.atmosphere._env.ambient_light_energy] + space.find_children("*", "Light3D", true, false).map(
			func(light: Light3D) -> float: return light.light_energy if light.visible else 0.0))
	state.set_night(false, false)
	suite._assert(energies[0] == energies[1], "Boiler Room lamps ignore day and night")
	# How much room the aisle leaves: slide sideways until something is touched.
	var player: CharacterBody3D = main.player
	var spare := [0.0, 0.0]
	for i in 2:
		player.global_position = space.to_global(Vector3(0, 0.05, 0.2))
		await suite._physics(4)
		while not player.test_move(player.global_transform, Vector3(0.01, 0, 0) * (1 if i else -1)) and spare[i] < 2.0:
			player.global_position.x += 0.01 if i else -0.01
			spare[i] += 0.01
	suite._assert(minf(spare[0], spare[1]) >= 0.4, "Boiler aisle leaves %.2f m to port and %.2f m to starboard" % spare)
