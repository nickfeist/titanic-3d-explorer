extends RefCounted

## The everyday props: their files, sizes and finishes, and how they sit and take light in
## finished rooms. There is no LOCATION, so only check() runs.
## Run alone:  godot --headless --script res://tests/run.gd -- --part=m3 --only=life_props

const Fixture := preload("res://tests/fixtures/f19_props.gd")
const Grids := preload("res://assets/models/props/life/light/grids.gd")
const FOLDER := "res://assets/models/props/life/"
const MAX_MB := 10.0
## The brief's list. Deck chairs, spread rugs and their newspapers are in the exterior model.
const ASKED := ["rug_folded", "blanket_folded", "book_closed", "suitcase", "cabin_trunk", "bucket_wood", "rope_coil", "mop", "hand_lantern",
	"newspaper_folded", "letter", "playing_cards", "cup_saucer", "coat_hung", "bowler_hat", "teddy_bear", "shoes_mens", "spanner", "lunch_tin"]
const BAKED := {"library": "second_class_library", "general_room": "third_class_general_room", "cabin": "third_class_cabin", "boiler_room": "boiler_room", "cafe": "cafe_parisien"}


func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	_check_files(suite)
	_check_each(suite)
	for place: String in Fixture.PLACES:
		await _check_place(suite, main, place)
	Fixture.clear_meshes()


func _check_files(suite: SceneTree) -> void:
	var list := Fixture.catalogue()
	suite._assert(ASKED.all(func(id: String) -> bool: return list.has(id)), "Every kind of prop in the brief is in the catalogue (%d props)" % list.size())
	var bytes := 0
	for folder in [FOLDER, FOLDER + "light/", Fixture.SCENES]:
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".import") and not file.ends_with(".uid"):
				bytes += FileAccess.get_file_as_bytes(folder + file).size()
	var mb := bytes / 1048576.0
	suite._assert(mb > 1.0 and mb < MAX_MB, "The whole set is under %d MB (%.2f MB)" % [MAX_MB, mb])
	# Any room with a baked light map needs a grid.
	var missing: Array[String] = []
	for file in DirAccess.get_files_at("res://scenes/interiors/spaces"):
		var id := file.get_basename()
		if ResourceLoader.exists("res://assets/textures/%s_light.png" % id) and not Grids.GRIDS.has(id):
			missing.append(id)
	suite._assert(missing.is_empty(), "Every baked space has a light grid %s" % [missing])


func _check_each(suite: SceneTree) -> void:
	var wrong: Array[String] = []
	var list := Fixture.catalogue()
	for key: String in list:
		var spec: Dictionary = list[key]
		var packed := load(Fixture.SCENES + key + ".tscn") as PackedScene
		if packed == null:
			wrong.append(key + " has no scene")
			continue
		var one: Node3D = packed.instantiate()
		var two: Node3D = packed.instantiate()
		var box := AABB()
		var triangles := 0
		for part: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
			if part.mesh != (two.get_node(one.get_path_to(part)) as MeshInstance3D).mesh:
				wrong.append(key + " does not share its mesh")
			for i in part.mesh.get_surface_count():
				var mat := part.mesh.surface_get_material(i)
				if mat == null or not mat.resource_name.begins_with("Prop_"):
					wrong.append("%s has a material that is not a prop finish" % key)
				elif mat.resource_name.get_slice(".", 0) not in ["Prop_Contact", "Prop_Glass"] and MaterialEnhancer._prop_spec(mat.resource_name).is_empty():
					wrong.append("%s has no finish for %s" % [key, mat.resource_name])
			if part.name == &"Contact":
				if part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					wrong.append(key + " shade casts a shadow")
				continue
			triangles += part.mesh.get_faces().size() / 3
			box = part.get_aabb() if box.size == Vector3.ZERO else box.merge(part.get_aabb())
		if not one.has_node("Contact"):
			wrong.append(key + " has no shade under it")
		var size := Vector3(spec["size"][0], spec["size"][1], spec["size"][2])
		if box.size.distance_to(size) > 0.004:
			wrong.append("%s measures %s, not %s" % [key, box.size, size])
		if triangles < 12 or triangles > 9000 or absi(triangles - int(spec["triangles"])) > 80:
			wrong.append("%s has %d triangles, not %d" % [key, triangles, spec["triangles"]])
		# Rests on its origin, or hangs from it against the wall at +Z.
		if not spec["hung"] and (box.position.y < 0.0 or box.position.y > 0.002):
			wrong.append("%s has its base at %.4f" % [key, box.position.y])
		if spec["hung"] and (box.end.y < 0.0 or box.end.y > 0.1 or box.end.z > 0.002):
			wrong.append("%s does not hang from its origin" % key)
		one.free()
		two.free()
	suite._assert(wrong.is_empty(), "Every prop matches the catalogue, rests on its origin, shares its mesh and has its finishes %s" % [wrong])
	var lit: Node3D = (load(Fixture.SCENES + "hand_lantern_lit.tscn") as PackedScene).instantiate()
	var lamps := lit.find_children("*", "OmniLight3D", true, false)
	suite._assert(lamps.size() == 1 and lamps[0].light_cull_mask == 1, "The lit lantern has one lamp, for the deck only")
	lit.free()


