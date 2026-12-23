extends RefCounted

## Checks and review cameras for Boiler Room 6.
## All positions are metres from this space's own origin. Only this space's feature
## needs to edit this file. tests/run.gd, capture_m2c.gd and benchmark_m2c.gd read it.

const Story := preload("res://tests/m2c/story_markers.gd")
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
	["open_furnace", Vector3(-1.9, 0.05, -4.7), 192, -8],
	["exit_door", Vector3(0, 0.05, -5.0), 0, -2],
	["aisle_forward", Vector3(0, 0.05, 4.6), 0, 0],
	["steam_lines", Vector3(0, 0.05, 2.6), 180, 40],
	["boiler_front_close", Vector3(2.75, 0.05, -3.6), 180, -10],
	["signals", Vector3(0, 0.05, 4.0), 180, 6],
	["signals_close", Vector3(-0.05, 0.05, 5.02), 180, 10],
	["door_works_close", Vector3(2.6, 0.05, 7.15), -140, 14],
	["door_lever_close", Vector3(2.55, 0.05, 7.6), -90, -8],
	["gauges", Vector3(1.5, 0.05, -4.2), 176, 30],
	["door_raised", Vector3(2.7, 0.05, 6.4), 180, 30],
	["ash_ejector", Vector3(3.3, 0.05, 4.2), -145, -10],
	["escape_ladder", Vector3(-3.9, 0.05, 4.55), 118, 16],
	["bunker_coal", Vector3(4.2, 0.05, -3.7), 25, -20],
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
	_check_watertight_door(suite, space)
	await _check_firelight(suite, main, space, state)
	# The brass marker at the furnaces, where Barrett stood.
	await Story.check_marker(suite, main, space, "FurnaceHotspot", LOCATION, Vector3(2.5, 0.05, 4.7), ROUTES)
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


## The three parts that Milestone 3 will move. Each must turn or slide about its own
## origin, and the raised leaf must have a clear drop to the plates.
func _check_watertight_door(suite: SceneTree, space: Node3D) -> void:
	var parts := {}
	for part: String in ["WatertightDoorLeaf", "WatertightDoorLever", "WatertightDoorClutch"]:
		var found := space.find_children(part, "MeshInstance3D", true, false)
		suite._assert(found.size() == 1 and found[0].mesh.get_faces().size() > 0, "%s is one separate mesh" % part)
		if found.size() != 1:
			return
		parts[part] = found[0]
	var leaf: MeshInstance3D = parts["WatertightDoorLeaf"]
	var to_space := space.global_transform.affine_inverse() * leaf.global_transform
	var box := leaf.get_aabb()
	suite._assert(to_space.basis.is_equal_approx(Basis.IDENTITY) and absf(box.position.y) < 0.002 and absf(box.get_center().x) < 0.002
		and to_space.origin.distance_to(Vector3(2.7, 2.06, 8.212)) < 0.01, "Door leaf is raised, with its pivot in the middle of its lower edge")
	suite._assert(box.size.x > 1.24 and box.size.y > 2.05, "Door leaf covers the opening once it is down (%.2f by %.2f m)" % [box.size.x, box.size.y])
	var lever: MeshInstance3D = parts["WatertightDoorLever"]
	var clutch: MeshInstance3D = parts["WatertightDoorClutch"]
	var arm := lever.get_aabb()
	suite._assert(arm.has_point(Vector3.ZERO) and arm.end.y > 0.45 and arm.position.y > -0.06, "Door lever turns about the boss at its foot")
	var collar := clutch.get_aabb()
	suite._assert(collar.has_point(Vector3.ZERO) and absf(collar.get_center().x) < 0.005 and absf(collar.get_center().y) < 0.005,
		"Door clutch slides along the middle of its shaft")

	# Follow every corner of the leaf down, then every corner of what stands still up.
	var drop := to_space.origin.y - 0.004
	var still := PackedVector3Array()
	var zone := AABB(Vector3(1.9, -0.05, 7.9), Vector3(1.6, 4.6, 0.6))
	for mi: MeshInstance3D in space.find_children("*", "MeshInstance3D", true, false):
		if mi in parts.values():
			continue
		var at := space.global_transform.affine_inverse() * mi.global_transform
		var faces := mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var tri := AABB(at * faces[i], Vector3.ZERO).expand(at * faces[i + 1]).expand(at * faces[i + 2])
			if tri.intersects(zone):
				for j in 3:
					still.append(at * faces[i + j])
	var moving := to_space * leaf.mesh.get_faces()
	var hits := _swept_hits(moving, still, Vector3.DOWN * drop) + _swept_hits(still, moving, Vector3.UP * drop)
	suite._assert(still.size() > 3000 and hits == 0, "Door leaf falls %.2f m clear of everything (%d hits)" % [drop, hits])
	# The same test must notice an obstacle, or it proves nothing.
	var bar := BoxMesh.new()
	bar.size = Vector3(0.3, 0.02, 0.02)
	var blocked := Transform3D(Basis.IDENTITY, Vector3(2.7, 1.0, 8.2)) * bar.get_faces()
	suite._assert(_swept_hits(moving, blocked, Vector3.DOWN * drop) + _swept_hits(blocked, moving, Vector3.UP * drop) > 0, "The drop check notices a bar in the way")


