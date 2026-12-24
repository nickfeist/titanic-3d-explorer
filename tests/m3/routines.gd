extends RefCounted

## How people behave (F18): walking, waiting, day and evening, solid bodies and missing
## clips. Then it proves that check_people() passes good places and catches bad ones.
## Plain boxes and sample figures stand in for the real scenes, which F20 to F22 make.

const People := preload("res://tests/fixtures/people_checks.gd")
const Trial := preload("res://tests/fixtures/f18_people.gd")
const Keep := preload("res://tests/fixtures/keep_clear.gd")
const LOCATION := "boat_deck"
## [name, feet position, yaw, pitch], used for captures and for the benchmark.
const VIEWS := [
	["port", Vector3(-5.9, 17.9, -49.8), 16, -5],
	["starboard", Vector3(7.0, 17.9, -51.0), -4, -5],
]
const ROUTES := []

var suite: SceneTree
var main: Node
var state: Node
var player: CharacterBody3D
var ship: Node3D


func check(tests: SceneTree, main_scene: Node, _space: Node3D) -> void:
	suite = tests
	main = main_scene
	state = suite.root.get_node("GameState")
	player = main.player
	ship = main.ship_root
	state.set_setting("reduced_motion", false, false)
	await _check_stairs()
	await _check_rounds()
	await _check_waiting()
	await _check_following()
	_check_clips()
	_check_models()
	await _check_bodies()
	await _check_time()
	await _check_rest()
	await _check_transfers()
	await _check_good_places()
	await _check_bad_places()
	state.set_setting("reduced_motion", true, false)


func _path(parent: Node3D, points: Array, closed := false) -> Path3D:
	var track := Path3D.new()
	track.curve = Curve3D.new()
	for point: Vector3 in points:
		track.curve.add_point(point)
	track.curve.closed = closed
	parent.add_child(track)
	return track


func _walker(points: Array, figure := "woman", closed := false) -> Person:
	return Trial.add(ship, ["Walker", figure, "walk", Vector3.ZERO, 0, "both"], 1, _path(ship, points, closed))


## With the picture rate of the tests, 60 steps are a second.
func _run(person: Person, seconds: float, each := Callable()) -> void:
	for i in int(seconds * 60):
		person._process(1.0 / 60)
		if each:
			each.call()


func _alone(person: Person) -> void:
	person.set_process(false)
	person._seen = true


func _away() -> void:
	player.global_position = Vector3(8.1, 18.08, -62.5)


## The list of stair walks must itself be right.
func _check_stairs() -> void:
	for walk: Array in Keep.DECK_WALKS:
		player.global_position = walk[1][0] + Vector3.UP * 0.05
		await suite._physics(6)
		var arrived := true
		for point: Vector3 in walk[1].slice(1):
			arrived = arrived and await suite._walk_to(player, point, 0.25)
		suite._assert(arrived and absf(player.global_position.y - walk[1][-1].y) < 0.35, "Keep-clear walk '%s' can be walked %s" % [walk[0], player.global_position])
	_away()


