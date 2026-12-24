extends RefCounted

## People seen from one metre: pictures of faces, hands, cloth and hair, and checks of blinks,
## glances and quality levels. The people are only here for this file; nobody is placed.

const LOCATION := "bow"
## People come and go for each picture, so capture() takes them. This is only their place.
const VIEWS := [["place", Vector3(3.2, 16.52, 123.97), 212, -6]]
const STERN := Vector3(0, 13.2, 114.0)
const LAMPLIT := Vector3(8.6, 17.9, -55.5)
const LIBRARY := Vector3(2.45, 0, 3.85)
## name, time, room, camera's angle round the subject, height looked at (from the crown),
## distance, lens, and people: [figure, side, forward, heading, clip]
const PICTURES := [
	["face_man", "day", "", 25.0, -0.17, 0.8, 34.0, [["first_class_man", 0.0, 0.0, 200.0, "stand"]]],
	["face_woman", "day", "", 25.0, -0.17, 0.8, 34.0, [["second_class_woman_2", 0.0, 0.0, 195.0, "stand"]]],
	["face_officer", "day", "", -30.0, -0.17, 0.8, 34.0, [["officer", 0.0, 0.0, 165.0, "stand"]]],
	["lamp", "night", "", 0.0, -0.17, 0.8, 34.0, [["third_class_man", 0.0, 0.0, 195.0, "stand"]]],
	["room", "day", "second_class", 0.0, -0.16, 0.8, 34.0, [["woman_bare", 0.0, 0.0, 195.0, "stand"]]],
	["hands", "day", "", 15.0, -0.62, 0.8, 34.0, [["third_class_woman", 0.0, 0.0, 190.0, "stand"]]],
	["cloth", "day", "", 25.0, -0.42, 0.8, 34.0, [["second_class_man", 0.0, 0.0, 200.0, "stand"]]],
	["hair_hat", "day", "", 60.0, -0.09, 0.8, 38.0, [["second_class_woman", 0.0, 0.0, 180.0, "stand"]]],
	["pair", "day", "", 10.0, -0.30, 1.6, 42.0, [["third_class_man", -0.38, 0.0, 175.0, "stand"], ["third_class_man", 0.38, 0.1, 200.0, "stand"]]],
	["group", "day", "", 15.0, -0.75, 3.0, 50.0, [["first_class_woman_2", -0.9, 0.2, 160.0, "talk"], ["first_class_man", -0.2, 0.3, 190.0, "talk"], ["girl", 0.35, 0.0, 200.0, "stand"], ["steward", 1.0, 0.3, 205.0, "stand"]]],
]
## Pictures in which the visitor stands at the camera and has just been noticed.
const GLANCED := ["face_woman", "group"]

var suite: SceneTree
var main: Node
var state: Node


func _add(home: Node3D, spot: Vector3, who: Array, layer: int, phase: float) -> Person:
	var person: Person = (load("res://scenes/people/%s.tscn" % who[0]) as PackedScene).instantiate()
	person.render_layer = layer
	person.clip = who[4]
	person.phase = phase
	person.position = spot + Vector3(who[1], 0, who[2])
	person.rotation.y = deg_to_rad(who[3])
	home.add_child(person)
	return person