func _swept_hits(points: PackedVector3Array, surface: PackedVector3Array, path: Vector3) -> int:
	var solid := TriangleMesh.new()
	solid.create_from_faces(surface)
	var seen := {}
	var hits := 0
	for p in points:
		if not seen.has(p):
			seen[p] = true
			if not solid.intersect_segment(p, p + path).is_empty():
				hits += 1
	return hits


## Firelight settings in room_lighting.gd, and that rooms which do not set them are unchanged.
func _check_firelight(suite: SceneTree, main: Node, space: Node3D, state: Node) -> void:
	var lighting: RoomLighting = space.get_node("RoomLighting")
	var plain := RoomLighting.new()
	suite._assert(plain.fixed_blend == -1.0 and plain.primary_color == RoomLighting.PRIMARY_DEFAULT and plain.flicker == 0.0,
		"Firelight settings are off by default")
	plain.free()
	_check_defaults(suite)

	var paints := lighting.shells.filter(func(m: ShaderMaterial) -> bool: return m.has_meta("room_surface"))
	var fires: Array = lighting._glowing.filter(func(e: Array) -> bool: return e[3])
	suite._assert(lighting.fixed_blend == 0.0 and lighting.flicker > 0.0 and lighting.flicker <= 0.12 and lighting.is_processing()
		and paints.size() > 4 and fires.size() == 3 and lighting._fires.size() == 6, "Boiler Room has firelight, glowing furnaces and six fire lights")
	var looks: Array = []
	for night in [false, true]:
		state.set_night(night, false)
		main.atmosphere._apply_blend(1.0 if night else 0.0)
		lighting.set_fire(1.0, 0.0)
		looks.append([lighting.ambient(1.0 if night else 0.0)] + paints.map(func(m: ShaderMaterial) -> Array: return ["night_mix", "day_gain", "day_lamp_share", "day_light"].map(
			func(p: String) -> Variant: return m.get_shader_parameter(p))) + lighting._glowing.map(
			func(e: Array) -> Array: return [e[0].emission, e[0].emission_energy_multiplier]))
	state.set_night(false, false)
	main.atmosphere._apply_blend(0.0)
	var warm := Vector3(lighting.primary_color.r, lighting.primary_color.g, lighting.primary_color.b)
	suite._assert(looks[0] == looks[1] and paints.all(func(m: ShaderMaterial) -> bool:
		return m.get_shader_parameter("day_lamp_share") == 1.0 and m.get_shader_parameter("day_light") == warm), "Baked firelight and lamps are the same by day and night")
	suite._assert(fires.all(func(e: Array) -> bool: return e[0].emission == lighting.primary_color), "Fires take the firelight colour")

	# The sky must not reach the room, as ambient light or as a reflection.
	var open_to_sky := []
	for mi: MeshInstance3D in space.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is BaseMaterial3D and not mat.disable_ambient_light:
				open_to_sky.append(mat.resource_name)
	var probes := space.find_children("*", "ReflectionProbe", true, false)
	suite._assert(open_to_sky.is_empty() and probes.size() > 0 and probes.all(func(p: ReflectionProbe) -> bool: return p.layers == 2),
		"No sky light or sky reflections in the Boiler Room %s" % [open_to_sky])

	# A minute of flicker: gentle, centred and slow.
	var low := 2.0
	var high := 0.0
	var total := 0.0
	var turns := 0
	var before := RoomLighting.fire_level(-1.0 / 60.0, lighting.flicker)
	var rising := false
	var step := 0.0
	for i in 3600:
		var level := RoomLighting.fire_level(i / 60.0, lighting.flicker)
		low = minf(low, level)
		high = maxf(high, level)
		total += level
		step = maxf(step, absf(level - before))
		if (level > before) != rising:
			turns += 1
			rising = level > before
		before = level
	suite._assert(low >= 0.88 and high <= 1.12 and high - low > 0.05 and absf(total / 3600.0 - 1.0) < 0.01, "Flicker stays within 12%% (%.3f to %.3f)" % [low, high])
	suite._assert(turns / 60.0 / 2.0 < 3.0 and step < 0.01, "Firelight never flashes: %.1f rises a second, %.2f%% a frame" % [turns / 120.0, step * 100.0])

	# Paint, glow and the two nearest lights move together. The others hold still.
	main.player.global_position = space.to_global(Vector3(0, 0.05, 4.5))
	await suite._physics(4)
	lighting.set_process(false)
	lighting.set_fire(1.1, 10.0)
	var ratios: Array = lighting._fires.map(func(l: Light3D) -> float: return l.light_energy / float(l.get_meta("fire_energy")))
	suite._assert(ratios.count(1.0) == 4 and ratios.filter(func(r: float) -> bool: return is_equal_approx(r, 1.1)).size() == 2
		and paints.all(func(m: ShaderMaterial) -> bool: return is_equal_approx(m.get_shader_parameter("day_gain"), RoomLighting.PRIMARY_GAIN * 1.1))
		and fires.all(func(e: Array) -> bool: return is_equal_approx(e[0].emission_energy_multiplier, e[1].x * 1.1)), "Firelight, fires and the two nearest lights flicker together")
	var lamp: Array = lighting._glowing.filter(func(e: Array) -> bool: return e[2])[0]
	suite._assert(is_equal_approx(lamp[0].emission_energy_multiplier, lamp[1].x), "Electric lamps do not flicker")

	# Reduced motion holds the average, whatever the clock says.
	var was: bool = state.get_setting("reduced_motion", false)
	lighting.set_process(true)
	state.set_setting("reduced_motion", true, false)
	var held := []
	for i in 40:
		await suite.process_frame
		held.append(lighting.fire_strength)
	suite._assert(held.slice(2).all(func(v: float) -> bool: return v == 1.0) and lighting._fires.all(
		func(l: Light3D) -> bool: return is_equal_approx(l.light_energy, float(l.get_meta("fire_energy")))), "Reduced motion holds the firelight steady")
	state.set_setting("reduced_motion", false, false)
	held.clear()
	for i in 40:
		await suite.process_frame
		held.append(lighting.fire_strength)
	suite._assert(held.max() > held.min(), "Firelight moves again without reduced motion")
	state.set_setting("reduced_motion", was, false)