func _check_rounds() -> void:
	_away()
	# Drawn flat and 0.3 m too high, over a deck that slopes and has a corner.
	for closed in [false, true]:
		var points := [Vector3(-7.9, 18.3, -70), Vector3(-7.9, 18.3, -51.5), Vector3(-4.0, 18.3, -51.5)]
		if closed:
			points = [Vector3(-8.5, 18.3, -70), Vector3(-8.5, 18.3, -51), Vector3(-7.2, 18.3, -51), Vector3(-7.2, 18.3, -70)]
		var person := _walker(points, "woman", closed)
		await suite._physics(2)
		_alone(person)
		var stroll := person.get_stroll()
		var worst := {"step": 0.0, "turn": 0.0, "floor": 0.0, "back": 1.0}
		person._process(1.0 / 60)
		var last := [person.global_position, person.global_basis]
		var lowest := [INF, -INF]
		await _run(person, stroll.length / 0.92 + 2.0, func() -> void:
			var moved := person.global_position - (last[0] as Vector3)
			var ground := Person.floor_under(person, person.global_position, 0.3, 1)
			worst["step"] = maxf(worst["step"], moved.length())
			worst["turn"] = maxf(worst["turn"], rad_to_deg((last[1] as Basis).z.angle_to(person.global_basis.z)))
			worst["floor"] = maxf(worst["floor"], absf(ground.y - person.global_position.y))
			worst["back"] = minf(worst["back"], (moved * Vector3(1, 0, 1)).normalized().dot(-person.global_basis.z))
			lowest[0] = minf(lowest[0], ground.y)
			lowest[1] = maxf(lowest[1], ground.y)
			last[0] = person.global_position
			last[1] = person.global_basis)
		var kind := "A closed round" if closed else "There and back"
		suite._assert(worst["step"] < 0.02, "%s: no jump, even at the ends (largest step %.1f mm)" % [kind, worst["step"] * 1000])
		suite._assert(worst["turn"] < 5.0 and worst["back"] > 0.75, "%s: turns are smooth (at most %.1f degrees a frame), always walking forwards (%.2f)" % [kind, worst["turn"], worst["back"]])
		suite._assert(worst["floor"] < 0.012 and lowest[1] - lowest[0] > 0.15, "%s: feet follow the deck as it rises %.2f m (at most %.1f mm off)" % [kind, lowest[1] - lowest[0], worst["floor"] * 1000])
		suite._assert(person.travelled > stroll.length, "%s: a whole round was walked" % kind)
		person.free()


func _check_waiting() -> void:
	var person := _walker([Vector3(-7.9, 18, -66), Vector3(-7.9, 18, -48)])
	await suite._physics(2)
	_alone(person)
	person.travelled = 6.0
	await _run(person, 0.5)
	suite._assert(person.body == null and person.find_children("*", "CollisionObject3D", true, false).is_empty(), "A walker has no solid body")
	# From ahead, behind and beside.
	for side: Vector3 in [Vector3(0, 0, 1.1), Vector3(0, 0, -1.1), Vector3(1.1, 0, 0)]:
		player.global_position = person.global_position + side
		await _run(person, 1.2)
		var stopped := person.global_position
		await _run(person, 3.0)
		suite._assert(person.pace == 0.0 and person.player.current_animation == "stand" and person.global_position.is_equal_approx(stopped), "She stands and waits for a visitor at %s" % side)
		player.global_position = person.global_position + Vector3(1.4, 0, 0)
		await _run(person, 1.0)
		suite._assert(person.pace == 0.0, "She does not start and stop when the visitor shifts a little")
		_away()
		await _run(person, 1.5)
		suite._assert(person.pace == 1.0 and person.player.current_animation == "walk" and person.global_position.distance_to(stopped) > 0.5, "She walks on when the visitor has gone")
	# Straight through her, with real steps.
	person.set_process(true)
	var ahead := person.global_position - person.global_basis.z * 2.5
	player.global_position = ahead + Vector3.UP * 0.05
	await suite._physics(4)
	var beyond := person.global_position + person.global_basis.z * 2.5
	var clearest := [1.0]
	var watch := func() -> void: clearest[0] = minf(clearest[0], person._shown)
	suite.process_frame.connect(watch)
	suite._assert(await suite._walk_to(player, beyond, 0.3), "A visitor walks straight past her")
	suite.process_frame.disconnect(watch)
	suite._assert(clearest[0] < 0.3, "She fades while the visitor passes through her (%.2f)" % clearest[0])
	_away()
	await suite._physics(4)
	suite._assert(person._shown == 1.0, "She is whole again afterwards")
	# Seen from a room, the visitor's place on deck means nothing.
	player.global_position = person.global_position
	player.collision_layer = 2
	suite._assert(person._visitor_distance() == INF, "Someone in a room does not stop her")
	player.collision_layer = 1
	_away()
	person.free()


