extends RefCounted

## Checks for the whole cast (F17): every figure in people.json, its size, clips, tools and
## hats, and that feet do not slide, cloth does not tear and loops do not jump.
## No LOCATION: the figures stand on deck.

const LIMITS := [25000, 6300, 1600]
const MEGABYTES := 4.0
const EVERYONE := ["stand", "talk", "walk"]
const SEATED := ["sit", "sit_read"]
## Metres that the sole may move over the floor while any of it bears weight.
const SLIDE := 0.012
const JUMP := 0.004
## Metres by which a seam may open. Anything more would be a tear.
const TEAR := 0.001
## Metres that an edge of the 6 m model may grow, once it is twice its length. The worst places are the seat
## of the trousers when seated, and the side of a skirt that reaches from one foot to the other in a stride.
const STRETCH := 0.11
const TIMES := 6
## People whose hats come off have a second model and scene, <figure>_bare, with the same textures.
const BARE := ["first_class_man", "second_class_man", "third_class_man", "woman", "second_class_woman"]

func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var cast: Dictionary = (load("res://assets/models/people/people.json") as JSON).data
	suite._assert(cast.size() >= 8, "The cast has at least eight figures (%d)" % cast.size())
	suite.root.get_node("GameState").set_setting("reduced_motion", false, false)
	for figure: String in cast:
		_figure(suite, main, figure, cast[figure])
	for figure: String in BARE:
		_bare(suite, main, figure)
	for figure: String in ["first_class_woman_2", "second_class_woman_2", "third_class_woman_2"]:
		suite._assert(cast.has(figure) and (cast[figure]["clips"] as Dictionary).has_all(cast["woman"]["clips"].keys()), "%s is in the cast, with every clip of the first woman" % figure)


func _figure(suite: SceneTree, main: Node, figure: String, info: Dictionary) -> void:
	var path := "res://scenes/people/%s.tscn" % figure
	suite._assert(ResourceLoader.exists(path), "%s has a scene" % figure)
	if not ResourceLoader.exists(path):
		return
	var person: Person = (load(path) as PackedScene).instantiate()
	suite._assert(person.figure == figure, "%s scene names its own figure" % figure)
	main.get_node("ShipRoot").add_child(person)
	person.position = Vector3(9.4, 17.9, -56)
	person.set_process(false)

	suite._assert(person._meshes.size() == 3, "%s has one mesh for each distance" % figure)
	if person._meshes.size() != 3:
		person.free()
		return
	_model_change(suite, person, figure)
	var triangles := [0, 0, 0]
	var box := AABB()
	for mesh: MeshInstance3D in person._meshes:
		var level := int(String(mesh.name).get_slice("LOD", 1).left(1))
		for i in mesh.mesh.get_surface_count():
			triangles[level] += mesh.mesh.surface_get_array_index_len(i) / 3
		if level == 0:
			box = mesh.mesh.get_aabb()
	for level in 3:
		suite._assert(triangles[level] > 0 and triangles[level] <= LIMITS[level], "%s model %d, hat included, has %d of %d triangles" % [figure, level, triangles[level], LIMITS[level]])
	suite._assert(absf(box.end.y - float(info["height"])) < 0.02 and box.position.y > -0.02, "%s is %.2f m tall, as people.json says" % [figure, box.end.y])
	var bytes := 0
	for part in [".glb", "_color.webp", "_relief.webp"]:
		bytes += FileAccess.get_file_as_bytes("res://assets/models/people/" + figure + part).size()
	suite._assert(bytes > 0 and bytes <= MEGABYTES * 1048576, "%s takes %.1f of %.0f MB" % [figure, bytes / 1048576.0, MEGABYTES])

	for clip: String in EVERYONE:
		suite._assert(person.player.has_animation(clip), "%s has the clip %s" % [figure, clip])
	for clip: String in info["clips"]:
		person.clip = clip
		person._choose()
		suite._assert(person.playable(clip) == StringName(clip) and person.player.current_animation == clip, "%s plays %s itself, not a stand-in" % [figure, clip])
		var held := person._tools.filter(func(t: MeshInstance3D) -> bool: return t.visible).map(func(t: MeshInstance3D) -> String: return String(t.name).get_slice("Tool", 1).trim_prefix("_"))
		var want: Array = [""] if clip == "work" else ["sit_read"] if clip == "sit_read" else []
		suite._assert(held == want, "%s holds the right thing in %s (%s)" % [figure, clip, held])
	person.player.stop()
	suite._assert(not person.player.has_animation("sit_read") or person._tools.any(func(t: MeshInstance3D) -> bool: return String(t.name).ends_with("Tool_sit_read")), "%s has something to read" % figure)
	for clip: String in info["clips"]:
		_clip(suite, person, figure, clip, info["clips"][clip])
	person.free()