## A room without the settings: nothing is written to its paint, probes or materials.
func _check_defaults(suite: SceneTree) -> void:
	var room := Node3D.new()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://assets/materials/room_surface.gdshader")
	paint.set_meta("room_surface", true)
	var plain := StandardMaterial3D.new()
	plain.resource_name = "Plain"
	var bulb := StandardMaterial3D.new()
	bulb.resource_name = "Lamp_Globe"
	var boxes: Array[MeshInstance3D] = []
	for mat: Material in [paint, plain, bulb]:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.mesh.material = mat
		boxes.append(mi)
		room.add_child(mi)
	var lamp := OmniLight3D.new()
	lamp.light_energy = 1.7
	lamp.set_meta("fire_energy", 3.0)
	var probe := ReflectionProbe.new()
	var lighting := RoomLighting.new()
	lighting.glow = {"Lamp_Globe": Vector2(1, 3)}
	for node: Node in [lamp, probe, lighting]:
		room.add_child(node)
	suite.root.add_child(room)
	lighting.collect()
	var ok := not lighting.is_processing()
	for t: float in [0.0, 0.25, 1.0]:
		lighting.apply(t)
		ok = ok and paint.get_shader_parameter("night_mix") == t and is_equal_approx(lighting.ambient(t), lerpf(lighting.ambient_day, lighting.ambient_night, t))
		ok = ok and is_equal_approx(lighting._glowing[0][0].emission_energy_multiplier, lerpf(1.0, 3.0, t))
	for p in ["day_light", "day_gain", "day_lamp_share"]:
		ok = ok and paint.get_shader_parameter(p) == null
	ok = ok and boxes[1].get_active_material(0) == plain and not plain.disable_ambient_light and not lighting._glowing[0][0].disable_ambient_light
	ok = ok and probe.layers == 1 and is_equal_approx(lamp.light_energy, 1.7)
	suite._assert(ok, "A room without firelight settings follows day and night as before")
	# The defaults written down in the script must match the shader's own.
	var shader := FileAccess.get_file_as_string("res://assets/materials/room_surface.gdshaderinc")
	suite._assert(shader.contains("day_light = vec3(.93, .97, 1.)") and shader.contains("day_gain = 1.2;"), "Firelight defaults match the shader")
	room.free()