func _check_following() -> void:
	var slow := _walker([Vector3(-7.9, 18, -66), Vector3(-7.9, 18, -48)])
	var fast := Trial.add(ship, ["Fast", "fireman", "walk", Vector3.ZERO, 0, "both"], 1, slow._track) as Person
	await suite._physics(2)
	slow.travelled = 6.0
	fast.travelled = 3.0
	for person: Person in [slow, fast]:
		_alone(person)
	var least := INF
	for i in 60 * 60:
		slow._process(1.0 / 60)
		fast._process(1.0 / 60)
		least = minf(least, fposmod(slow.travelled - fast.travelled, slow.get_stroll().length))
	suite._assert(least > 0.8 and slow.travelled - fast.travelled < 2.0, "A faster walker falls in behind a slower one, never closer than %.2f m" % least)
	suite._assert(slow.get_stroll() == fast.get_stroll() and slow.get_stroll().walkers.size() == 2, "Both share one round")
	fast.free()
	suite._assert(slow.get_stroll().walkers == [slow], "One who leaves is forgotten")
	slow.free()


## F17 is still making some clips.
func _check_clips() -> void:
	for spec: Array in [["woman", "talk", "stand"], ["woman", "lean_rail", "stand"], ["woman", "sit_read", "sit"], ["woman", "work", "stand"], ["fireman", "talk", "stand"], ["fireman", "sit", ""], ["fireman", "sit_read", ""]]:
		var person := Trial.add(ship, ["Someone", spec[0], spec[1], Vector3(-6, 18, -52), 0, "both"], 1) as Person
		if person.player.has_animation(spec[1]):
			suite._assert(person.player.current_animation == spec[1], "%s has the clip %s, and uses it" % [spec[0], spec[1]])
		elif spec[2]:
			suite._assert(person.visible and person.player.current_animation == spec[2], "%s has no clip %s, and uses %s" % spec)
		else:
			suite._assert(not person.visible and person.body.get_children().all(func(s: CollisionShape3D) -> bool: return s.disabled), "%s cannot %s, and is not shown standing in a chair" % [spec[0], spec[1]])
		person.free()
	var lost := _walker([Vector3(-7.9, 18, -66), Vector3(-7.9, 18, -48)])
	var library: AnimationLibrary = lost.player.get_animation_library(&"")
	var own := library.duplicate() as AnimationLibrary
	own.remove_animation(&"walk")
	lost.player.remove_animation_library(&"")
	lost.player.add_animation_library(&"", own)
	_alone(lost)
	lost._choose()
	var before := lost.travelled
	_run(lost, 1.0)
	suite._assert(lost.player.current_animation == "stand" and lost.travelled == before, "A walker with no walk stands still, and does not glide")
	lost.free()


func _check_models() -> void:
	var person := Trial.add(ship, ["Someone", "fireman", "work", Vector3(-6, 18, -52), 0, "both"], 1) as Person
	person._pick_model(3.0, INF)
	var shown := func() -> Array: return person._meshes.map(func(m: MeshInstance3D) -> float: return snappedf(1.0 - m.transparency, 0.01) if m.visible else 0.0)
	suite._assert(shown.call() == [1.0, 0.0, 0.0], "Close by, only the detailed model shows %s" % [shown.call()])
	person._pick_model(6.2, 0.1)
	suite._assert(shown.call() == [1.0, 0.0, 0.0], "It stays a little past its limit, so that it does not flicker")
	person._pick_model(6.5, 0.1)
	suite._assert(shown.call() == [0.6, 1.0, 0.0], "Then it fades in front of the simpler one, which is whole at once %s" % [shown.call()])
	person._pick_model(6.5, 0.2)
	suite._assert(shown.call() == [0.0, 1.0, 0.0], "A quarter of a second later only that one is left")
	person._pick_model(5.8, 0.1)
	suite._assert(shown.call() == [0.0, 1.0, 0.0], "It too stays a little past its limit")
	person._pick_model(2.0, INF)
	suite._assert(shown.call() == [1.0, 0.0, 0.0], "And coming close brings the detail back")
	suite._assert(person._meshes.all(func(m: MeshInstance3D) -> bool: return m.visibility_range_end == 110.0 and m.visibility_range_end_margin > 5.0), "Far off, people fade away instead of vanishing")
	suite._assert(person._tools.size() == 1 and person._tools[0].visible, "The fireman holds his shovel at work")
	person.free()