func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	main = main_scene
	main.get_node("UILayer").hide()
	main.player.set_physics_process(false)
	for one: Array in PICTURES:
		if one[1] != time:
			continue
		var home: Node3D = main.get_node("ShipRoot")
		if one[2]:
			await main.interior_manager.travel_to_location(one[2], false, true)
			main.player.set_physics_process(false)
			home = main.interior_manager.active_space
		var layer := 2 if one[2] else 1
		var spot: Vector3 = LIBRARY if one[2] else (LAMPLIT if time == "night" else STERN)
		var people: Array[Person] = []
		for who: Array in one[7]:
			people.append(_add(home, spot, who, layer, 1.0 + people.size() * 2.3))
		main.player.global_position = home.to_global(spot + Vector3(0, 0, 5.5))
		await tool._settle(20)
		var tall := float(Person.info(people[0].figure)["height"])
		var feet := people[0].position.y if people.size() == 1 else (people[0].position.y + people[1].position.y) * 0.5
		var to := Vector3(spot.x, feet + tall + float(one[4]), spot.z)
		var angle := deg_to_rad(one[3])
		var from := to + Vector3(sin(angle), 0.04, cos(angle)) * float(one[5])
		if people.size() == 1:
			from.z -= 0.08
		await tool._pose({"name": one[0], "from": from, "to": to, "fov": one[6]}, home.global_transform)
		if one[0] in GLANCED:
			main.player.global_position = home.to_global(Vector3(from.x, feet, from.z))
			for person in people:
				person._face.curious = true
				person._face._wait = 0.0
			await tool.create_timer(1.2).timeout
		# Not in the middle of a blink
		for _i in 90:
			await tool.process_frame
			if people.all(func(p: Person) -> bool: return p._face == null or p._face.shut <= 0.0):
				break
		await tool._settle(6)
		await tool._capture("m4_people_%s_%s" % [one[0], time])
		for person in people:
			person.queue_free()
		await tool._release_camera()
		if one[2]:
			await main.interior_manager.exit_current_interior(false, true)
			main.player.set_physics_process(false)
	main.player.set_physics_process(true)


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	var quality: Node = suite.root.get_node("GraphicsQuality")
	var ship: Node3D = main.get_node("ShipRoot")
	main.player.set_physics_process(false)
	state.set_setting("reduced_motion", false, false)
	var one := _add(ship, STERN, ["third_class_man", 0.0, 0.0, 180.0, "stand"], 1, 1.0)
	var two := _add(ship, STERN, ["third_class_man", 0.8, 0.0, 180.0, "stand"], 1, 1.0)
	await suite._until(func() -> bool: return one._tries <= 0 and two._tries <= 0)
	var height := one._skeleton.get_bone_global_pose(one._skeleton.find_bone("head")).origin.y
	var places := [one.global_position, two.global_position]
	_stand_visitor(Vector3(0.4, 0, 2.5))
	for _i in 5:
		await suite.process_frame
	_check_looks(one, two)
	_check_blinks(one, two)
	_check_glance(one, height)
	await _check_wall(one)
	await _check_worker(ship)

	state.set_setting("reduced_motion", true, false)
	_stand_visitor(Vector3(0.0, 0, 2.5))
	var calm := true
	for _i in 600:
		one._step(0.05)
		calm = calm and one._face.head == Vector2.ZERO and one._face.eyes == Vector2.ZERO and one._face.mouth == 0.0
	suite._assert(calm and one.player.current_animation == "stand", "Reduced motion leaves out glances and wandering eyes")
	state.set_setting("reduced_motion", false, false)

	quality.set_level(quality.LOW, false)
	one._step(0.05)
	var mat := one._meshes[0].material_override as ShaderMaterial
	var plain: bool = mat.get_shader_parameter("fine") == 0.0 and mat.get_shader_parameter("wind") == 0.0 \
		and one._meshes[0].get_instance_shader_parameter(&"head_x") == Vector4.ZERO
	quality.set_level(quality.HIGH, false)
	one._step(0.05)
	suite._assert(plain and mat.get_shader_parameter("fine") == 1.0 and one._meshes[0].get_instance_shader_parameter(&"head_x") != Vector4.ZERO,
		"LOW leaves out the fine work, and HIGH brings it back")
	suite._assert(places[0].is_equal_approx(one.global_position) and places[1].is_equal_approx(two.global_position), "Nobody has moved from their place")
	one.free()
	two.free()

	await main.interior_manager.travel_to_location("second_class", false, true)
	main.player.set_physics_process(false)
	var room: Node3D = main.interior_manager.active_space
	var inside := _add(room, LIBRARY, ["woman_bare", 0.0, 0.0, 180.0, "stand"], 2, 1.0)
	main.player.global_position = inside.global_position + Vector3(0, 0, 2.0)
	main.player.set_look_angles(0, 0)
	for _i in 5:
		await suite.process_frame
	mat = inside._meshes[0].material_override
	suite._assert(mat.get_shader_parameter("close_map") != null and mat.get_shader_parameter("wind") == 0.0 and inside._face_on == 0 and inside._face._can_see(),
		"People in rooms have faces too, and no wind")
	await suite.process_frame
	inside.free()
	await main.interior_manager.exit_current_interior(false, true)
	state.set_setting("reduced_motion", true, false)
	main.player.set_physics_process(true)


func _stand_visitor(off: Vector3) -> void:
	main.player.global_position = STERN + off
	main.player.set_look_angles(0, 0)


func _check_looks(one: Person, two: Person) -> void:
	var a: Vector4 = one._meshes[0].get_instance_shader_parameter(&"looks")
	var b: Vector4 = two._meshes[0].get_instance_shader_parameter(&"looks")
	suite._assert(absf(a.x - b.x) > 0.1 and absf(a.y - b.y) > 0.2 and one._own_rate != two._own_rate, "Two copies side by side differ in cloth and hair, and keep their own time")


