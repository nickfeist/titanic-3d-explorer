extends SceneTree

## Prints what a newly started game remembers.
## tests/m3/content_slots.gd runs this as a separate process.


func _initialize() -> void:
	_report.call_deferred()


func _report() -> void:
	var state := root.get_node("GameState")
	print("LAUNCH ", JSON.stringify({"path": ProjectSettings.globalize_path(state.save_path), "facts": state.discovered_facts,
		"route": state.active_route_id, "stop": state.active_route_stop, "waypoint": state.last_safe_waypoint, "night": state.is_night}))
	quit()