func _check_bodies() -> void:
	# Standing: walk at someone and be stopped, then go round.
	var person := Trial.add(ship, ["Someone", "fireman", "stand", Vector3(-6, 18.05, -52), 0, "both"], 1) as Person
	await suite._physics(4)
	var ground := Person.floor_under(person, Vector3(-6, 18, -52), 1.0, 1)
	suite._assert(absf(person.global_position.y - ground.y) < 0.005, "Someone placed too high comes down to the deck")
	player.global_position = Vector3(-6, 18.0, -49.7)
	await suite._physics(4)
	await suite._walk(player, 0.0, 60)
	var gap := player.global_position.distance_to(person.global_position)
	suite._assert(gap > 0.5 and gap < 0.75, "A visitor is stopped by someone standing (%.2f m)" % gap)
	suite._assert(await suite._walk_to(player, Vector3(-6.9, 18, -51.8)) and await suite._walk_to(player, Vector3(-6.7, 18, -53.5)), "And can step round them")
	person.free()
	# Seated: legs and body are solid, and the air above the knees is free.
	person = Trial.add(ship, ["Someone", "woman", "sit", Vector3(-6, 18.0, -52), 0, "both"], 1) as Person
	await suite._physics(3)
	var hits := []
	for ray: Array in [[Vector3(-2, 0.3, -0.4), Vector3(2, 0.3, -0.4)], [Vector3(-2, 1.1, 0), Vector3(2, 1.1, 0)], [Vector3(-2, 1.0, -0.45), Vector3(2, 1.0, -0.45)], [Vector3(-2, 1.6, 0), Vector3(2, 1.6, 0)]]:
		hits.append(not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(person.to_global(ray[0]), person.to_global(ray[1]), 1)).is_empty())
	suite._assert(hits == [true, true, false, false], "Someone seated is solid only where they are %s" % [hits])
	person.free()
	_away()


func _check_time() -> void:
	state.set_night(false, false)
	var at := Vector3(-6, 18, -52)
	var day := Trial.add(ship, ["Day", "woman", "stand", at, 0, "day"], 1) as Person
	var evening := Trial.add(ship, ["Evening", "fireman", "stand", at, 0, "night"], 1) as Person
	for person: Person in [day, evening]:
		_alone(person)
	var solid := func(person: Person) -> bool: return not (person.body.get_child(0) as CollisionShape3D).disabled
	var step := func(seconds: float) -> void:
		for i in int(seconds * 60):
			day._process(1.0 / 60)
			evening._process(1.0 / 60)
	suite._assert(day.visible and solid.call(day) and not evening.visible and not solid.call(evening), "By day only the day's people are there")
	# In sight: one fades out, then the other fades in.
	player.global_position = Vector3(-6, 18, -49.7)
	player.set_look_angles(0, 0)
	await suite._physics(3)
	suite._assert(day._in_view(), "The visitor is looking at them")
	state.set_night(true, false)
	step.call(0.4)
	suite._assert(day._shown > 0.0 and day._shown < 1.0 and not evening.visible and not solid.call(day), "In sight, the first fades out alone (%.2f)" % day._shown)
	step.call(0.6)
	suite._assert(not day.visible and evening.visible and evening._shown > 0.0 and evening._shown < 1.0, "Then the second fades in (%.2f)" % evening._shown)
	step.call(0.8)
	suite._assert(evening._shown == 1.0 and solid.call(evening) and evening._meshes.all(func(m: MeshInstance3D) -> bool: return m.transparency == 0.0), "And is whole after about a second and a half")
	# Changed back half way.
	state.set_night(false, false)
	step.call(0.3)
	state.set_night(true, false)
	step.call(2.5)
	suite._assert(evening._shown == 1.0 and not day.visible, "Changing the time twice leaves the right one")
	# Out of sight: at once.
	player.set_look_angles(PI, 0)
	await suite._physics(3)
	state.set_night(false, false)
	step.call(0.05)
	suite._assert(day.visible and day._shown == 1.0 and not evening.visible, "Behind the visitor's back they change at once")
	# A visitor in the very place is not shut in.
	player.global_position = at + Vector3(0.3, 0.05, 0)
	state.set_night(true, false)
	step.call(2.0)
	suite._assert(not day.visible and not evening.visible and not solid.call(evening), "Nobody appears on top of a visitor")
	_away()
	step.call(2.0)
	suite._assert(evening.visible and solid.call(evening), "They come once the visitor has moved away")
	# A loaded save changes the time without a signal.
	state.is_night = false
	step.call(2.0)
	suite._assert(day.visible and not evening.visible, "A loaded save brings the right people, without a signal")
	state.set_setting("reduced_motion", true, false)
	player.global_position = Vector3(-6, 18, -49.7)
	player.set_look_angles(0, 0)
	await suite._physics(3)
	state.set_night(true, false)
	step.call(0.05)
	suite._assert(evening._shown == 1.0 and not day.visible, "Reduced motion changes them at once")
	state.set_setting("reduced_motion", false, false)
	state.set_night(false, false)
	day.free()
	evening.free()
	_away()