func _check_place(suite: SceneTree, main: Node, place: String) -> void:
	var spec: Dictionary = Fixture.PLACES[place]
	var imgr := main.get_node("InteriorManager")
	var state := suite.root.get_node("GameState")
	state.set_night(false, false)
	var there: bool = await imgr.travel_to_location(spec["location"], false, true)
	if there and spec.has("arrival"):
		there = await imgr.travel_within_interior(StringName(spec["arrival"]), "", "", true)
	suite._assert(there, "%s can be reached" % place)
	if not there:
		return
	var home: Node3D = imgr.active_space if imgr.is_indoors else main.get_node("ShipRoot")
	var holder := Node3D.new()
	home.add_child(holder)
	# Added after the player came in, which is the harder case for the light.
	var made := Fixture.set_out(home, holder, place)
	MaterialEnhancer.enhance_interior_or_prop(holder)
	var adrift := made.filter(func(n: Node) -> bool: return not n.get_meta("rested")).map(func(n: Node) -> String: return n.get_meta("prop"))
	suite._assert(adrift.is_empty(), "Every prop in %s rests on a visible surface %s" % [place, adrift])

	var mats: Array[ShaderMaterial] = []
	var plain: Array[String] = []
	for part: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			if part.name == &"Glass":
				if (part.get_active_material(i) as StandardMaterial3D).disable_ambient_light != BAKED.has(place):
					plain.append(str(part.get_path()))
				continue
			var mat := part.get_active_material(i) as ShaderMaterial
			if mat == null:
				plain.append(str(part.get_path()))
			elif part.name != &"Contact" and not mats.has(mat):
				mats.append(mat)
	suite._assert(plain.is_empty() and not mats.is_empty(), "Every prop in %s is given its finish %s" % [place, plain])
	var lit := mats.filter(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("baked") == true)
	if not BAKED.has(place):
		suite._assert(lit.is_empty(), "Props in %s use its live light" % place)
	else:
		suite._assert(lit.size() == mats.size(), "Every finish in %s takes the baked light (%d of %d)" % [place, lit.size(), mats.size()])
		suite._assert(mats.all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("grid_day") is Texture3D and m.get_shader_parameter("grid_lamp") is Texture3D), "%s light grids are loaded" % place)
		var bounds: Dictionary = Grids.GRIDS[BAKED[place]]
		var box := AABB(Vector3(bounds["low"][0], bounds["low"][1], bounds["low"][2]), Vector3.ZERO).expand(Vector3(bounds["high"][0], bounds["high"][1], bounds["high"][2])).grow(0.05)
		suite._assert(made.all(func(n: Node3D) -> bool: return box.has_point(n.position)), "%s light grid covers its props" % place)
		var from_world: Transform3D = mats[0].get_shader_parameter("room_from_world")
		suite._assert(from_world.is_equal_approx(home.global_transform.affine_inverse()), "%s light grid lies where the room is" % place)
		var room := home.get_node("RoomLighting") as RoomLighting
		var surface: ShaderMaterial = room.shells.filter(func(m: ShaderMaterial) -> bool: return not mats.has(m) and m.has_meta("room_surface"))[0]
		var same := func() -> bool:
			return mats.all(func(m: ShaderMaterial) -> bool: return PropLight.SHARED.all(func(key: String) -> bool:
				var theirs: Variant = surface.get_shader_parameter(key)
				return theirs == null or m.get_shader_parameter(key) == theirs))
		suite._assert(same.call(), "Props added late in %s match the room by day" % place)
		var day: Variant = mats[0].get_shader_parameter("night_mix")
		state.set_night(true, false)
		if room.fixed_blend >= 0.0:
			await suite._physics(10) # The Boiler Room is the same by day and night
		else:
			await suite._until(func() -> bool: return mats[0].get_shader_parameter("night_mix") != day)
		suite._assert((mats[0].get_shader_parameter("night_mix") == day) == (room.fixed_blend >= 0.0) and same.call(), "Props in %s follow the room to night" % place)
		state.set_night(false, false)
	holder.free()
