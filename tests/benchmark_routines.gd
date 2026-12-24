extends "res://tests/benchmark_m15.gd"

## Frame time with twelve people behaving as they do in the game (F18): standing, working,
## sitting and walking, some solid and some waiting for the visitor. By day and by night on
## the Boat Deck, in the library and in the Boiler Room, against the same view with nobody.
##   python3 tests/export_benchmark.py --driver benchmark_routines.gd

const Trial := preload("res://tests/fixtures/f18_people.gd")
## Location, eye position, yaw, and extra people who bring the number in view to twelve on
## deck and eight in a room. The place's own daytime people come first.
const LANE := [Vector3(-7.5, 18.2, -69), Vector3(-7.5, 18, -58), Vector3(-7.4, 17.8, -50.4)]
const PLACES := {
	"boat_deck": ["", Vector3(-6.2, 17.9, -46.6), 6.0, 12, [
		["Extra1", "woman", "stand", Vector3(-6.0, 18, -50.5), 200, "both", []],
		["Extra2", "woman", "walk", Vector3.ZERO, 0, "both", LANE], ["Extra3", "fireman", "walk", Vector3.ZERO, 0, "both", LANE]]],
	"second_class": ["second_class", Vector3(0.0, 0.05, -5.0), 180.0, 8, [
		["Extra1", "woman", "sit", Vector3(-3.98, 0, 5.62), 0, "both", []], ["Extra2", "woman", "sit", Vector3(-3.36, 0, 5.62), 0, "both", []],
		["Extra3", "woman", "stand", Vector3(1.1, 0, -1.0), 20, "both", []], ["Extra4", "fireman", "stand", Vector3(-1.0, 0, 1.5), 0, "both", []],
		["Extra5", "fireman", "stand", Vector3(1.2, 0, 3.4), 40, "both", []]]],
	"boiler_room": ["boiler_room", Vector3(9.4, 0.05, -4.1), 90.0, 8, [
		["Extra1", "fireman", "work", Vector3(1.7, 0, -3.3), 180, "both", []], ["Extra2", "fireman", "work", Vector3(-1.9, 0, -3.3), 180, "both", []],
		["Extra3", "fireman", "stand", Vector3(3.9, 0, -4.8), 30, "both", []], ["Extra4", "fireman", "stand", Vector3(-4.2, 0, -4.7), -30, "both", []],
		["Extra5", "fireman", "work", Vector3(5.0, 0, -3.3), 180, "both", []], ["Extra6", "fireman", "stand", Vector3(0, 0, -4.9), 0, "both", []]]],
}


func _run() -> void:
	_setup()
	Trial.mixed = true
	await get_tree().create_timer(1.0).timeout
	for place: String in PLACES:
		var spec: Array = PLACES[place]
		var home: Node3D = main.get_node("ShipRoot")
		if spec[0]:
			await main.interior_manager.travel_to_location(spec[0], false, true)
			home = main.interior_manager.active_space
		player.set_physics_process(false)
		player.global_position = home.to_global(spec[1])
		player.set_look_angles(deg_to_rad(spec[2]), deg_to_rad(-6))
		for night in [false, true]:
			state.set_night(night, false)
			await get_tree().create_timer(2.0).timeout
			await _sample("%s, nobody, %s" % [place, "night" if night else "day"], 4.0)
		var holder := Trial.build(place, home, "day")
		var lane: Path3D = holder.find_children("*", "Path3D", true, false)[0]
		for extra: Array in spec[4]:
			Trial.add(holder, extra, 2 if spec[0] else 1, lane if extra[6] else null)
		var everyone := holder.find_children("*", "Person", true, false)
		for person: Person in everyone:
			person.time_of_day = "both"
		for night in [false, true]:
			state.set_night(night, false)
			await get_tree().create_timer(2.0).timeout
			var in_view := everyone.filter(func(p: Person) -> bool: return p.visible and p._in_view()).size()
			_check(in_view >= spec[3] or place != "boat_deck", "Only %d people in view" % in_view)
			var figures := {}
			for person: Person in everyone:
				figures[person.figure] = true
			await _sample("%s, %d people in view, %d figures, %s" % [place, in_view, figures.size(), "night" if night else "day"], 6.0)
		# The cost of the scripts alone, for everyone together.
		var start := Time.get_ticks_usec()
		for i in 200:
			for person: Person in everyone:
				person._process(1.0 / 60)
		print("%s: scripts and movement of %d people take %.2f ms a frame" % [place, everyone.size(), (Time.get_ticks_usec() - start) / 200000.0])
		holder.queue_free()
		player.set_physics_process(true)
		if spec[0]:
			await main.interior_manager.exit_current_interior(false, true)
	state.set_night(false, false)
	await _finish("Routines")