func _check_rest() -> void:
	var person := _walker([Vector3(-7.9, 18, -66), Vector3(-7.9, 18, -48)])
	await suite._physics(2)
	_alone(person)
	await _run(person, 1.0)
	var clock := func() -> float: return person.player.current_animation_position
	person._seen = false
	var was: float = clock.call()
	var walked := person.travelled
	await _run(person, 3.0)
	suite._assert(clock.call() == was and absf(person.travelled - walked - 2.76) < 0.3 and person.global_position.distance_to(person.get_stroll().at(person.travelled)) < 0.01, "Out of view her body rests, and she is still found in the right place")
	person._seen = true
	# Moves counted at three distances: 3 m, 40 m and 80 m.
	var moves := []
	for far: float in [3.0, 40.0, 80.0]:
		player.global_position = person.global_position + Vector3(0, 0, far)
		await suite._physics(2)
		var count := [0]
		var last := [clock.call()]
		await _run(person, 2.0, func() -> void:
			if clock.call() != last[0]:
				count[0] += 1
				last[0] = clock.call())
		moves.append(count[0])
	suite._assert(moves[0] >= 118 and moves[1] < 42 and moves[1] > 25 and moves[2] < 18 and moves[2] > 10, "Farther people move less often: %s times in two seconds" % [moves])
	_away()
	ship.hide()
	walked = person.travelled
	await _run(person, 2.0)
	suite._assert(person.travelled == walked, "While the ship is hidden nobody on deck moves")
	ship.show()
	state.set_setting("reduced_motion", true, false)
	await _run(person, 2.0)
	suite._assert(person.travelled == walked and person.player.current_animation == "stand", "Reduced motion keeps a walker in place")
	state.set_setting("reduced_motion", false, false)
	person.free()


## Travel, orbit and night changes, in every order that matters.
func _check_transfers() -> void:
	var rig: Node = main.camera_rig
	var imgr: Node = main.interior_manager
	var deck := Trial.build("boat_deck", ship)
	var right := func(holder: Node, night: bool) -> bool:
		return holder.find_children("*", "Person", true, false).all(func(p: Person) -> bool:
			var due := p.playable(p.clip) != &"" and p.time_of_day in ["both", "night" if night else "day"]
			return p.visible == due and (p._shown == 1.0 or not due or p.get_stroll() != null) and (p.body == null or p.body.get_children().all(func(s: CollisionShape3D) -> bool: return s.disabled != due)))
	await suite._physics(4)
	suite._assert(right.call(deck, false), "On deck by day the right people are there")
	await rig.enter_orbit(true)
	state.set_night(true, false)
	suite._assert(await suite._until(right.bind(deck, true)), "A night change seen from the orbit view ends with the evening's people")
	await rig.exit_orbit(true)
	await suite._physics(2)
	suite._assert(right.call(deck, true), "And they stay after the orbit")
	await imgr.travel_to_location("second_class", false, true)
	var room := Trial.build("second_class", imgr.active_space)
	await suite._physics(4)
	suite._assert(right.call(room, true), "A room entered by night has its evening people")
	state.set_night(false, false)
	suite._assert(await suite._until(right.bind(room, false)) and right.call(deck, false), "Daybreak indoors changes the room, and the hidden deck too")
	await rig.enter_orbit(true)
	await suite._physics(2)
	suite._assert(right.call(deck, false), "The orbit from indoors shows the day's people")
	state.set_night(true, false)
	suite._assert(await suite._until(right.bind(deck, true)) and right.call(room, true), "Night during that orbit changes both")
	await rig.exit_orbit(true)
	await imgr.exit_current_interior(false, true)
	await suite._physics(4)
	suite._assert(not is_instance_valid(room) and right.call(deck, true), "Back on deck the evening's people are there, and the room's are gone")
	state.set_night(false, false)
	suite._assert(await suite._until(right.bind(deck, false)), "And the day's people return")
	deck.free()