func _check_blinks(one: Person, two: Person) -> void:
	var starts := [[], []]
	var shut := [false, false]
	for i in 3600:
		for k in 2:
			var face: PersonFace = [one, two][k]._face
			face._clock += 1.0 / 60.0
			face._blink(false)
			if face.shut > 0.5 and not shut[k]:
				starts[k].append(i / 60.0)
			shut[k] = face.shut > 0.5
	var gaps := []
	for i in range(1, starts[0].size()):
		gaps.append(starts[0][i] - starts[0][i - 1])
	var together: int = starts[0].filter(func(t: float) -> bool: return starts[1].any(func(u: float) -> bool: return absf(t - u) < 0.1)).size()
	suite._assert(starts[0].size() in range(8, 30) and gaps.max() - gaps.min() > 1.5 and together < starts[0].size() / 3,
		"Blinks come at uneven times, and not with a neighbour's (%d in a minute, %d together)" % [starts[0].size(), together])


func _check_glance(person: Person, height: float) -> void:
	var face := person._face
	face.curious = true
	face._wait = 0.5
	face.looking = false
	face.head = Vector2.ZERO
	face.eyes = Vector2.ZERO
	_stand_visitor(Vector3(1.3, 0, 2.2))
	var farthest := Vector2.ZERO
	var longest := 0.0
	var now := 0.0
	var eyes_first := -1.0
	var head_first := -1.0
	var quickest := 0.0
	var glances := 0
	var was := false
	var before := face.head
	for i in 60 * 60:
		person._step(1.0 / 60.0)
		farthest = farthest.max(face.head.abs())
		quickest = maxf(quickest, (face.head - before).length() * 60.0)
		before = face.head
		now = now + 1.0 / 60.0 if face.looking else 0.0
		longest = maxf(longest, now)
		glances += int(face.looking and not was)
		was = face.looking
		if face.looking and eyes_first < 0.0 and absf(face.eyes.x) > 0.2:
			eyes_first = i / 60.0
		if head_first < 0.0 and absf(face.head.x) > 0.08:
			head_first = i / 60.0
	suite._assert(eyes_first >= 0.0 and head_first > eyes_first + 0.1 and glances in [1, 2, 3, 4, 5],
		"A visitor is noticed with the eyes, then the head (%.2f, %.2f s), %d times in a minute" % [eyes_first, head_first, glances])
	suite._assert(farthest.x > 0.1 and farthest.x <= PersonFace.HEAD.x and farthest.y <= PersonFace.HEAD.y and longest <= PersonFace.LOOKING.y + 0.1 and quickest < 1.6,
		"A glance stays within a neck's reach, is short and is calm (%s rad, %.1f s, %.2f rad/s)" % [farthest, longest, quickest])
	face._wait = 100.0
	for _i in 240:
		person._step(1.0 / 60.0)
	var head_at := person._skeleton.get_bone_global_pose(person._skeleton.find_bone("head")).origin.y
	suite._assert(face.head.length() < 0.01 and absf(head_at - height) < 0.02, "Then they go back to what they were doing, as tall as before (%.3f, %.3f m)" % [head_at, height])


func _check_wall(person: Person) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 5, 0.1)
	shape.shape = box
	wall.add_child(shape)
	main.get_node("ShipRoot").add_child(wall)
	wall.global_position = STERN + Vector3(0, 1, 1.2)
	var face := person._face
	face.curious = true
	face._wait = 0.0
	face.looking = false
	face._sight = false
	face._sight_in = 0.0
	await suite.physics_frame
	await suite.physics_frame
	var seen := false
	for _i in 600:
		person._step(1.0 / 60.0)
		seen = seen or face.looking
	suite._assert(not seen, "Nobody looks at a visitor through a wall")
	wall.free()


func _check_worker(ship: Node3D) -> void:
	var worker := _add(ship, STERN, ["fireman", -1.0, 0.0, 180.0, "work"], 1, 1.0)
	for _i in 3:
		await suite.process_frame
	worker._face.curious = true
	worker._face._wait = 0.0
	var looked := false
	for _i in 1200:
		worker._step(1.0 / 60.0)
		looked = looked or worker._face.looking or worker._face.head != Vector2.ZERO
	suite._assert(not looked, "People at work do not look up")
	worker.free()