func _bare(suite: SceneTree, main: Node, figure: String) -> void:
	var person: Person = (load("res://scenes/people/%s_bare.tscn" % figure) as PackedScene).instantiate()
	main.get_node("ShipRoot").add_child(person)
	var whole: Person = (load("res://scenes/people/%s.tscn" % figure) as PackedScene).instantiate()
	main.get_node("ShipRoot").add_child(whole)
	suite._assert(person.figure == figure and person._meshes.size() == 3, "%s without the hat uses the same textures, in three models" % figure)
	for mesh: MeshInstance3D in person._meshes:
		var level := int(String(mesh.name).get_slice("LOD", 1).left(1))
		var count := 0
		for i in mesh.mesh.get_surface_count():
			count += mesh.mesh.surface_get_array_index_len(i) / 3
		suite._assert(count > 0 and count <= LIMITS[level], "%s without the hat, model %d, has %d of %d triangles" % [figure, level, count, LIMITS[level]])
	suite._assert(person._meshes[0].mesh.get_aabb().end.y < whole._meshes[0].mesh.get_aabb().end.y - 0.005, "%s is lower without the hat" % figure)
	suite._assert(person.player.get_animation_list() == whole.player.get_animation_list(), "%s has the same clips without the hat" % figure)
	person.free()
	whole.free()


## The old model stays for 0.25 s while it fades, and then only the new one is left.
func _model_change(suite: SceneTree, person: Person, figure: String) -> void:
	person._pick_model(3.0, INF)
	person._pick_model(10.0, 0.1)
	var both: Array = person._meshes.map(func(m: MeshInstance3D) -> bool: return m.visible)
	var fading := person._meshes[0].transparency
	var whole := person._meshes[1].transparency
	person._pick_model(10.0, 0.2)
	var after: Array = person._meshes.map(func(m: MeshInstance3D) -> bool: return m.visible)
	suite._assert(both == [true, true, false] and fading > 0.0 and is_zero_approx(whole) and after == [false, true, false], "%s changes model cleanly in 0.25 s" % figure)


func _pose(person: Person, time: float) -> void:
	person.player.seek(time, true)


func _spots(person: Person, names: Array) -> PackedVector3Array:
	var to_me := person.global_transform.affine_inverse() * person._skeleton.global_transform
	var out := PackedVector3Array()
	for bone: String in names:
		out.append(to_me * person._skeleton.get_bone_global_pose(person._skeleton.find_bone(bone)).origin)
	return out