func _check_good_places() -> void:
	for place: String in Trial.PLACES:
		var home := ship
		if place != "boat_deck":
			await main.interior_manager.travel_to_location(place, false, true)
			home = main.interior_manager.active_space
		var holder := Trial.build(place, home)
		var start := Time.get_ticks_msec()
		# Clips that F17 has not finished are the only thing allowed to be missing.
		var found: Dictionary = await People.find_problems(suite, main, holder)
		found["figure"] = found["figure"].filter(func(p: String) -> bool: return not p.contains("has no clip"))
		for subject: String in found:
			suite._assert(found[subject].is_empty(), "Trial people in %s: %s %s" % [place, People.SUBJECTS[subject], "\n".join(found[subject])])
		print("  check_people took %d ms for %s" % [Time.get_ticks_msec() - start, place])
		holder.free()
		if place != "boat_deck":
			await main.interior_manager.exit_current_interior(false, true)
	# The real scenes, however full they are now.
	await People.check_people(suite, main, ship.get_node("Life/BoatDeck"))


## Each entry: what is wrong, the subject that must say so, a word that it must contain, and
## one person as in Trial.PLACES.
const BAD_ON_DECK := [
	["stands on a route", "routes", "round the gymnasium", ["Bad", "woman", "stand", Vector3(6.5, 17.8, -43), 0, "both", []]],
	["sits on a route", "routes", "round the gymnasium", ["Bad", "woman", "sit", Vector3(6.5, 17.8, -43), 0, "both", []]],
	["works on a stair", "routes", "aft Boat Deck stair", ["Bad", "fireman", "work", Vector3(6.8, 16.5, 78), 0, "both", []]],
	["stands in a doorway by night", "doors", "MarconiEntranceDoor", ["Bad", "fireman", "stand", Vector3(3.6, 17.9, -52), 0, "night", []]],
	["walks across a doorway", "doors", "MarconiEntranceDoor", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(3.4, 17.9, -56), Vector3(3.4, 17.9, -49)]]],
	["stands at an arrival point", "arrivals", "arrival at boat_deck", ["Bad", "woman", "stand", Vector3(8.1, 18.08, -62.0), 0, "both", []]],
	["walks over an arrival point", "arrivals", "arrival at boat_deck", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(8.1, 18.1, -65), Vector3(8.1, 18, -58)]]],
	["stands at a marker", "markers", "boat_deck_gymnasium_marker", ["Bad", "fireman", "stand", Vector3(11.3, 17.75, -32.1), 0, "both", []]],
	["walks through a marker", "markers", "boat_deck_gymnasium_marker", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(11.2, 17.75, -34), Vector3(11.2, 17.75, -27)]]],
	["stands at an activity's camera", "activities", "lookout_bell", ["Bad", "fireman", "stand", Vector3(0.55, 28.47, -90.2), 0, "both", []]],
	["stands where it must be clear", "keep_clear", "wheelhouse", ["Bad", "fireman", "stand", Vector3(-1, 18.4, -76.0), 0, "both", []]],
	["walks where it must be clear", "keep_clear", "whistle marker", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(-2, 17.75, -44), Vector3(-2, 17.75, -26)]]],
	["floats", "floor", "no floor", ["Bad", "woman", "stand", Vector3(-6, 19, -52), 0, "both", []]],
	["walks off the ship", "floor", "up or down", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(-8, 17.9, -30), Vector3(-19, 17.9, -30)]]],
	["stands in the rail", "room", "stands in", ["Bad", "woman", "stand", Vector3(-9.2, 18, -57), 0, "both", []]],
	["walks through the rail", "walkers", "walks into", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(-7.4, 18, -57), Vector3(-12, 18, -57)]]],
	["has a path that is too short", "walkers", "no path", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(-8, 18, -57), Vector3(-8, 18, -56.5)]]],
	["has no such clip", "figure", "no clip", ["Bad", "woman", "dance", Vector3(-6, 18, -52), 0, "both", []]],
]
const BAD_IN_ROOMS := {
	"third_class": [
		["plays the piano", "keep_clear", "piano", ["Bad", "woman", "sit", Vector3(0.48, 0, -4.4), 0, "both", []]],
		["stands at the piano", "activities", "piano", ["Bad", "woman", "stand", Vector3(0.5, 0, -4.35), 0, "both", []]],
		["stands in the way round", "routes", "round the settees", ["Bad", "woman", "stand", Vector3(2.9, 0, 4.0), 0, "both", []]],
	],
	"boiler_room": [
		["works in the watertight door", "ways", "closes the way", ["Bad", "fireman", "work", Vector3(2.7, 0, 7.2), 0, "both", []]],
		["works in front of it", "keep_clear", "watertight door", ["Bad", "fireman", "work", Vector3(2.7, 0, 5.0), 0, "both", []]],
	],
	"second_class": [
		["walks into a column of tables", "walkers", "walks into", ["Bad", "woman", "walk", Vector3.ZERO, 0, "both", [Vector3(-8, 0, -0.9), Vector3(8, 0, -0.9)]]],
	],
}


