extends RefCounted

## Checks for the people of Milestone 3: models, clips, light, shade and settings.
## No LOCATION: they start on deck, and visit two rooms.

const FIGURES := {"woman": ["stand", "walk", "sit"], "fireman": ["stand", "walk", "work"]}
const LIMITS := [25000, 6300, 1600]
const ROOMS := ["second_class", "boiler_room"]


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var state := suite.root.get_node("GameState")
	for figure: String in FIGURES:
		await _figure(suite, main, state, figure)
	await _stroll(suite, main, state)
	for place: String in ROOMS:
		await _room(suite, main, state, place)


func _new(figure: String, clip: String, layer := 1) -> Person:
	var person: Person = (load("res://scenes/people/%s.tscn" % figure) as PackedScene).instantiate()
	person.clip = clip
	person.render_layer = layer
	return person


func _figure(suite: SceneTree, main: Node, state: Node, figure: String) -> void:
	state.set_setting("reduced_motion", false, false)
	var person := _new(figure, "stand")
	main.get_node("ShipRoot").add_child(person)
	person.position = Vector3(9.4, 17.9, -56)
	suite._assert(person.is_in_group(&"own_materials"), "%s is in own_materials" % figure)
	var levels := {}
	var kept := true
	for mesh: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
		kept = kept and mesh.layers == 1 and mesh.material_override is ShaderMaterial
		if "LOD" in mesh.name:
			var triangles := 0
			for i in mesh.mesh.get_surface_count():
				triangles += mesh.mesh.surface_get_array_index_len(i) / 3
			levels[int(String(mesh.name).get_slice("LOD", 1).left(1))] = [triangles, mesh]
	suite._assert(kept, "%s keeps its layer and its own material" % figure)
	suite._assert(levels.size() == 3, "%s has three distance models" % figure)
	for i: int in levels:
		var mesh: MeshInstance3D = levels[i][1]
		suite._assert(levels[i][0] > 0 and levels[i][0] <= LIMITS[i], "%s model %d has %d of %d triangles" % [figure, i, levels[i][0], LIMITS[i]])
		person._pick_model([3.0, 10.0, 40.0][i], INF)
		suite._assert(mesh.visible and person._meshes.filter(func(m: MeshInstance3D) -> bool: return m.visible) == [mesh], "%s model %d is shown at its distance, and no other" % [figure, i])
	suite._assert(person.find_children("*", "Light3D", true, false).is_empty(), "%s adds no lights" % figure)

	var skeleton: Skeleton3D = person.find_child("Skeleton3D", true, false)
	for clip: String in FIGURES[figure]:
		suite._assert(person.player.has_animation(clip), "%s has the clip %s" % [figure, clip])
		person.clip = clip
		person._choose()
		var lowest := 10.0
		var highest := -10.0
		for i in 12:
			person.player.seek(person.player.current_animation_length * i / 12.0, true)
			var low := 10.0
			for bone in ["ball_l", "ball_r"]:
				low = minf(low, (person.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin.y)
			lowest = minf(lowest, low)
			highest = maxf(highest, low)
		suite._assert(lowest > -0.02 and highest < 0.10, "%s keeps a foot on the floor in %s (%.3f to %.3f m)" % [figure, clip, lowest, highest])
		var held: Array = person._tools.filter(func(t: MeshInstance3D) -> bool: return t.visible)
		suite._assert(held.size() == (1 if clip == "work" else 0), "%s holds a tool only at work (%s)" % [figure, clip])
	person.clip = FIGURES[figure][-1] if figure == "fireman" else "walk"
	state.set_setting("reduced_motion", true, false)
	suite._assert(person.player.current_animation == "stand", "%s only stands with reduced motion" % figure)
	state.set_setting("reduced_motion", false, false)
	suite._assert(person.player.current_animation == person.clip, "%s moves again without it" % figure)
	person.time_of_day = "night"
	person._show_for_time()
	suite._assert(not person.visible, "%s for the night is away by day" % figure)
	state.set_night(true, false)
	person._show_for_time()
	suite._assert(person.visible, "%s for the night is there by night" % figure)
	state.set_night(false, false)
	person.free()


func _stroll(suite: SceneTree, main: Node, state: Node) -> void:
	var track := Path3D.new()
	track.curve = Curve3D.new()
	track.curve.add_point(Vector3(9.4, 17.9, -66))
	track.curve.add_point(Vector3(9.4, 17.9, -50))
	main.get_node("ShipRoot").add_child(track)
	var person := _new("woman", "walk")
	person.path = NodePath("..")
	track.add_child(person)
	person._seen = true
	var from := person.travelled
	for i in 10:
		person._process(0.1)
	person._step(0.0)
	suite._assert(absf(person.travelled - from - 0.92) < 0.15, "The woman walks about 0.92 m in a second (%.2f)" % (person.travelled - from))
	suite._assert(absf(person.global_position.z - (track.to_global(Vector3(0, 0, -66)).z + Stroll.LANE + person.travelled)) < 0.1, "She is that far along her path")
	suite._assert((-person.global_basis.z).dot(Vector3.BACK) > 0.99, "She faces the way she goes")
	state.set_setting("reduced_motion", true, false)
	var before := person.travelled
	person._process(1.0)
	suite._assert(is_equal_approx(person.travelled, before), "Reduced motion stops the stroll")
	state.set_setting("reduced_motion", false, false)
	track.free()


func _room(suite: SceneTree, main: Node, state: Node, place: String) -> void:
	suite._assert(await main.interior_manager.travel_to_location(place, false, true), "%s can be reached" % place)
	var space: Node3D = main.interior_manager.active_space
	var person := _new("fireman", "stand", 2)
	space.add_child(person)
	var lighting := PeopleLight.lighting_for(person)
	suite._assert(lighting != null and PeopleLight.has_grid(PeopleLight.space_id(lighting)), "%s has a light grid for people" % place)
	var mat := person._meshes[0].material_override as ShaderMaterial
	suite._assert(mat == PeopleLight.material("fireman", lighting), "People in %s share one material" % place)
	suite._assert(person._shadow.cull_mask == 2 and person._meshes.all(func(m: MeshInstance3D) -> bool: return m.layers == 2), "%s: figure and shade stay on the room layer" % place)
	suite._assert(mat.get_shader_parameter("baked") == true and mat in lighting.shells, "RoomLighting drives people in %s" % place)
	suite._assert(mat.get_shader_parameter("grid_lamp") is ImageTexture3D, "%s light grid is loaded" % place)
	if lighting.fixed_blend < 0.0:
		state.set_night(true, false)
		suite._assert(await suite._until(func() -> bool: return float(mat.get_shader_parameter("night_mix")) > 0.95), "Nightfall reaches people in %s" % place)
		state.set_night(false, false)
	person.free()
	await main.interior_manager.exit_current_interior(false, true)
