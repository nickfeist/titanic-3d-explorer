extends RefCounted

## Checks for the whole cast (F17): every figure in people.json, its size, clips, tools and
## hats, and that feet do not slide, cloth does not tear and loops do not jump.
## No LOCATION: the figures stand on deck.

const LIMITS := [25000, 6300, 1600]
const MEGABYTES := 4.0
const EVERYONE := ["stand", "talk", "walk"]
const SEATED := ["sit", "sit_read"]
## Metres. A foot may roll while it carries weight, but not travel.
const SLIDE := 0.02
const JUMP := 0.004
## An edge of the 6 m model that grows by more than this, and to more than twice its length, looks like a tear.
const TEAR := 0.05
const TIMES := 6

func check(suite: SceneTree, main: Node, _space: Node3D) -> void:
	var cast: Dictionary = (load("res://assets/models/people/people.json") as JSON).data
	suite._assert(cast.size() >= 8, "The cast has at least eight figures (%d)" % cast.size())
	suite.root.get_node("GameState").set_setting("reduced_motion", false, false)
	for figure: String in cast:
		_figure(suite, main, figure, cast[figure])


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

	var triangles := [0, 0, 0]
	var box := AABB()
	for mesh: MeshInstance3D in person._meshes:
		var level := int(String(mesh.name).get_slice("LOD", 1).left(1))
		for i in mesh.mesh.get_surface_count():
			triangles[level] += mesh.mesh.surface_get_array_index_len(i) / 3
		if level == 0:
			box = mesh.mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mesh.mesh.get_aabb())
	for level in 3:
		suite._assert(triangles[level] > 0 and triangles[level] <= LIMITS[level], "%s model %d, hat included, has %d of %d triangles" % [figure, level, triangles[level], LIMITS[level]])
	suite._assert(absf(box.end.y - float(info["height"])) < 0.02 and box.position.y > -0.02, "%s is %.2f m tall, as people.json says" % [figure, box.end.y])
	var bytes := 0
	for part in [".glb", "_color.webp", "_relief.webp"]:
		bytes += FileAccess.get_file_as_bytes("res://assets/models/people/" + figure + part).size()
	suite._assert(bytes > 0 and bytes <= MEGABYTES * 1048576, "%s takes %.1f of %.0f MB" % [figure, bytes / 1048576.0, MEGABYTES])

	for clip: String in EVERYONE:
		suite._assert(person.player.has_animation(clip), "%s has the clip %s" % [figure, clip])
	for tool in person._tools:
		var clip := String(tool.name).get_slice("Tool", 1).trim_prefix("_")
		suite._assert(person.player.has_animation(clip if clip else "work"), "%s has a clip for %s" % [figure, tool.name])
	suite._assert(not person.player.has_animation("sit_read") or person._tools.any(func(t: MeshInstance3D) -> bool: return String(t.name).ends_with("Tool_sit_read")), "%s has something to read" % figure)
	for clip: String in info["clips"]:
		_clip(suite, person, figure, clip, info["clips"][clip])
	person.free()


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

	# Loops: the last pose is the first one, and the movement carries on at the same pace.
	var step := 1.0 / 60.0
	var poses: Array[PackedVector3Array] = []
	for time: float in [0.0, step, length - step, length - 0.0001]:
		_pose(person, time)
		poses.append(_spots(person, all))
	var jump := 0.0
	var jerk := 0.0
	for i in all.size():
		jump = maxf(jump, poses[0][i].distance_to(poses[3][i]))
		jerk = maxf(jerk, (poses[1][i] - poses[0][i]).distance_to(poses[3][i] - poses[2][i]))
	suite._assert(jump < JUMP and jerk < JUMP * 2.0, "%s %s loops without a jump (%.1f mm, pace %.1f mm a frame)" % [figure, clip, jump * 1000, jerk * 1000])

	# Feet: whichever ball of the foot is down moves back exactly as fast as the person goes on.
	var speed := float(info["speed"])
	var worst := 0.0
	var low := 10.0
	var frames := int(length * 60)
	var feet: Array[PackedVector3Array] = []
	for i in frames + 1:
		_pose(person, minf(i * step, length - 0.0001))
		feet.append(_spots(person, ["ball_l", "ball_r"]))
		low = minf(low, minf(feet[i][0].y, feet[i][1].y))
	for side in 2:
		var from := Vector3.INF
		for i in frames + 1:
			var at := feet[i][side] + Vector3(0, 0, -speed * i * step)
			if feet[i][side].y > low + 0.006:
				from = Vector3.INF
				continue
			if from == Vector3.INF:
				from = at
			worst = maxf(worst, Vector2(at.x - from.x, at.z - from.z).length())
	suite._assert(worst < SLIDE, "%s feet do not slide in %s (%.1f mm)" % [figure, clip, worst * 1000])
	suite._assert(low > -0.02, "%s feet stay above the floor in %s" % [figure, clip])

	var stretched := 0.0
	for i in TIMES:
		_pose(person, length * i / TIMES)
		stretched = maxf(stretched, _tear(person))
	suite._assert(stretched < TEAR, "%s clothes do not tear in %s (an edge grows %.0f mm at most)" % [figure, clip, stretched * 1000])


## The most that any edge of the 6 m model grows past twice its length, in metres.
func _tear(person: Person) -> float:
	var worst := 0.0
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
				now[v] = sum
			var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			for i in range(0, index.size(), 3):
				for e in 3:
					var a := index[i + e]
					var b := index[i + (e + 1) % 3]
					var before := rest[a].distance_to(rest[b])
					var after := now[a].distance_to(now[b])
					if after > before * 2.0:
						worst = maxf(worst, after - before)
	return worst
