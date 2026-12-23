extends "res://tests/benchmark_m15.gd"

## Milestone 2B rooms at the shipping settings: first entry, fixed views and
## full turns from each landing, by day and night.
const VIEWS := {
	"grand_staircase": [
		["Gallery", Vector3(0, 2.93, 3.2), -12.0],
		["Clock landing", Vector3(0.9, 1.92, -3.2), -4.0],
		["A-Deck foyer", Vector3(0, 0.05, 6.0), 0.0],
	],
	"cafe_parisien": [
		["Entrance", Vector3(-0.6, 0.05, -10.8), -4.0],
		["Middle", Vector3(0.3, 0.05, 1.5), -4.0],
	],
}


func _run() -> void:
	_setup()
	await get_tree().create_timer(1.0).timeout
	for room in VIEWS:
		if FactDatabase.get_location(room).is_empty():
			push_error("This build has no room called " + room)
			get_tree().quit(1)
			return
		for attempt in ["First", "Second"]:
			var worst := 0.0
			var last := Time.get_ticks_usec()
			var start := last
			main.interior_manager.travel_to_location(room, true, false)
			while main.interior_manager.is_transferring or main.interior_manager.active_interior_id != room:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				worst = maxf(worst, (now - last) * 0.001)
				last = now
			print("%s entry to %s: %.0f ms including fades, longest frame %.1f ms" % [attempt, room, (last - start) * 0.001, worst])
			if attempt == "First":
				await main.interior_manager.exit_current_interior(false, true)
				await get_tree().create_timer(0.5).timeout
		player.set_physics_process(false)
		for night in [false, true]:
			state.set_night(night, false)
			await get_tree().create_timer(1.6).timeout
			for view in VIEWS[room]:
				player.global_position = view[1]
				player.set_look_angles(0.0, deg_to_rad(view[2]))
				await get_tree().create_timer(0.4).timeout
				await _sample("%s %s turn" % [view[0], "night" if night else "day"], 3.0, "turn")
		player.set_physics_process(true)
		await main.interior_manager.exit_current_interior(false, true)
		state.set_night(false, false)
	await _finish("M2B")
