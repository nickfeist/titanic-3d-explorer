extends "res://tests/fixtures/f23_visit.gd"

## All 28 stories in one shuffled order that is the same every time, with a route on the way
## and the game closed and opened again part way.

const Milestone := preload("res://tests/m3/milestone.gd")


func _run(tests: SceneTree, main_scene: Node, seed_: int, route: String, starts_after: int, reopens_after: int) -> void:
	_set_up(tests, main_scene)
	var order: Array = []
	for content_set: String in Milestone.STORIES:
		order.append_array(Milestone.STORIES[content_set])
	var random := RandomNumberGenerator.new()
	random.seed = seed_
	for i in range(order.size() - 1, 0, -1):
		var j := random.randi_range(0, i)
		var kept: String = order[i]
		order[i] = order[j]
		order[j] = kept
	print("  Order %d: %s" % [seed_, ", ".join(order)])
	state.reset_progress()
	state.set_night(seed_ % 2 == 0, false)
	var wrong: Array[String] = []
	for i in order.size():
		if i == starts_after:
			state.start_route(route)
		if i == reopens_after:
			await _reopen()
			wrong.append_array(_differences(order.slice(0, i), route if i >= starts_after else "", "after reopening"))
			await _check_log(order.slice(0, i))
		var problem := await _open_story(order[i])
		if problem != "":
			wrong.append("%s: %s" % [order[i], problem])
			break
		await suite._physics(4)
		if _not_free() != "":
			wrong.append("%s: %s" % [order[i], _not_free()])
		wrong.append_array(_differences(order.slice(0, i + 1), route if i >= starts_after else "", order[i]))
	suite._assert(order.size() == 28 and wrong.is_empty(), "Order %d: 28 stories found, and the count, the routes and the visitor are right after each %s" % [seed_, wrong])
	await _check_log(order)
	suite._assert(state.get_current_route_stop().is_empty() and main.hud._route_label.text.contains("complete"), "Order %d: the route is complete" % seed_)
	state.reset_progress()
	state.set_night(false, false)
	await _finish()


func _differences(found: Array, route: String, when: String) -> Array[String]:
	var wrong: Array[String] = []
	if Array(state.get_known_discovered_ids()) != found:
		wrong.append("%s: found %s" % [when, state.discovered_facts])
	if state.active_route_id != route:
		wrong.append("%s: on route '%s'" % [when, state.active_route_id])
	elif route != "":
		var stops: Array = db.get_route(route)["stops"].map(func(s: Dictionary) -> String: return s["fact_id"])
		var open := stops.filter(func(id: String) -> bool: return id not in found)
		if state.get_current_route_stop().get("fact_id", "") != (open[0] if not open.is_empty() else ""):
			wrong.append("%s: at stop %d" % [when, state.active_route_stop])
	for id: String in db.routes_by_id:
		var on_it: int = db.get_route(id)["stops"].filter(func(s: Dictionary) -> bool: return s["fact_id"] in found).size()
		if Guide.found_on(id) != on_it:
			wrong.append("%s: %s has %d found" % [when, id, Guide.found_on(id)])
	if not main.hud._progress_label.text.ends_with("%d / 28" % found.size()):
		wrong.append("%s: the HUD shows %s" % [when, main.hud._progress_label.text])
	return wrong


## Every place and category in the Log, which is where the classes are counted.
func _check_log(found: Array) -> void:
	await _tap(KEY_J)
	var log_panel: Control = main.captains_log
	var wrong := []
	if not log_panel.visible or not log_panel._summary_label.text.begins_with("%d of 28 stories found" % found.size()):
		wrong.append(log_panel._summary_label.text)
	for zone: String in log_panel._zone_buttons:
		var here: Array = db.get_all_facts().filter(func(f: Dictionary) -> bool: return zone in ["all", f["zone"]])
		var progress := "%d of %d" % [here.filter(func(f: Dictionary) -> bool: return f["id"] in found).size(), here.size()]
		if log_panel._zone_buttons[zone].note != progress:
			wrong.append("%s: %s" % [zone, log_panel._zone_buttons[zone].note])
	for topic: Dictionary in ClassComparison.topics():
		for id: String in ClassComparison.story_links():
			if not db.has_fact(id):
				wrong.append("the classes link to %s" % id)
	await _tap(KEY_J)
	suite._assert(wrong.is_empty() and _not_free() == "", "The Log's counts are right for every place with %d stories found %s" % [found.size(), wrong])