func _check_bad_places() -> void:
	_away()
	for spec: Array in BAD_ON_DECK:
		await _expect(ship, spec)
	for room: String in BAD_IN_ROOMS:
		await main.interior_manager.travel_to_location(room, false, true)
		for spec: Array in BAD_IN_ROOMS[room]:
			await _expect(main.interior_manager.active_space, spec)
		await main.interior_manager.exit_current_interior(false, true)
	# The small second spaces, where someone in the only way out would shut the visitor in.
	await main.interior_manager.travel_to_location("third_class", false, true)
	await main.interior_manager.travel_within_interior(&"CabinArrival", "", "", true)
	await _expect(main.interior_manager.active_space, ["stands in the cabin's only gangway", "routes", "door to porthole", ["Bad", "woman", "stand", Vector3(-0.2, 0, 0), 0, "night", []]])
	await main.interior_manager.exit_current_interior(false, true)
	await _check_more_bad()


func _expect(home: Node3D, spec: Array) -> void:
	var holder := Node3D.new()
	holder.name = "BadPeople"
	home.add_child(holder)
	var entry: Array = spec[3]
	Trial.add(holder, entry, 1 if home == ship else 2, _path(holder, entry[6]) if entry[6] else null)
	var found: Dictionary = await People.find_problems(suite, main, holder)
	var said: Array = found[spec[1]].filter(func(p: String) -> bool: return p.contains("'Bad'") and p.contains(spec[2]) and p.contains("("))
	# Nights are told apart from always. Faults of the person alone need no time.
	suite._assert(said.size() > 0 and said[0].begins_with("By night: ") == (entry[5] == "night") and not said[0].begins_with("By day: "), "check_people() catches one who %s: %s" % [spec[0], said[0] if said else str(found)])
	holder.free()
	await suite._physics(2)


