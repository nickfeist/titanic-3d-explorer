extends "res://tests/benchmark_m15.gd"

## Frame time with 0, 1, 8 and 12 people in view on the Boat Deck, in the library and in
## the Boiler Room, by day and night, at the shipping settings.
##   python3 tests/export_benchmark.py --driver benchmark_people.gd
##   build/visual-review/Benchmark.app/Contents/MacOS/<binary>
## The people move and stand 2 m to 13 m away, so the detailed and simpler models all show.

## Location, eye position, yaw, and metres between the three files of people
const PLACES := {
	"Boat Deck": ["", Vector3(9.4, 17.92, -49.0), 0.0, 1.1],
	"Library": ["second_class", Vector3(0.0, 0.05, 5.0), 0.0, 0.9],
	"Boiler Room": ["boiler_room", Vector3(6.4, 0.05, -4.35), 90.0, 0.45],
}
const COUNTS := [0, 1, 8, 12]


func _run() -> void:
	_setup()
	await get_tree().create_timer(1.0).timeout
	for label: String in PLACES:
		var spec: Array = PLACES[label]
		var home: Node3D = main.get_node("ShipRoot")
		if spec[0]:
			await main.interior_manager.travel_to_location(spec[0], false, true)
			home = main.interior_manager.active_space
		_check(home != null, "Could not reach " + label)
		player.set_physics_process(false)
		player.global_position = home.to_global(spec[1])
		player.set_look_angles(deg_to_rad(spec[2]), deg_to_rad(-6))
		var crowd := Node3D.new()
		home.add_child(crowd)
		for count: int in COUNTS:
			while crowd.get_child_count() < count:
				_join(crowd, spec, crowd.get_child_count(), 2 if spec[0] else 1)
			for night in [false, true]:
				state.set_night(night, false)
				await get_tree().create_timer(1.6).timeout
				await _sample("%s, %d people, %s" % [label, count, "night" if night else "day"], 4.0)
		crowd.queue_free()
		player.set_physics_process(true)
		if spec[0]:
			await main.interior_manager.exit_current_interior(false, true)
	state.set_night(false, false)
	await _finish("People")


func _join(crowd: Node3D, spec: Array, i: int, layer: int) -> void:
	var names := ["woman", "fireman"]
	var clips := [["stand", "walk", "sit"], ["work", "stand", "walk"]]
	var person: Person = (load("res://scenes/people/%s.tscn" % names[i % 2]) as PackedScene).instantiate()
	person.clip = clips[i % 2][(i / 2) % 3]
	person.render_layer = layer
	person.phase = i * 0.37
	var away := Vector3(((i % 3) - 1) * float(spec[3]), 0, -2.0 - i * 0.95)
	var turn := Basis(Vector3.UP, deg_to_rad(spec[2]))
	person.position = (spec[1] as Vector3) + turn * away - Vector3(0, 0.05, 0)
	person.rotation.y = deg_to_rad(spec[2]) + PI + i
	crowd.add_child(person)