func _clip(suite: SceneTree, person: Person, figure: String, clip: String, info: Dictionary) -> void:
	person.player.play(clip)
	var length: float = person.player.current_animation_length
	suite._assert(absf(length - float(info["seconds"])) < 0.01, "%s %s lasts as long as people.json says" % [figure, clip])
	var all: Array = []
	for i in person._skeleton.get_bone_count():
		all.append(person._skeleton.get_bone_name(i))

	# Every bone comes back to where it began.
	_pose(person, 0.0)
	var first := _spots(person, all)
	_pose(person, length - 0.0001)
	var last := _spots(person, all)
	var jump := 0.0
	for i in all.size():
		jump = maxf(jump, first[i].distance_to(last[i]))
	# And the pace changes no more where the clip starts again than it does within it.
	var step := 1.0 / 30.0
	var speed := float(info["speed"])
	var frames := roundi(length * 30)
	var watched := ["ball_l", "ball_r", "foot_l", "foot_r", "hand_l", "hand_r", "head", "pelvis"]
	var spots: Array[PackedVector3Array] = []
	for i in frames:
		_pose(person, i * step)
		spots.append(_spots(person, watched))
	var inside := 0.0
	var seam := 0.0
	for i in frames:
		for k in watched.size():
			var change := (spots[(i + 1) % frames][k] - 2.0 * spots[i][k] + spots[i - 1][k]).length()
			if i == 0:
				seam = maxf(seam, change)
			else:
				inside = maxf(inside, change)
	suite._assert(jump < JUMP and seam < inside * 1.1 + 0.001, "%s %s loops without a jump (%.1f mm; pace changes by %.1f mm there, %.1f mm elsewhere)" % [figure, clip, jump * 1000, seam * 1000, inside * 1000])

	# The part of the sole that touches the floor moves back exactly as fast as the person goes on.
	var slide := 0.0
	var low := 10.0
	var to_me := person.global_transform.affine_inverse() * person._skeleton.global_transform
	for side in ["l", "r"]:
		var ball := person._skeleton.find_bone("ball_" + side)
		var rest := to_me * person._skeleton.get_bone_global_rest(ball)
		for ahead: float in [0.0, 0.05]: # Under the ball of the foot, and under the toes
			var sole := rest.affine_inverse() * Vector3(rest.origin.x, 0.0, rest.origin.z - ahead)
			var from := Vector3.INF
			for i in frames * 2: # Twice, for a step that spans the end of the clip
				_pose(person, (i % frames) * step)
				var at := (to_me * person._skeleton.get_bone_global_pose(ball)) * sole
				low = minf(low, at.y)
				at.z -= speed * i * step
				if at.y > 0.003:
					from = Vector3.INF
				elif from == Vector3.INF:
					from = at
				else:
					slide = maxf(slide, Vector2(at.x - from.x, at.z - from.z).length())
	suite._assert(slide < SLIDE, "%s feet do not slide in %s (%.1f mm at most)" % [figure, clip, slide * 1000])
	suite._assert(low > -0.02, "%s feet stay above the floor in %s (%.0f mm)" % [figure, clip, low * 1000])

	var stretched := 0.0
	var opened := 0.0
	var reach := AABB()
	for i in TIMES:
		_pose(person, length * i / TIMES)
		var found := _skinned(person)
		stretched = maxf(stretched, found[0])
		opened = maxf(opened, found[2])
		reach = found[1] if i == 0 else reach.merge(found[1])
	suite._assert(opened < TEAR, "%s clothes do not tear in %s (seams open by %.2f mm)" % [figure, clip, opened * 1000])
	suite._assert(stretched < STRETCH, "%s clothes do not stretch too far in %s (%.0f mm)" % [figure, clip, stretched * 1000])
	if clip.begins_with("sit"):
		# For F18, whose solid box for the legs is 0.42 m wide and 0.50 m long for a person of 1.75 m.
		print("  [cast] %s %s: legs reach %.2f m to the sides and %.2f m forward. Box: 0.21 and %.2f" % [figure, clip, maxf(reach.end.x, -reach.position.x), -reach.position.z, 0.5 * float(Person.info(figure)["height"]) / 1.75])


## The 6 m model as it is now: [the most that any edge has grown past twice its length, the space
## that the legs take: everything ahead of the hips below the seated thighs' tops,
## how far any seam has opened].
func _skinned(person: Person) -> Array:
	var worst := 0.0
	var opened := 0.0
	var legs := AABB()
	var to_me := person.global_transform.affine_inverse() * person._skeleton.global_transform
	for mesh: MeshInstance3D in person._meshes:
		if not "LOD1" in mesh.name:
			continue
		var turns: Array[Transform3D] = []
		for i in mesh.skin.get_bind_count():
			var bone := mesh.skin.get_bind_bone(i)
			if bone < 0:
				bone = person._skeleton.find_bone(mesh.skin.get_bind_name(i))
			turns.append(person._skeleton.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
		for s in mesh.mesh.get_surface_count():
			var data: Array = mesh.mesh.surface_get_arrays(s)
			var rest: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			var each := bones.size() / rest.size()
			var now := PackedVector3Array()
			now.resize(rest.size())
			for v in rest.size():
				var sum := Vector3.ZERO
				for k in range(v * each, v * each + each):
					if weights[k] > 0.0:
						sum += (turns[bones[k]] * rest[v]) * weights[k]
				now[v] = to_me * sum
				if now[v].y < 0.58 and now[v].z < 0.0:
					legs = AABB(now[v], Vector3.ZERO) if legs == AABB() else legs.expand(now[v])
			# Points that lie together at rest, on the two sides of a seam, must stay together.
			var together := {}
			for v in rest.size():
				var key := rest[v]
				if together.has(key):
					opened = maxf(opened, now[v].distance_to(now[together[key]]))
				else:
					together[key] = v
			var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			for i in range(0, index.size(), 3):
				for e in 3:
					var a := index[i + e]
					var b := index[i + (e + 1) % 3]
					var before := rest[a].distance_to(rest[b])
					var after := now[a].distance_to(now[b])
					if after > before * 2.0:
						worst = maxf(worst, after - before)
	return [worst, legs, opened]