## Faults that need more than one person, or a changed one.
func _check_more_bad() -> void:
	var holder := Node3D.new()
	holder.name = "BadPeople"
	ship.add_child(holder)
	for i in 13:
		Trial.add(holder, ["P%d" % i, "woman", "stand", Vector3(-7.4, 18, -66.0 + i * 1.6), 0, "both"], 1)
	var walker := Trial.add(holder, ["Solid", "woman", "walk", Vector3.ZERO, 0, "both"], 1, _path(holder, [Vector3(-7.4, 18.1, -67), Vector3(-7.4, 18, -47)])) as Person
	var other := Trial.add(holder, ["Crossing", "woman", "walk", Vector3.ZERO, 0, "both"], 1, _path(holder, [Vector3(-3.6, 18.1, -52.2), Vector3(-8.4, 18.1, -52.2)])) as Person
	walker.add_child(StaticBody3D.new())
	var wrong := holder.get_node("P2") as Person
	wrong.render_layer = 2
	var found: Dictionary = await People.find_problems(suite, main, holder)
	var says := func(subject: String, words: String) -> bool: return found[subject].any(func(p: String) -> bool: return p.contains(words))
	suite._assert(says.call("number", "15 people, but the limit is 12"), "check_people() counts people %s" % [found["number"]])
	suite._assert(says.call("walkers", "'Solid' (woman, walk") and says.call("walkers", "is solid"), "check_people() catches a solid walker")
	suite._assert(says.call("walkers", "walks into 'P"), "check_people() catches a walker who walks into someone")
	suite._assert(says.call("walkers", "crosses the round of"), "check_people() catches two rounds that cross")
	suite._assert(says.call("figure", "on layer 2, not 1"), "check_people() catches a wrong layer")
	suite._assert(other != null, "")
	holder.free()
	# Options that a life feature adds, and what is allowed there.
	holder = Node3D.new()
	ship.add_child(holder)
	Trial.add(holder, ["Bad", "woman", "stand", Vector3(-6, 18, -52), 0, "both"], 1)
	var more := {"routes": [["my walk", [Vector3(-6, 18, -53), Vector3(-6, 18, -50)]]], "keep_clear": [["my place", Vector3(-7, 17, -53), Vector3(-5, 20, -51)]], "arrivals": [["my arrival", Vector3(-6.3, 18, -52)]], "most": 0}
	found.merge(await People.find_problems(suite, main, holder, more), true) # The same dictionary, which says() holds
	suite._assert(says.call("routes", "my walk") and says.call("keep_clear", "my place") and says.call("arrivals", "my arrival") and says.call("number", "1 people"), "check_people() uses the lists it is given")
	holder.free()
	await suite._physics(2)


# --- Pictures ---


## People as a visitor meets them. capture_m3.gd sets reduced motion, so turn it off here.
func capture(tool: SceneTree, main_scene: Node, _space: Node3D, time: String) -> void:
	var settings: Node = tool.root.get_node("GameState")
	settings.set_setting("reduced_motion", false, false)
	main_scene.get_node("UILayer").hide()
	var home: Node3D = main_scene.ship_root
	var holder := Trial.build("boat_deck", home)
	var visitor: Node3D = main_scene.player
	visitor.set_physics_process(false)
	var look := func(from: Vector3, yaw: float, pitch: float) -> void:
		visitor.global_position = from
		visitor.set_look_angles(deg_to_rad(yaw), deg_to_rad(pitch))
	for view: Array in [["port", Vector3(-5.9, 17.9, -49.8), 16, -5], ["starboard", Vector3(7.0, 17.9, -51.0), -4, -5], ["forward", Vector3(-7.2, 18.25, -69.0), 182, -5]]:
		look.call(view[1], view[2], view[3])
		await tool.create_timer(1.2).timeout
		await tool._capture("people_%s_%s" % [view[0], time])
	# Walkers turning at the end of their path, half a second apart.
	if time == "day":
		var lady := holder.get_node("LadyStarboard") as Person
		lady.travelled = 9.3
		look.call(Vector3(6.9, 18.05, -58.2), -30, -22)
		for i in 6:
			await tool.create_timer(0.5).timeout
			await tool._capture("people_turn_%d" % i)
	# A change of time, seen: 0.35 s and 1.05 s after it.
	look.call(Vector3(-7.2, 17.95, -58.0), 22, -8)
	await tool.create_timer(0.5).timeout
	settings.set_night(time == "day", false)
	for part in [0.35, 0.7]:
		await tool.create_timer(part).timeout
		await tool._capture("people_change_%s_%d" % [time, part * 100])
	settings.set_night(time == "night", false)
	holder.free()
	visitor.set_physics_process(true)
	settings.set_setting("reduced_motion", true, false)
